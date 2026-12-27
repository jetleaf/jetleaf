// sample_projects/data_app_custom_driver/lib/services/driver_parity.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sql.dart';

import '../domain/entities.dart';
import '../support/parity_report.dart';
import '../support/workshop_database_client.dart';
import '../support/workshop_sql_dialect.dart';

/// Exercises the application-defined driver and dialect directly, plus the
/// framework pieces that sit around them (registry, converters, cache,
/// callbacks, tenancy).
final class DriverParity {
  final ParityReport _report;
  final DatabaseDialect _dialect;
  final DialectRegistry _dialects;
  final TypeConverterRegistry _converters;
  final EntityMetadataRegistry _metadata;

  DriverParity(this._report, this._dialect, this._dialects, this._converters, this._metadata);

  Future<void> run() async {
    await _guarded('client', _clientBasics);
    await _guarded('dialect', _dialectBasics);
    await _guarded('configuration', _registryAndConverters);
    await _guarded('rendering', _rendering);
    await _guarded('cache', _cache);
    await _guarded('callbacks', _callbacks);
    await _guarded('tenancy', _tenancy);
  }

  /// Runs one section so a thrown error is reported instead of aborting the
  /// rest of the suite.
  Future<void> _guarded(String name, Future<void> Function() section) async {
    try {
      await section();
    } on Object catch (error) {
      _report.section('driver: $name (aborted)');
      _report.expect(false, '$name section threw', actual: error);
    }
  }

  // ---------------------------------------------------------------------------
  // The client itself
  // ---------------------------------------------------------------------------

  Future<void> _clientBasics() async {
    _report.section('driver: client');
    final client = WorkshopDatabaseClient.ephemeral();
    try {
      _report.expect(client.supportsSql(), 'supportsSql is true');
      _report.expect(client.supportsStreaming(), 'supportsStreaming is true');
      _report.expect(client.supportsSavepoints(), 'supportsSavepoints is true');
      _report.expect(client.supportsIsolationLevels(), 'supportsIsolationLevels is true');
      _report.expect(client.supportsDocuments(), 'supportsDocuments is true');
      _report.expect(await client.isValid(), 'isValid probes the connection');

      await client.execute('CREATE TABLE notes (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT, done INTEGER, at TEXT)');
      final inserted = await client.execute(
        'INSERT INTO notes (title, done, at) VALUES (?, ?, ?)',
        parameters: ['first', true, DateTime.utc(2026, 1, 2, 3, 4, 5)],
      );
      _report.expectEqual(inserted, 1, 'execute returns the affected row count');
      _report.expect((await client.getLastInsertId()) != null, 'getLastInsertId is populated');

      final rows = await client.query('SELECT title, done, at FROM notes');
      _report.expectEqual(rows.getLength(), 1, 'query returns the inserted row');
      _report.expectEqual(rows.getFirst()?['done'], 1, 'bool binds normalize to 0/1');
      _report.expect(
        (rows.getFirst()?['at'] as String?)?.startsWith('2026-01-02T03:04:05') ?? false,
        'DateTime binds normalize to ISO-8601',
        actual: rows.getFirst()?['at'],
      );

      // The prepared-statement cache is a design feature of this client.
      await client.query('SELECT title FROM notes');
      await client.query('SELECT title FROM notes');
      _report.expect(client.getStatementCacheSize() >= 1, 'statements are cached');
      _report.expect(client.getCacheHits() >= 1, 'a repeated statement hits the cache');

      await _transactions(client);
      await _readOnly(client);
      await _isolation(client);
      await _cursors(client);
      await _documents(client);

      await client.close();
      await client.close(); // idempotent
      var threw = false;
      try {
        await client.query('SELECT 1');
      } on StateError {
        threw = true;
      }
      _report.expect(threw, 'a closed client rejects queries');
    } finally {
      if (!(await _isClosed(client))) await client.close();
    }
  }

  Future<bool> _isClosed(WorkshopDatabaseClient client) async {
    try {
      await client.query('SELECT 1');
      return false;
    } on StateError {
      return true;
    }
  }

