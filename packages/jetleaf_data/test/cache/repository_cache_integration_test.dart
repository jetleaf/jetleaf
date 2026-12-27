// test/cache/repository_cache_integration_test.dart
//
// Proves the cache decorator is usable as a repository's DatabaseClient:
// repository reads are served from the cache and a write invalidates them.
// Metadata and dialect are built by hand so the test depends on neither the
// AOT registry nor an engine package.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

/// Minimal entity mapped by the hand-built metadata below.
final class CachedUser {
  int id = 0;
  String name = '';
}

/// Type mapper with no behaviour; the dialect contract has no mapper methods.
final class _TestTypeMapper implements TypeMapper {}

/// Dialect that renders one fixed select and never maps rows.
final class _TestDialect extends DatabaseDialect {
  const _TestDialect();

  @override
  String getName() => 'test';

  @override
  bool isRelational() => true;

  @override
  TypeMapper getTypeMapper() => _TestTypeMapper();

  @override
  String escapeIdentifier(String identifier) => '"$identifier"';

  @override
  RenderedQuery renderQuery(QueryCriteria criteria) =>
      RenderedQuery(sql: 'SELECT * FROM cached_users WHERE id = ?', parameters: const [1]);

  @override
  String buildInsertQuery(EntityMetadata<dynamic> metadata) => 'INSERT INTO cached_users DEFAULT VALUES';

  @override
  String buildUpdateQuery(EntityMetadata<dynamic> metadata) => 'UPDATE cached_users SET name = ?';

  @override
  String buildDeleteQuery(EntityMetadata<dynamic> metadata) => 'DELETE FROM cached_users';

  @override
  String buildCreateTableQuery(EntityMetadata<dynamic> metadata) => 'CREATE TABLE cached_users (id INT)';

  @override
  String buildCreateIndexQuery(EntityMetadata<dynamic> metadata, EntityIndex index) =>
      'CREATE INDEX idx_cached_users ON cached_users (id)';

  @override
  String buildDropTableQuery(EntityMetadata<dynamic> metadata) => 'DROP TABLE cached_users';
}

/// Builds metadata for [CachedUser] without touching the runtime registry.
EntityMetadata<CachedUser> cachedUserMetadata() => EntityMetadata<CachedUser>(
      entityClass: Class<CachedUser>(null, PackageNames.DATA),
      entityType: CachedUser,
      simpleName: 'CachedUser',
      tableName: 'cached_users',
      columns: const [
        ColumnMetadata(name: 'id', property: 'id', fieldType: int, isId: true),
        ColumnMetadata(name: 'name', property: 'name', fieldType: String),
      ],
      relationships: const [],
      indexes: const [],
      fields: const {},
    );

void main() {
  test('repository reads hit the cache and a write invalidates them', () async {
    final delegate = FakeDatabaseClient(defaultRows: const []);
    final caching = CachingDatabaseClient(delegate: delegate);
    final repository = SimpleJetleafRepository<CachedUser, int>(
      cachedUserMetadata(),
      caching,
      const _TestDialect(),
    );

    await repository.findById(1);
    await repository.findById(1);
    expect(delegate.recorded.length, 1, reason: 'the second lookup is a cache hit');

    await caching.execute('UPDATE cached_users SET name = ?', parameters: ['Grace']);

    await repository.findById(1);
    expect(delegate.recorded.length, 3, reason: 'the write invalidated the cached_users entries');
    expect(caching.getEvictions(), greaterThanOrEqualTo(1));
  });
}
