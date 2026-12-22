// sample_projects/data_app_mysql/lib/parity/configuration_checks.dart

import 'package:jetleaf_data_sql/mysql.dart';

import '../data_config.dart';
import '../domain/entities.dart';
import '../support/parity.dart';
import '../support/parity_env.dart';

Future<void> runConfigurationChecks(Parity parity, ParityEnv env) async {
  parity.group('Configuration & container wiring');

  await parity.check('@Configuration pods are installed in the container', () {
    parity.isNotNull(env.client);
    parity.isNotNull(env.dialect);
    parity.isNotNull(env.metadata);
    parity.isNotNull(env.pool);
    parity.isTrue(identical(env.client, DataConfig.recorder), 'the pool and the checks share one recorder');
  }, covers: ['Configuration', 'Pod', 'DataConfig']);

  await parity.check('the MySQL dialect is the active DatabaseDialect', () {
    parity.equal(env.dialect.getName(), 'mysql');
    parity.isTrue(env.dialect.isRelational());
  }, covers: ['DatabaseDialect', 'MySqlDialect']);

  await parity.check('DialectRegistry resolves mysql by name and url', () {
    parity.isTrue(env.dialectRegistry.supports('mysql'));
    parity.that(env.dialectRegistry.getDialect('mysql') is MySqlDialect, 'registry returns MySqlDialect');
    final byUrl = env.dialectRegistry.getDialectForUrl('mysql://localhost:3306/app');
    parity.equal(byUrl.getName(), 'mysql');
    parity.that(env.dialectRegistry.getNames().contains('mysql'), 'mysql is listed');
  }, covers: ['DialectRegistry', 'DefaultDialectRegistry']);

  await parity.check('connection pool hands out leases over the recorder', () async {
    env.client.clearRecording();
    final lease = await env.pool.getConnection();
    try {
      await lease.query('SELECT 1');
    } finally {
      await lease.close();
    }
    parity.that(
      env.client.recorded.any((s) => s.sql == 'SELECT 1'),
      'the lease reached the shared recorder',
    );
    parity.equal(env.pool.getMaxConnections(), 1);
  }, covers: ['ConnectionPool', 'DefaultConnectionPool', 'ConnectionFactory', 'PooledConnection']);

  await parity.check('recorder capability surface', () {
    parity.isTrue(env.client.supportsSql());
    parity.isFalse(env.client.supportsDocuments());
    parity.isTrue(env.client.supportsIsolationLevels());
    parity.isTrue(env.client.supportsSavepoints());
    parity.isFalse(env.client.supportsStreaming());
  }, covers: ['DatabaseClient']);

  await parity.check('EntityMetadataRegistry resolves mapped entities', () {
    parity.isNotNull(env.metadata.get<AppUser>());
    parity.equal(env.metadata.get<AppUser>().getTableName(), 'app_users');
  }, covers: ['EntityMetadataRegistry', 'DefaultEntityMetadataRegistry']);
}