  Future<void> _transactions(WorkshopDatabaseClient client) async {
    await client.execute('CREATE TABLE tx_log (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT)');

    await client.beginTransaction();
    await client.execute('INSERT INTO tx_log (name) VALUES (?)', parameters: ['rolled-back']);
    await client.rollbackTransaction();
    _report.expectEqual((await client.query('SELECT * FROM tx_log')).getLength(), 0, 'rollback discards writes');

    await client.beginTransaction();
    await client.execute('INSERT INTO tx_log (name) VALUES (?)', parameters: ['committed']);
    await client.commitTransaction();
    _report.expectEqual((await client.query('SELECT * FROM tx_log')).getLength(), 1, 'commit keeps writes');

    // Nested begin becomes a savepoint in this client's frame stack.
    await client.beginTransaction();
    await client.execute("INSERT INTO tx_log (name) VALUES ('outer')");
    await client.beginTransaction();
    _report.expectEqual(client.getTransactionDepth(), 2, 'nested begin is tracked as depth 2');
    await client.execute("INSERT INTO tx_log (name) VALUES ('inner')");
    await client.rollbackTransaction();
    _report.expectEqual(client.getTransactionDepth(), 1, 'nested rollback pops one frame');
    await client.commitTransaction();
    final names = (await client.query('SELECT name FROM tx_log ORDER BY id')).getRows().map((row) => row['name']).toList();
    _report.expectEqual(names, ['committed', 'outer'], 'nested rollback keeps only the outer write');

    // Explicit savepoints.
    await client.beginTransaction();
    await client.execute("INSERT INTO tx_log (name) VALUES ('before-sp')");
    await client.createSavepoint('sp_one');
    await client.execute("INSERT INTO tx_log (name) VALUES ('after-sp')");
    await client.rollbackToSavepoint('sp_one');
    await client.releaseSavepoint('sp_one');
    await client.commitTransaction();
    final afterSp = (await client.query('SELECT name FROM tx_log ORDER BY id')).getRows().map((row) => row['name']).toList();
    _report.expectEqual(afterSp, ['committed', 'outer', 'before-sp'], 'explicit savepoint rollback');
  }

  Future<void> _readOnly(WorkshopDatabaseClient client) async {
    await client.setReadOnly(true);
    var blocked = false;
    try {
      await client.execute("INSERT INTO tx_log (name) VALUES ('nope')");
    } on StateError {
      blocked = true;
    }
    _report.expect(blocked, 'read-only mode rejects writes');
    _report.expect((await client.query('SELECT * FROM tx_log')).getLength() == 3, 'read-only mode allows reads');
    await client.setReadOnly(false);
    await client.execute("INSERT INTO tx_log (name) VALUES ('allowed-again')");
    _report.expect(true, 'writes work again after read-only is cleared');
  }

  Future<void> _isolation(WorkshopDatabaseClient client) async {
    await client.setIsolationLevel(Isolation.readUncommitted);
    _report.expectEqual(client.getIsolation(), Isolation.readUncommitted, 'isolation is applied and remembered');
    await client.setIsolationLevel(Isolation.serializable);
    _report.expectEqual(client.getIsolation(), Isolation.serializable, 'isolation can be changed');
  }

  Future<void> _cursors(WorkshopDatabaseClient client) async {
    await client.execute('CREATE TABLE cursor_rows (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT)');
    for (var i = 0; i < 3; i++) {
      await client.execute('INSERT INTO cursor_rows (name) VALUES (?)', parameters: ['row-$i']);
    }

    final cursor = await client.openCursor('SELECT name FROM cursor_rows ORDER BY id', requireStreaming: true);
    final seen = <String?>[];
    Map<String, Object?>? row;
    while ((row = await cursor.nextRow()) != null) {
      seen.add(row?['name'] as String?);
    }
    _report.expectEqual(seen, ['row-0', 'row-1', 'row-2'], 'streaming cursor yields every row');
    _report.expect(await cursor.nextRow() == null, 'exhausted cursor returns null');
    await cursor.close();
    await cursor.close();

    final limited = await client.queryWithOptions(
      'SELECT name FROM cursor_rows',
      options: const StatementOptions(maxRows: 1),
    );
    _report.expectEqual(limited.getLength(), 1, 'queryWithOptions honours maxRows');
  }

