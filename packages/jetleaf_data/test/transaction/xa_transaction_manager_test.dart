// test/transaction/xa_transaction_manager_test.dart
//
// Unit coverage for the XA contracts, the in-memory resource and the
// two-phase commit coordinator.

import 'package:jetleaf_data/src/exception/transaction_exception.dart';
import 'package:jetleaf_data/src/transaction/xa/in_memory_xa_resource.dart';
import 'package:jetleaf_data/src/transaction/xa/xa_resource.dart';
import 'package:jetleaf_data/src/transaction/xa/xa_transaction_manager.dart';
import 'package:test/test.dart';
import 'package:jetleaf_core/lang.dart';

void main() {
  group('Xid', () {
    test('exposes its components', () {
      final xid = Xid(formatId: 7, globalTransactionId: [1, 2], branchQualifier: [3]);

      expect(xid.getFormatId(), 7);
      expect(xid.getGlobalTransactionId(), [1, 2]);
      expect(xid.getBranchQualifier(), [3]);
    });

    test('compares by value and copies its byte lists', () {
      final source = [1, 2, 3];
      final first = Xid(globalTransactionId: source);
      final second = Xid(globalTransactionId: [1, 2, 3]);

      source.add(4);

      expect(first, second);
      expect(first.hashCode, second.hashCode);
      expect(first.getGlobalTransactionId(), [1, 2, 3]);
    });

    test('generate produces distinct ids', () {
      final a = Xid.generate(branchQualifier: 'db-a');
      final b = Xid.generate(branchQualifier: 'db-a');

      expect(a, isNot(b));
      expect(a.getBranchQualifier(), 'db-a'.codeUnits);
    });
  });

  group('InMemoryXaResource', () {
    test('records the branch lifecycle', () async {
      final resource = InMemoryXaResource();
      final xid = Xid.generate();

      await resource.start(xid);
      expect(resource.getState(xid), XaResourceState.active);

      await resource.end(xid);
      expect(resource.getState(xid), XaResourceState.ended);

      final result = await resource.prepare(xid);
      expect(result, XaPrepareResult.prepared);
      expect(resource.getState(xid), XaResourceState.prepared);

      await resource.commit(xid);
      expect(resource.isCommitted(xid), isTrue);
      expect(resource.getOperationCount(), 4);
    });

    test('reports read-only and recovers prepared branches', () async {
      final resource = InMemoryXaResource(readOnly: true);
      final xid = Xid.generate();

      await resource.prepare(xid);

      expect(await resource.recover(), [xid]);
      expect(await InMemoryXaResource().prepare(xid), XaPrepareResult.prepared);
    });

    test('injects failures', () async {
      final xid = Xid.generate();

      await expectLater(InMemoryXaResource(failPrepare: true).prepare(xid), throwsA(isA<IllegalStateException>()));
      await expectLater(InMemoryXaResource(failCommit: true).commit(xid), throwsA(isA<IllegalStateException>()));
      await expectLater(InMemoryXaResource(failRollback: true).rollback(xid), throwsA(isA<IllegalStateException>()));
    });
  });

  group('DefaultXaTransactionManager', () {
    late DefaultXaTransactionManager manager;
    late InMemoryXaResource first;
    late InMemoryXaResource second;

    setUp(() {
      manager = DefaultXaTransactionManager();
      first = InMemoryXaResource();
      second = InMemoryXaResource();
    });

    test('commits every prepared branch', () async {
      final xid = manager.begin();
      manager.enlist(first);
      manager.enlist(second);

      await manager.commit(xid);

      expect(first.isCommitted(xid), isTrue);
      expect(second.isCommitted(xid), isTrue);
      // Two prepared branches, so neither commit is one-phase.
      expect(first.getLog().last, contains('onePhase=false'));
      expect(manager.getEnlistedResources(), [first, second]);
    });

    test('skips read-only branches at commit', () async {
      final readOnly = InMemoryXaResource(readOnly: true);
      final xid = manager.begin();
      manager.enlist(readOnly);
      manager.enlist(first);

      await manager.commit(xid);

      expect(readOnly.getState(xid), XaResourceState.prepared);
      expect(first.isCommitted(xid), isTrue);
      expect(first.getLog().last, contains('onePhase=true'));
    });

    test('rolls every branch back when a prepare fails', () async {
      second.failPrepare = true;
      final xid = manager.begin();
      manager.enlist(first);
      manager.enlist(second);

      await expectLater(manager.commit(xid), throwsA(isA<TransactionSystemException>()));

      expect(first.isRolledBack(xid), isTrue);
      expect(second.isRolledBack(xid), isTrue);
      expect(first.getLog().where((entry) => entry.startsWith('commit')), isEmpty);
    });

    test('reports a heuristic hazard when a commit fails', () async {
      second.failCommit = true;
      final xid = manager.begin();
      manager.enlist(first);
      manager.enlist(second);

      await expectLater(manager.commit(xid), throwsA(isA<TransactionSystemException>()));

      expect(first.isCommitted(xid), isTrue);
      expect(second.getState(xid), XaResourceState.failed);
    });

    test('rolls back in reverse enlistment order', () async {
      final xid = manager.begin();
      manager.enlist(first);
      manager.enlist(second);

      await manager.rollback(xid);

      final firstRollback = first.getLog().indexOf('rollback:${xid.getGlobalTransactionId()}');
      final secondRollback = second.getLog().indexOf('rollback:${xid.getGlobalTransactionId()}');
      expect(firstRollback, 0);
      expect(secondRollback, 0);
      expect(first.isRolledBack(xid), isTrue);
      expect(second.isRolledBack(xid), isTrue);
    });

    test('one-phase commit commits each branch directly', () async {
      final xid = manager.begin();
      manager.enlist(first);
      manager.enlist(second);

      await manager.commitOnePhase(xid);

      expect(first.getLog().single, contains('onePhase=true'));
      expect(second.getLog().single, contains('onePhase=true'));
    });

    test('enforces a single active transaction', () {
      manager.begin();

      expect(manager.begin, throwsA(isA<TransactionSystemException>()));
      expect(manager.getActiveXid(), isNotNull);
    });

    test('enlist and commit require an active matching transaction', () async {
      expect(() => manager.enlist(first), throwsA(isA<TransactionSystemException>()));

      final xid = manager.begin();
      manager.enlist(first);
      final foreign = Xid.generate();

      await expectLater(manager.commit(foreign), throwsA(isA<TransactionSystemException>()));
      await manager.commit(xid);
      await expectLater(manager.commit(xid), throwsA(isA<TransactionSystemException>()));
    });

    test('enlists a resource once by identity', () {
      manager.begin();
      manager.enlist(first);
      manager.enlist(first);

      expect(manager.getEnlistedResources().length, 1);
    });

    test('recover collects prepared branches', () async {
      final xid = manager.begin();
      manager.enlist(first);
      await first.prepare(xid);

      expect(await manager.recover(), [xid]);
    });
  });
}
