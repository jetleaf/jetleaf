// test/tenancy/tenancy_test.dart
//
// Unit coverage for the tenant context holder, the resolvers and the
// tenant-aware database client. Uses the recording fake driver.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/src/tenancy/tenant_aware_database_client.dart';
import 'package:jetleaf_data/src/tenancy/tenant_context.dart';
import 'package:jetleaf_data/src/tenancy/tenant_resolver.dart';
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

final class _AppendPredicateRenderer implements SqlTenantPredicateRenderer {
  @override
  TenantSqlPredicate render(String sql, List<Object?> parameters, String tenantId) =>
      TenantSqlPredicate('$sql AND tenant_id = ?', [...parameters, tenantId]);
}

void main() {
  group('TenantContext', () {
    test('runs work inside a tenant zone and restores afterwards', () async {
      expect(TenantContext.getCurrent(), isNull);

      final seen = await TenantContext.run('acme', () async {
        expect(TenantContext.getCurrent(), 'acme');
        expect(TenantContext.hasTenant(), isTrue);
        return TenantContext.requireCurrent();
      });

      expect(seen, 'acme');
      expect(TenantContext.getCurrent(), isNull);
    });

    test('a null binding shadows an outer tenant', () async {
      await TenantContext.run('acme', () async {
        final inner = TenantContext.runSync(null, () => TenantContext.getCurrent());
        expect(inner, isNull);
        expect(TenantContext.getCurrent(), 'acme');
      });
    });

    test('requireCurrent throws without a tenant', () {
      expect(() => TenantContext.requireCurrent(), throwsA(isA<IllegalStateException>()));
    });
  });

  group('TenantResolutionContext', () {
    test('reads headers case-insensitively and compares by value', () {
      const context = TenantResolutionContext(headers: {'X-Tenant-Id': 'acme'});

      expect(context.getHeader('x-tenant-id'), 'acme');
      expect(context.getHeader('missing'), isNull);
      expect(context, const TenantResolutionContext(headers: {'X-Tenant-Id': 'acme'}));
    });
  });

  group('FixedTenantResolver', () {
    test('always returns the pinned tenant', () async {
      const resolver = FixedTenantResolver('acme');

      expect(await resolver.resolve(const TenantResolutionContext()), 'acme');
      expect(resolver.getTenantId(), 'acme');
    });
  });

  group('HeaderTenantResolver', () {
    test('reads the configured header case-insensitively', () async {
      const resolver = HeaderTenantResolver(headerName: 'X-Tenant-Id');

      expect(
        await resolver.resolve(const TenantResolutionContext(headers: {'x-tenant-id': ' acme '})),
        'acme',
      );
      expect(resolver.getHeaderName(), 'X-Tenant-Id');
    });

    test('falls back to the secondary header', () async {
      const resolver = HeaderTenantResolver(headerName: 'X-Tenant', fallbackHeader: 'X-Legacy-Tenant');

      expect(
        await resolver.resolve(const TenantResolutionContext(headers: {'X-Legacy-Tenant': 'legacy'})),
        'legacy',
      );
      expect(resolver.getFallbackHeader(), 'X-Legacy-Tenant');
    });

    test('treats an empty header as absent', () async {
      const resolver = HeaderTenantResolver();

      expect(await resolver.resolve(const TenantResolutionContext(headers: {'X-Tenant-Id': '   '})), isNull);
    });
  });

  group('TenantAwareDatabaseClient', () {
    test('appends the tenant to document filters', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(
        delegate: delegate,
        resolver: const FixedTenantResolver('acme'),
      );

      await client.findDocuments('users', {'active': true});
      await client.countDocuments('users', {'active': true});
      await client.deleteDocuments('users', {'active': true});
      await client.updateDocuments('users', {'active': true}, {r'$set': {'active': false}});

      final filters = delegate.recorded.map((statement) => statement.parameters.first).toList();
      for (final filter in filters) {
        expect(filter, containsPair('tenant_id', 'acme'));
        expect(filter, containsPair('active', true));
      }
    });

    test('combines an existing tenant field with \$and', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(
        delegate: delegate,
        resolver: const FixedTenantResolver('acme'),
      );

      await client.findDocuments('users', {'tenant_id': 'other', 'active': true});

      final filter = delegate.recorded.single.parameters.first as Map<String, Object?>;
      expect(filter[r'$and'], isNotNull);
    });

    test('stamps the tenant on inserted documents', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(
        delegate: delegate,
        resolver: const FixedTenantResolver('acme'),
      );

      final inserted = await client.insertDocument('users', {'name': 'Alice'});

      expect(inserted['tenant_id'], 'acme');
      expect(inserted['name'], 'Alice');
    });

    test('uses a custom tenant field', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(
        delegate: delegate,
        resolver: const FixedTenantResolver('acme'),
        tenantField: 'org_id',
      );

      await client.findDocuments('users', {});
      expect(delegate.recorded.single.parameters.first, containsPair('org_id', 'acme'));
      expect(client.getTenantField(), 'org_id');
    });

    test('falls back to the ambient TenantContext', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(delegate: delegate);

      await TenantContext.run('zone-tenant', () => client.findDocuments('users', {}));

      expect(delegate.recorded.single.parameters.first, containsPair('tenant_id', 'zone-tenant'));
    });

    test('passes through unchanged without a tenant', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(delegate: delegate);

      await client.findDocuments('users', {'active': true});

      expect(delegate.recorded.single.parameters.first, {'active': true});
    });

    test('resolves the tenant from a supplied context', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(
        delegate: delegate,
        resolver: const HeaderTenantResolver(),
        contextProvider: () => const TenantResolutionContext(headers: {'X-Tenant-Id': 'header-tenant'}),
      );

      await client.findDocuments('users', {});

      expect(delegate.recorded.single.parameters.first, containsPair('tenant_id', 'header-tenant'));
    });

    test('does not rewrite SQL without a predicate renderer', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(
        delegate: delegate,
        resolver: const FixedTenantResolver('acme'),
      );

      await client.query('SELECT * FROM users', parameters: [1]);

      expect(delegate.recorded.single.sql, 'SELECT * FROM users');
      expect(delegate.recorded.single.parameters, [1]);
      expect(client.getSqlPredicateRenderer(), isNull);
    });

    test('applies the SQL predicate hook to query and execute', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(
        delegate: delegate,
        resolver: const FixedTenantResolver('acme'),
        sqlPredicateRenderer: _AppendPredicateRenderer(),
      );

      await client.query('SELECT * FROM users WHERE id = ?', parameters: [1]);
      await client.execute('DELETE FROM users WHERE id = ?', parameters: [2]);

      expect(delegate.recorded[0].sql, 'SELECT * FROM users WHERE id = ? AND tenant_id = ?');
      expect(delegate.recorded[0].parameters, [1, 'acme']);
      expect(delegate.recorded[1].sql, 'DELETE FROM users WHERE id = ? AND tenant_id = ?');
      expect(delegate.recorded[1].parameters, [2, 'acme']);
    });

    test('delegates transaction control and close', () async {
      final delegate = FakeDatabaseClient();
      final client = TenantAwareDatabaseClient(delegate: delegate);

      await client.beginTransaction();
      await client.commitTransaction();
      await client.rollbackTransaction();
      await client.close();

      expect(delegate.transactionBeginCount, 1);
      expect(delegate.transactionCommitCount, 1);
      expect(delegate.transactionRollbackCount, 1);
      expect(delegate.closeCount, 1);
      expect(client.getDelegate(), same(delegate));
      expect(client.getResolver(), isNull);
    });
  });
}