  Future<void> _documents(WorkshopDatabaseClient client) async {
    await client.ensureDocumentStore();
    await client.insertDocument('events', {'kind': 'a', 'weight': 1, 'tenant_id': 'acme'});
    await client.insertDocument('events', {'kind': 'b', 'weight': 5, 'tenant_id': 'acme'});
    await client.insertDocument('events', {'kind': 'c', 'weight': 9, 'tenant_id': 'beta'});

    _report.expectEqual(await client.countDocuments('events', {}), 3, 'document insert + count');
    _report.expectEqual((await client.findDocuments('events', {'weight': 5})).length, 1, 'document filter');
    _report.expectEqual(
      (await client.findDocuments('events', {}, sort: {'weight': -1}, limit: 2)).first['kind'],
      'c',
      'document sort + limit',
    );
    _report.expectEqual(
      (await client.findDocuments('events', {}, skip: 2)).length,
      1,
      'document skip',
    );
    _report.expectEqual(
      await client.updateDocuments('events', {'kind': 'a'}, {'weight': 42}),
      1,
      'document update',
    );
    _report.expectEqual(await client.deleteDocuments('events', {'kind': 'b'}), 1, 'document delete');
  }

  // ---------------------------------------------------------------------------
  // The dialect
  // ---------------------------------------------------------------------------

  Future<void> _dialectBasics() async {
    _report.section('driver: dialect');
    _report.expect(_dialect is WorkshopSqlDialect, 'the registered dialect is the app-defined one', actual: _dialect.runtimeType);
    _report.expectEqual(_dialect.getName(), WorkshopSqlDialect.dialectName, 'dialect name');
    _report.expect(_dialect.isRelational(), 'dialect is relational');
    _report.expect(_dialect is SqlDialect, 'dialect is a SqlDialect');
    _report.expectEqual(_dialect.escapeIdentifier('user name'), '`user name`', 'identifiers use backtick quoting');
    _report.expectEqual(_dialect.escapeIdentifier('a`b'), '`a``b`', 'embedded quotes are doubled');

    final sql = _dialect as SqlDialect;
    _report.expectEqual(sql.getParameterStyle(), SqlParameterStyle.questionMark, 'placeholder style');
    _report.expectEqual(sql.placeholderAt(0), '?', 'placeholderAt renders ?');
    _report.expect(sql.supportsReturning(), 'dialect declares RETURNING support');
    _report.expect(sql.supportsCreateIndexIfNotExists(), 'dialect declares index IF NOT EXISTS');
    _report.expect(!sql.supportsAlterColumn(), 'dialect declines ALTER COLUMN');
    _report.expect(sql.hasInlineAutoIncrementPrimaryKey(), 'dialect inlines the auto-increment key');
    _report.expectEqual(sql.getUnboundedLimitLiteral(), '-1', 'unbounded limit literal');

    final mapper = _dialect.getTypeMapper();
    _report.expect(mapper is WorkshopTypeMapper, 'type mapper is app-defined', actual: mapper.runtimeType);
    if (mapper is! WorkshopTypeMapper) return;
    _report.expectEqual(
      mapper.getColumnType(ColumnMetadata(name: 'int_col', property: 'intCol', fieldType: int)),
      'INTEGER',
      'integer type',
    );
    _report.expectEqual(
      mapper.getColumnType(ColumnMetadata(name: 'bool_col', property: 'boolCol', fieldType: bool)),
      'INTEGER',
      'boolean type',
    );
    _report.expectEqual(
      mapper.getColumnType(ColumnMetadata(name: 'date_col', property: 'dateCol', fieldType: DateTime)),
      'TEXT',
      'date/time type',
    );
    _report.expectEqual(
      sql.buildColumnType(
        _metadata.get<AppUser>(),
        ColumnMetadata(
          name: 'id',
          property: 'id',
          fieldType: int,
          isId: true,
          isGenerated: true,
          generationStrategy: GenerationStrategy.autoIncrement,
        ),
      ),
      'INTEGER PRIMARY KEY AUTOINCREMENT',
      'auto-increment type',
    );
  }

