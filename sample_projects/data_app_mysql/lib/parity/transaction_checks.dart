// sample_projects/data_app_mysql/lib/parity/transaction_checks.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../services/user_service.dart';
import '../support/parity.dart';
import '../support/parity_env.dart';

Future<void> runTransactionChecks(Parity parity, ParityEnv env) async {
  parity.group('Transactions');

  await parity.check('@Transactional attributes are declared on the service', () {
    final service = Class<UserService>();
    final register = service.getMethod('register');
    final readOnly = service.getMethod('olderThan');
    final serializable = service.getMethod('registerSerializable');

    parity.isNotNull(register, 'register found');
    parity.isNotNull(register!.getDirectAnnotation<Transactional>(), 'register is @Transactional');
    parity.equal(readOnly?.getDirectAnnotation<Transactional>()?.readOnly, true);
    parity.equal(
      serializable?.getDirectAnnotation<Transactional>()?.isolation,
      Isolation.serializable,
    );
  }, covers: ['Transactional', 'Transactional(readOnly:)', 'Transactional(isolation:)']);

  await parity.check('transaction manager begins and commits around repository work', () async {
    env.client.reset();
    final manager = env.transactionManager;
    final status = await manager.getTransaction(DefaultTransactionDefinition(name: 'parity-commit'));
    try {
      await ZoneTransactionHolder.run(status.getContext(), () async {
        await env.users.save(AppUser()..email = 'tx-commit@example.com');
      });
    } finally {
      await manager.commit(status);
    }

    parity.that(env.client.transactionBeginCount >= 1, 'transaction began');
    parity.that(env.client.transactionCommitCount >= 1, 'transaction committed');
    parity.equal(env.client.transactionRollbackCount, 0);
    parity.that(env.client.allMatching('INSERT INTO `app_users`').isNotEmpty, 'the INSERT ran');
  }, covers: ['PlatformTransactionManager', 'DataSourceTransactionManager', 'Propagation.required']);

  await parity.check('read-only transactions reach the connection', () async {
    env.client.reset();
    final manager = env.transactionManager;
    final status = await manager.getTransaction(DefaultTransactionDefinition(readOnly: true));
    await ZoneTransactionHolder.run(status.getContext(), () async {
      await env.users.findAll();
    });
    await manager.commit(status);

    parity.that(env.client.readOnlyHistory.contains(true), 'readOnly=true reached the client: ${env.client.readOnlyHistory}');
  }, covers: ['Transactional(readOnly: true)', 'Isolation.defaultIsolation']);

  await parity.check('isolation level reaches the connection', () async {
    env.client.reset();
    final manager = env.transactionManager;
    final status = await manager.getTransaction(
      DefaultTransactionDefinition(isolation: Isolation.serializable),
    );
    await manager.commit(status);

    parity.that(
      env.client.isolationHistory.contains(Isolation.serializable),
      'isolation reached the client: ${env.client.isolationHistory}',
    );
  }, covers: ['Isolation.serializable']);

  await parity.check('rollback restores the in-memory tables', () async {
    env.client.reset();
    env.client.seed('app_users', []);

    final manager = env.transactionManager;
    final status = await manager.getTransaction(DefaultTransactionDefinition());
    await ZoneTransactionHolder.run(status.getContext(), () async {
      await env.users.save(AppUser()..email = 'rolled-back@example.com');
    });
    final inside = env.client.rowsOf('app_users').length;
    await manager.rollback(status);

    parity.equal(inside, 1, 'the row existed inside the transaction');
    parity.equal(env.client.rowsOf('app_users').length, 0, 'rollback discarded it');
    parity.that(env.client.transactionRollbackCount >= 1, 'rollback was issued');
  }, covers: ['rollback', 'DatabaseClient.rollbackTransaction']);

  await parity.check('savepoints isolate a partial rollback', () async {
    env.client.reset();
    env.client.seed('app_users', []);

    final manager = env.transactionManager;
    final status = await manager.getTransaction(DefaultTransactionDefinition());
    await ZoneTransactionHolder.run(status.getContext(), () async {
      await env.users.save(AppUser()..email = 'outer@example.com');
    });
    await env.client.createSavepoint('parity_sp');
    await ZoneTransactionHolder.run(status.getContext(), () async {
      await env.users.save(AppUser()..email = 'inner@example.com');
    });
    await env.client.rollbackToSavepoint('parity_sp');
    await env.client.releaseSavepoint('parity_sp');
    await manager.commit(status);

    parity.equal(env.client.rowsOf('app_users').length, 1, 'only the outer row survived');
  }, covers: ['savepoint', 'DatabaseClient.supportsSavepoints']);

  await parity.check('propagation and rollback enums are exposed', () {
    parity.equal(Propagation.values.length >= 7, true);
    parity.that(Propagation.values.contains(Propagation.requiresNew), 'requiresNew');
    parity.that(Propagation.values.contains(Propagation.nested), 'nested');
    parity.that(Isolation.values.contains(Isolation.readCommitted), 'readCommitted');
  }, covers: ['Propagation', 'Isolation']);
}
