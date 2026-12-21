// sample_projects/data_app_mysql/lib/parity/tenancy_checks.dart

import 'package:jetleaf_data/jetleaf_data.dart';

import '../support/parity.dart';
import '../support/parity_env.dart';
import '../support/recording_database_client.dart';

/// Appends `AND tenant_id = ?` to a WHERE clause (or adds one).
final class DemoTenantRenderer implements SqlTenantPredicateRenderer {
  const DemoTenantRenderer();

  @override
  TenantSqlPredicate render(String sql, List<Object?> parameters, String tenantId) {
    final hasWhere = sql.toUpperCase().contains(' WHERE ');
    final rewritten = hasWhere
        ? '$sql AND tenant_id = ?'
        : '$sql WHERE tenant_id = ?';
    return TenantSqlPredicate(rewritten, [...parameters, tenantId]);
  }
}

Future<void> runTenancyChecks(Parity parity, ParityEnv env) async {
  parity.group('Tenancy');

  await parity.check('TenantContext exposes the ambient tenant', () async {
    parity.isFalse(TenantContext.hasTenant());
    await TenantContext.run('acme', () async {
      parity.equal(TenantContext.getCurrent(), 'acme');
      parity.isTrue(TenantContext.hasTenant());
      parity.equal(TenantContext.requireCurrent(), 'acme');
    });
    parity.isNull(TenantContext.getCurrent());

    final sync = TenantContext.runSync('sync-tenant', () => TenantContext.getCurrent());
    parity.equal(sync, 'sync-tenant');
  }, covers: ['TenantContext']);

  await parity.check('FixedTenantResolver resolves a tenant id', () async {
    const resolver = FixedTenantResolver('acme');
    parity.equal(await resolver.resolve(const TenantResolutionContext()), 'acme');
  }, covers: ['TenantResolver', 'FixedTenantResolver', 'TenantResolutionContext']);

  await parity.check('TenantAwareDatabaseClient rewrites SQL with the renderer', () async {
    final delegate = RecordingDatabaseClient();
    delegate.seed('app_users', [
      {'id': 'u-1', 'tenant_id': 'acme'},
    ]);
    final tenantClient = TenantAwareDatabaseClient(
      delegate: delegate,
      resolver: const FixedTenantResolver('acme'),
      sqlPredicateRenderer: const DemoTenantRenderer(),
    );

    await tenantClient.query('SELECT * FROM app_users WHERE id = ?', parameters: ['u-1']);

    final statement = delegate.recorded.single;
    parity.contains(statement.sql, 'tenant_id = ?');
    parity.equal(statement.parameters, ['u-1', 'acme']);
  }, covers: ['TenantAwareDatabaseClient', 'SqlTenantPredicateRenderer', 'TenantSqlPredicate']);

  await parity.check('without a renderer SQL passes through unchanged', () async {
    final delegate = RecordingDatabaseClient();
    final tenantClient = TenantAwareDatabaseClient(
      delegate: delegate,
      resolver: const FixedTenantResolver('acme'),
    );

    await tenantClient.query('SELECT 1');

    parity.equal(delegate.recorded.single.sql, 'SELECT 1');
    parity.equal(tenantClient.getTenantField(), TenantAwareDatabaseClient.defaultTenantField);
    parity.isNull(tenantClient.getSqlPredicateRenderer());
    parity.isNotNull(tenantClient.getResolver());
  }, covers: ['TenantAwareDatabaseClient(defaults)']);

  await parity.check('ambient TenantContext is used when the resolver returns null', () async {
    final delegate = RecordingDatabaseClient();
    final tenantClient = TenantAwareDatabaseClient(
      delegate: delegate,
      sqlPredicateRenderer: const DemoTenantRenderer(),
    );

    await TenantContext.run('zone-tenant', () async {
      await tenantClient.query('SELECT * FROM app_users');
    });

    parity.contains(delegate.recorded.single.sql, 'tenant_id = ?');
    parity.equal(delegate.recorded.single.parameters, ['zone-tenant']);
  }, covers: ['TenantContext', 'TenantAwareDatabaseClient']);
}