  Future<void> _registryAndConverters() async {
    _report.section('driver: configuration');
    _report.expect(
      _dialects.getDialect(WorkshopSqlDialect.dialectName) is WorkshopSqlDialect,
      'DataConfigurer registered the dialect in the DialectRegistry',
    );
    _report.expect(
      _converters.toColumn(const Money(1234), Money) == 1234,
      'DataConfigurer registered the custom type converter (toColumn)',
    );
    _report.expect(
      _converters.fromColumn(1234, Money) == const Money(1234),
      'custom converter round-trips (fromColumn)',
    );

    final Object factory = DefaultConnectionPoolFactory();
    _report.expect(factory is ConnectionPoolFactory, 'default pool factory implements the SPI');

    final metadata = _metadata.get<AppUser>();
    _report.expectEqual(metadata.getTableName(), 'app_users', 'metadata table name');
    _report.expect(metadata.getColumnByProperty('email') != null, 'metadata resolves property → column');
    _report.expect(metadata.getIndexes().isNotEmpty, 'metadata carries indexes');
    _report.expect(metadata.getIdColumn()?.getProperty() == 'id', 'metadata exposes the id column');
    _report.expect(metadata.getCreatedByColumn() != null, 'metadata exposes the auditing columns');
    _report.expect(metadata.getVersionColumn() != null, 'metadata exposes the version column');
    _report.expect(metadata.getNamedQuery('NamedRecord.byLabel') == null, 'named queries are per entity');
    _report.expect(
      _metadata.get<NamedRecord>().getNamedQuery('NamedRecord.byLabel') != null,
      'named query metadata is recorded',
    );
  }

  Future<void> _rendering() async {
    _report.section('driver: rendering');
    final client = WorkshopDatabaseClient.ephemeral();
    try {
      final metadata = _metadata.get<AppUser>();
      await client.execute(_dialect.buildCreateTableQuery(metadata));
      // Eager relationships are joined into rendered selects, so their tables
      // must exist even though this check only reads app_users.
      await client.execute(_dialect.buildCreateTableQuery(_metadata.get<AppProfile>()));
      await client.execute(_dialect.buildCreateTableQuery(_metadata.get<OrderLine>()));
      _report.expect(await client.tableExists(metadata.getTableName()), 'dialect DDL creates the table');
      _report.expect(
        (await client.tableColumns(metadata.getTableName())).contains('email_address'),
        'DDL created mapped column names',
      );
      _report.expect(
        (await client.tableIndexes(metadata.getTableName())).isNotEmpty,
        'DDL created indexes',
      );

      await client.execute(
        'INSERT INTO app_users (id, email_address, display_name, age, version) VALUES (?, ?, ?, ?, ?)',
        parameters: ['u1', 'spec@example.com', 'Spec User', 30, 0],
      );

      final specification = DefaultSpecification<AppUser>.equal('email', 'spec@example.com')
          .and(DefaultSpecification<AppUser>.greaterThan('age', 10));
      final criteria = specification.toQueryCriteria(metadata);
      final rendered = _dialect.renderQuery(criteria);
      _report.expect(rendered.getSql().contains('`app_users`'), 'rendered SQL uses the dialect quoting', actual: rendered.getSql());
      _report.expect(rendered.getParameters().length == 2, 'rendered SQL binds two parameters', actual: rendered.getParameters());
      final result = await client.query(rendered.getSql(), parameters: rendered.getParameters());
      _report.expectEqual(result.getLength(), 1, 'rendered SQL executes on the custom client');

      final countCriteria = DefaultSpecification<AppUser>.equal('email', 'spec@example.com')
          .toQueryCriteria(metadata, type: QueryType.count);
      final count = await client.query(
        _dialect.renderQuery(countCriteria).getSql(),
        parameters: _dialect.renderQuery(countCriteria).getParameters(),
      );
      _report.expectEqual(count.getFirst()?.values.first, 1, 'count criteria renders and executes');

      final example = Example.of(AppUser()..displayName = 'Spec User');
      final predicate = const ExamplePredicateBuilder().build(example, metadata);
      _report.expect(predicate.getCriterion() != null, 'Example predicate is built');

      final update = _dialect.buildUpdateQuery(metadata);
      _report.expect(update.contains('UPDATE'), 'buildUpdateQuery renders UPDATE', actual: update);
      final delete = _dialect.buildDeleteQuery(metadata);
      _report.expect(delete.contains('DELETE'), 'buildDeleteQuery renders DELETE', actual: delete);
      final insert = _dialect.buildInsertQuery(metadata);
      _report.expect(insert.contains('INSERT INTO'), 'buildInsertQuery renders INSERT', actual: insert);
      final index = _dialect.buildCreateIndexQuery(metadata, metadata.getIndexes().first);
      _report.expect(index.contains('INDEX'), 'buildCreateIndexQuery renders INDEX', actual: index);
      final drop = _dialect.buildDropTableQuery(metadata);
      _report.expect(drop.contains('DROP TABLE'), 'buildDropTableQuery renders DROP', actual: drop);
    } finally {
      await client.close();
    }
  }

  // ---------------------------------------------------------------------------
  // Cache, callbacks, tenancy
  // ---------------------------------------------------------------------------

