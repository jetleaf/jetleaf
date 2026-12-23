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
      // Two resources were enlisted, so the remaining branch is not a
      // one-phase commit even though only one branch needed a commit.
      expect(first.getLog().last, contains('onePhase=false'));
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

      expect(first.getLog().last, 'rollback:${xid.getGlobalTransactionId()}');
      expect(second.getLog().last, 'rollback:${xid.getGlobalTransactionId()}');
      expect(first.isRolledBack(xid), isTrue);
      expect(second.isRolledBack(xid), isTrue);
    });

    test('one-phase commit skips prepare for a single branch', () async {
      final xid = manager.begin();
      manager.enlist(first);

      await manager.commit(xid);

      expect(first.getLog().last, contains('commit'));
      expect(first.getLog().last, contains('onePhase=true'));
      expect(first.getLog().where((entry) => entry.startsWith('prepare')), isEmpty);
    });

    test('commitOnePhase rejects more than one branch', () async {
      final xid = manager.begin();
      manager.enlist(first);
      manager.enlist(second);

      await expectLater(manager.commitOnePhase(xid), throwsA(isA<TransactionSystemException>()));

      // The transaction stays active so the caller can still roll it back.
      await manager.rollback(xid);
      expect(first.isRolledBack(xid), isTrue);
      expect(second.isRolledBack(xid), isTrue);
    });

    test('commitOnePhase commits a single branch directly', () async {
      final xid = manager.begin();
      manager.enlist(first);

      await manager.commitOnePhase(xid);

      expect(first.getLog().last, contains('onePhase=true'));
      expect(first.isCommitted(xid), isTrue);
    });

    test('interposes start and end around the branch work', () async {
      final xid = manager.begin();
      manager.enlist(first);

      await manager.start(xid);
      expect(first.getState(xid), XaResourceState.active);

      await manager.end(xid);
      expect(first.getState(xid), XaResourceState.ended);

      await manager.commit(xid);
      expect(first.isCommitted(xid), isTrue);
      expect(first.getLog().first, startsWith('start:'));
      expect(first.getLog(), contains(startsWith('end:')));
    });

    test('rejects a duplicate start', () async {
      final xid = manager.begin();
      manager.enlist(first);
      await manager.start(xid);

      await expectLater(manager.start(xid), throwsA(isA<TransactionSystemException>()));
      await manager.rollback(xid);
    });

    test('suspends and resumes the branches', () async {
      final xid = manager.begin();
      manager.enlist(first);
      await manager.start(xid);

      final suspended = await manager.suspend();
      expect(suspended, xid);
      expect(manager.getActiveXid(), xid);

      await expectLater(manager.commit(xid), throwsA(isA<TransactionSystemException>()));

      await manager.resume(xid);
      await manager.commit(xid);

      expect(first.isCommitted(xid), isTrue);
      final starts = first.getLog().where((entry) => entry.startsWith('start:')).length;
      final ends = first.getLog().where((entry) => entry.startsWith('end:')).length;
      expect(starts, 2);
      expect(ends, 2);
    });

    test('rejects enlisting while suspended', () async {
      final xid = manager.begin();
      manager.enlist(first);
      await manager.suspend();

      expect(() => manager.enlist(second), throwsA(isA<TransactionSystemException>()));
      await manager.resume(xid);
      await manager.rollback(xid);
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