  Future<void> _cache() async {
    _report.section('driver: cache');
    final cache = DefaultRepositoryCache(maxEntries: 4);
    cache.put('a', 1);
    _report.expect(cache.contains('a'), 'RepositoryCache.put + contains');
    _report.expectEqual(cache.get('a'), 1, 'RepositoryCache.get');
    cache.evict('a');
    _report.expect(!cache.contains('a'), 'RepositoryCache.evict');

    final manager = DefaultRepositoryCacheManager(
      maxEntriesPerRegion: 8,
      evictionPolicy: CacheEvictionPolicy.onDelete,
    );
    manager.put(AppUser, 'u1', 'byId', 'cached-user');
    _report.expect(manager.contains(AppUser, 'u1', 'byId'), 'RepositoryCacheManager.put');
    _report.expectEqual(manager.get(AppUser, 'u1', 'byId'), 'cached-user', 'RepositoryCacheManager.get');
    manager.onDelete(AppUser, 'u1');
    _report.expect(!manager.contains(AppUser, 'u1', 'byId'), 'RepositoryCacheManager evicts on delete');
    manager.evictAll();

    final delegate = WorkshopDatabaseClient.ephemeral();
    final caching = CachingDatabaseClient(delegate: delegate);
    await delegate.execute('CREATE TABLE cached_rows (id INTEGER PRIMARY KEY, value TEXT)');
    await delegate.execute("INSERT INTO cached_rows (id, value) VALUES (1, 'one')");
    final first = await caching.query('SELECT * FROM cached_rows');
    final second = await caching.query('SELECT * FROM cached_rows');
    _report.expectEqual(delegate.getQueryCount(), 1, 'CachingDatabaseClient serves the second query from cache');
    _report.expect(first.getLength() == second.getLength(), 'cached result matches');
    await caching.execute("INSERT INTO cached_rows (id, value) VALUES (2, 'two')");
    final afterWrite = await caching.query('SELECT * FROM cached_rows');
    _report.expectEqual(afterWrite.getLength(), 2, 'a write evicts the cache');
    await delegate.close();
  }

  Future<void> _callbacks() async {
    _report.section('driver: callbacks');
    final callbacks = DefaultEntityCallbacks([_UppercaseCallback()]);
    final result = callbacks.invokeBeforeSave(_SimpleValue('hello'), 'change');
    _report.expectEqual(result.value, 'HELLO', 'EntityCallbacks dispatches BeforeSaveCallback');
  }

  Future<void> _tenancy() async {
    _report.section('driver: tenancy');
    _report.expect(!TenantContext.hasTenant(), 'no tenant outside a zone');
    var missingThrew = false;
    try {
      TenantContext.requireCurrent();
    } on Object {
      missingThrew = true;
    }
    _report.expect(missingThrew, 'requireCurrent throws without a tenant');

    final delegate = WorkshopDatabaseClient.ephemeral();
    final client = TenantAwareDatabaseClient(
      delegate: delegate,
      resolver: const FixedTenantResolver('acme'),
      tenantField: 'tenant_id',
    );
    try {
      await client.insertDocument('invoices', {'number': 'INV-1'});
      await client.insertDocument('invoices', {'number': 'INV-2'});
      _report.expectEqual(await client.countDocuments('invoices', {}), 2, 'tenant resolver stamps documents');

      final beta = await TenantContext.run('beta', () => delegate.countDocuments('invoices', {'tenant_id': 'beta'}));
      _report.expectEqual(beta, 0, 'another tenant sees nothing');
      final acme = await TenantContext.run('acme', () => delegate.countDocuments('invoices', {'tenant_id': 'acme'}));
      _report.expectEqual(acme, 2, 'the owning tenant sees its documents');
      _report.expectEqual(await TenantContext.run('acme', () async => TenantContext.requireCurrent()), 'acme', 'TenantContext.run binds the zone');
    } finally {
      await delegate.close();
    }
  }
}

class _SimpleValue {
  String value;

  _SimpleValue(this.value);
}

final class _UppercaseCallback extends AbstractEntityCallback<_SimpleValue> implements BeforeSaveCallback<_SimpleValue> {
  @override
  _SimpleValue onBeforeSave(_SimpleValue entity, Object aggregateChange) => _SimpleValue(entity.value.toUpperCase());

  @override
  bool supports(Object? entity) => entity is _SimpleValue;
}