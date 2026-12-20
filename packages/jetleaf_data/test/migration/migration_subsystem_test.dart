// test/migration/migration_subsystem_test.dart
//
// Independent coverage for the migration subsystem. It deliberately does not
// import the generated AOT registry, so it can run even while unrelated
// repository-proxy tests are being updated.

import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/mongo.dart';
import 'package:jetleaf_data/sqlite.dart';
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

String _normalize(String sql) => sql
    .toLowerCase()
    .replaceAll('"', '')
    .replaceAll('`', '')
    .replaceAll('\n', ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Maintains the `jetleaf_schema_migrations` table for [FakeDatabaseClient].
final class _HistoryBackend {
  final List<Map<String, Object?>> rows = [];

  void install(FakeDatabaseClient client) {
    client.when((sql, params) {
      final normalized = _normalize(sql);

      if (normalized.startsWith('select') &&
          normalized.contains('from jetleaf_schema_migrations')) {
        return QueryResult.fromRows(rows.map(Map<String, Object?>.from).toList());
      }

      if (normalized.startsWith('insert into jetleaf_schema_migrations')) {
        rows.add({
          'version': params[0],
          'description': params[1],
          'checksum': params[2],
          'applied_at': params[3],
          'type': params.length > 4 ? params[4] : 'versioned',
          'installed_by': params.length > 5 ? params[5] : '',
          'execution_time': params.length > 6 ? params[6] : 0,
          'success': params.length > 7 ? params[7] : true,
        });
        return QueryResult.affected(1);
      }

      if (normalized.startsWith('delete from jetleaf_schema_migrations')) {
        rows.removeWhere((row) => row['version'] == params[0]);
        return QueryResult.affected(1);
      }

      if (normalized.startsWith('drop table') && normalized.contains('jetleaf_schema_migrations')) {
        rows.clear();
        return QueryResult.affected(0);
      }

      if (normalized.startsWith('update jetleaf_schema_migrations')) {
        for (final row in rows) {
          if (row['version'] == params[1]) row['checksum'] = params[0];
        }
        return QueryResult.affected(1);
      }

      return null;
    });
  }
}

ConfigurableMigrationEngine _engine({
  required FakeDatabaseClient client,
  required List<Migration> migrations,
  DatabaseDialect? dialect,
  MigrationProperties? properties,
  MigrationHistoryRepository? history,
  EntityMigrationGenerator? generator,
  Iterable<Type> Function()? entityTypes,
  MigrationOperationsFactory? operationsFactory,
}) {
  final activeDialect = dialect ?? const SqliteDialect();
  final activeProperties = properties ?? MigrationProperties();
  final activeHistory = history ??
      (activeDialect is SqlDialect
          ? SqlMigrationHistoryRepository(
              client: client,
              dialect: activeDialect,
              tableName: activeProperties.table,
            )
          : DocumentMigrationHistoryRepository(
              client: client,
              collectionName: activeProperties.table,
            ));

  return DefaultMigrationEngine(
    client: client,
    dialect: activeDialect,
    historyRepository: activeHistory,
    lockManager: NoOpMigrationLockManager(),
    sources: [ListMigrationSource(migrations)],
    properties: activeProperties,
    generator: generator,
    entityTypeProvider: entityTypes,
    operationsFactory: operationsFactory,
  );
}

Migration _v1() => SqlMigration(
      MigrationVersion.parse('V1__create_users'),
      const ['CREATE TABLE IF NOT EXISTS "users" ("id" INTEGER PRIMARY KEY)'],
      undoStatements: const ['DROP TABLE IF EXISTS "users"'],
    );

Migration _v2() => SqlMigration(
      MigrationVersion.parse('V2__add_email'),
      const ['ALTER TABLE "users" ADD COLUMN "email" TEXT'],
    );

void main() {
  group('MigrationVersion', () {
    test('tryParse returns null for malformed input', () {
      expect(MigrationVersion.tryParse('1.x'), isNull);
      expect(MigrationVersion.tryParse('V2__seed')!.getValue(), '2');
    });
  });

  group('SqlStatementSplitter', () {
    test('ignores semicolons in strings, comments, and dollar quotes', () {
      const script = '''
CREATE TABLE users (name TEXT);
INSERT INTO users VALUES ('a;b');
-- a comment; with a semicolon
UPDATE users SET name = \$\$x;y\$\$ WHERE name = 'z';
''';
      final statements = const SqlStatementSplitter().split(script);
      expect(statements, hasLength(3));
      expect(statements[1], contains("'a;b'"));
      expect(statements[2], contains(r'$$x;y$$'));
    });
  });

  group('DefaultMigrationNamingStrategy', () {
    const naming = DefaultMigrationNamingStrategy();

    test('parses versioned, repeatable, and undo names', () {
      expect(naming.isMigration('V1_2__create_users.sql'), isTrue);
      expect(naming.parseType('V1_2__create_users.sql'), MigrationType.versioned);
      expect(naming.parseVersion('V1_2__create_users.sql')!.getValue(), '1.2');
      expect(naming.parseDescription('V1_2__create_users.sql'), 'create users');

      expect(naming.parseType('R__seed_reference.sql'), MigrationType.repeatable);
      expect(naming.parseVersion('R__seed_reference.sql'), isNull);
      expect(naming.parseDescription('R__seed_reference.sql'), 'seed reference');

      expect(naming.parseType('U1__drop_users.sql'), MigrationType.undo);
      expect(naming.parseVersion('nested/dir/V4__later.sql')!.getValue(), '4');
      expect(naming.isMigration('notes.txt'), isFalse);
    });
  });

  group('PlaceholderReplacer', () {
    test('resolves explicit values, defaults, and reports missing keys', () {
      const replacer = PlaceholderReplacer(placeholders: {'schema': 'app'});
      expect(replacer.replace(r'CREATE TABLE ${schema}.users'), 'CREATE TABLE app.users');
      expect(replacer.replace(r'SELECT ${missing:fallback}'), 'SELECT fallback');
      expect(() => replacer.replace(r'SELECT ${missing}'), throwsA(isA<MigrationException>()));
    });

    test('supports custom delimiters and can be disabled', () {
      const custom = PlaceholderReplacer(placeholders: {'x': 'y'}, prefix: '{{', suffix: '}}');
      expect(custom.replace('SELECT {{x}}'), 'SELECT y');

      const disabled = PlaceholderReplacer(replacement: false);
      expect(disabled.replace(r'SELECT ${x}'), r'SELECT ${x}');
    });
  });

  group('DefaultSchemaDiffer', () {
    test('detects created tables, added/altered/dropped columns and indexes', () {
      final previous = SchemaSnapshot(tables: {
        'users': SchemaTable(name: 'users', columns: {
          'id': const SchemaColumn(name: 'id', type: 'INTEGER', primaryKey: true),
          'email': const SchemaColumn(name: 'email', type: 'TEXT'),
        }),
      });
      final current = SchemaSnapshot(tables: {
        'users': SchemaTable(name: 'users', columns: {
          'id': const SchemaColumn(name: 'id', type: 'INTEGER', primaryKey: true),
          'email': const SchemaColumn(name: 'email', type: 'VARCHAR(255)', nullable: false),
          'name': const SchemaColumn(name: 'name', type: 'TEXT'),
        }, indexes: {
          'idx_users_name': const SchemaIndex(name: 'idx_users_name', columnList: 'name'),
        }),
        'orders': SchemaTable(name: 'orders', columns: {
          'id': const SchemaColumn(name: 'id', type: 'INTEGER', primaryKey: true),
        }),
      });

      final diff = const DefaultSchemaDiffer().diff(previous, current);
      final kinds = diff.getChanges().map((change) => change.getKind()).toList();

      expect(kinds, contains(SchemaChangeKind.createTable));
      expect(kinds, contains(SchemaChangeKind.addColumn));
      expect(kinds, contains(SchemaChangeKind.alterColumn));
      expect(kinds, contains(SchemaChangeKind.addIndex));
      expect(diff.hasDestructiveChanges(), isTrue);
    });
  });

  group('MigrationEngine', () {
    late FakeDatabaseClient client;
    late _HistoryBackend backend;

    setUp(() {
      client = FakeDatabaseClient();
      backend = _HistoryBackend()..install(client);
    });

    test('applies pending migrations in version order and records them', () async {
      final engine = _engine(client: client, migrations: [_v2(), _v1()]);
      final result = await engine.migrate();

      expect(result.getApplied().map((row) => row.getVersion()), ['1', '2']);
      expect(
        client.recorded.any((statement) => statement.sql.contains('CREATE TABLE IF NOT EXISTS "users"')),
        isTrue,
      );
      expect(backend.rows, hasLength(2));
    });

    test('skips already-applied migrations', () async {
      await _engine(client: client, migrations: [_v1(), _v2()]).migrate();

      client.recorded.clear();
      final second = await _engine(client: client, migrations: [_v1(), _v2()]).migrate();

      expect(second.getApplied(), isEmpty);
      expect(
        client.recorded.any((statement) => statement.sql.contains('CREATE TABLE IF NOT EXISTS "users"')),
        isFalse,
      );
    });

    test('aborts on checksum drift', () async {
      await _engine(client: client, migrations: [_v1()]).migrate();

      final tampered = SqlMigration(
        MigrationVersion.parse('V1__create_users'),
        const ['CREATE TABLE IF NOT EXISTS "users" ("id" INTEGER PRIMARY KEY, "extra" TEXT)'],
      );

      expect(
        () => _engine(client: client, migrations: [tampered]).migrate(),
        throwsA(isA<MigrationException>().having((error) => error.message, 'message', contains('Checksum mismatch'))),
      );
    });

    test('rejects duplicate identities before applying anything', () async {
      expect(
        () => _engine(client: client, migrations: [_v1(), _v1()]).migrate(),
        throwsA(isA<MigrationException>().having((error) => error.message, 'message', contains('Duplicate'))),
      );
    });

    test('rolls back a failing migration and records the failure', () async {
      client.when((sql, _) {
        if (sql.contains('BOOM')) throw StateError('syntax error');
        return null;
      });

      final failing = SqlMigration(MigrationVersion.parse('V1__boom'), const ['BOOM']);

      await expectLater(
        () => _engine(client: client, migrations: [failing]).migrate(),
        throwsA(isA<MigrationException>()),
      );

      expect(client.transactionRollbackCount, 1);
      expect(client.transactionCommitCount, 0);
      expect(backend.rows.single['success'], isFalse);
    });

    test('re-runs repeatable migrations only when their checksum changes', () async {
      final seed = SqlMigration(
        MigrationVersion(const [0], 'seed'),
        const ["INSERT INTO users VALUES ('a')"],
        type: MigrationType.repeatable,
      );

      final first = await _engine(client: client, migrations: [seed]).migrate();
      expect(first.getApplied(), hasLength(1));

      final unchanged = await _engine(client: client, migrations: [seed]).migrate();
      expect(unchanged.getApplied(), isEmpty);

      final changedSeed = SqlMigration(
        MigrationVersion(const [0], 'seed'),
        const ["INSERT INTO users VALUES ('b')"],
        type: MigrationType.repeatable,
      );
      final rerun = await _engine(client: client, migrations: [changedSeed]).migrate();
      expect(rerun.getApplied(), hasLength(1));
      expect(backend.rows, hasLength(1));
    });

    test('baseline suppresses older migrations', () async {
      final properties = MigrationProperties()
        ..baselineOnMigrate = true
        ..baselineVersion = '2';
      final v3 = SqlMigration(MigrationVersion.parse('V3__later'), const ['CREATE TABLE later (id INTEGER)']);

      final result = await _engine(
        client: client,
        migrations: [_v1(), v3],
        properties: properties,
      ).migrate();

      expect(result.getApplied().map((row) => row.getVersion()), ['3']);
      expect(backend.rows.map((row) => row['version']), containsAll(['2', '3']));
    });

    test('rejects out-of-order migrations unless enabled', () async {
      await _engine(client: client, migrations: [_v2()]).migrate();

      await expectLater(
        () => _engine(client: client, migrations: [_v1(), _v2()]).migrate(),
        throwsA(isA<MigrationException>()),
      );

      final properties = MigrationProperties()..outOfOrder = true;
      final result = await _engine(
        client: client,
        migrations: [_v1(), _v2()],
        properties: properties,
      ).migrate();
      expect(result.getApplied().map((row) => row.getVersion()), ['1']);
    });

    test('repair removes failed rows and realigns checksums', () async {
      await _engine(client: client, migrations: [_v1()]).migrate();
      backend.rows.single['checksum'] = 'stale';
      backend.rows.add({
        'version': '9',
        'description': 'broken',
        'checksum': 'x',
        'applied_at': DateTime.now().toUtc().toIso8601String(),
        'type': 'versioned',
        'installed_by': 'test',
        'execution_time': 0,
        'success': false,
      });

      final result = await _engine(client: client, migrations: [_v1()]).repair();

      expect(result.getReverted(), hasLength(1));
      expect(backend.rows, hasLength(1));
      expect(backend.rows.single['checksum'], isNot('stale'));
    });

    test('undo reverses the latest versioned migration', () async {
      await _engine(client: client, migrations: [_v1()]).migrate();
      client.recorded.clear();

      final result = await _engine(client: client, migrations: [_v1()]).undo();

      expect(result.getReverted().map((row) => row.getVersion()), ['1']);
      expect(backend.rows, isEmpty);
      expect(client.recorded.any((statement) => statement.sql.contains('DROP TABLE IF EXISTS "users"')), isTrue);
    });

    test('undo migrations are not applied by migrate', () async {
      final undo = SqlMigration(
        MigrationVersion.parse('V1__drop_users'),
        const ['DROP TABLE "users"'],
        type: MigrationType.undo,
      );

      final result = await _engine(client: client, migrations: [undo]).migrate();

      expect(result.getApplied(), isEmpty);
      expect(
        client.recorded.any((statement) => statement.sql.contains('DROP TABLE "users"')),
        isFalse,
      );
    });

    test('dry-run executes no migration DDL and records nothing', () async {
      final properties = MigrationProperties()..dryRun = true;

      final result = await _engine(
        client: client,
        migrations: [_v1()],
        properties: properties,
      ).migrate();

      expect(result.getApplied(), isEmpty);
      expect(backend.rows, isEmpty);
      expect(
        client.recorded.any((statement) => statement.sql.contains('CREATE TABLE IF NOT EXISTS "users"')),
        isFalse,
      );
    });

    test('skip-executing-migrations resolves without applying', () async {
      final properties = MigrationProperties()..skipExecutingMigrations = true;

      final result = await _engine(
        client: client,
        migrations: [_v1()],
        properties: properties,
      ).migrate();

      expect(result.getApplied(), isEmpty);
      expect(backend.rows, isEmpty);
      expect(
        client.recorded.any((statement) => statement.sql.contains('CREATE TABLE IF NOT EXISTS "users"')),
        isFalse,
      );
    });

    test('init SQL statements run before migrations', () async {
      final properties = MigrationProperties()
        ..initSqls = ['CREATE TABLE init_marker (id INTEGER)'];

      await _engine(client: client, migrations: [_v1()], properties: properties).migrate();

      final statements = client.recorded.map((statement) => statement.sql).toList();
      final initIndex = statements.indexWhere((sql) => sql.contains('init_marker'));
      final migrationIndex = statements.indexWhere((sql) => sql.contains('CREATE TABLE IF NOT EXISTS "users"'));
      expect(initIndex, isNonNegative);
      expect(initIndex, lessThan(migrationIndex));
    });

    test('ignore-migration-patterns suppresses missing-migration errors', () async {
      await _engine(client: client, migrations: [_v1()]).migrate();

      await expectLater(
        () => _engine(client: client, migrations: const []).migrate(),
        throwsA(isA<MigrationException>()),
      );

      final properties = MigrationProperties()..ignoreMigrationPatterns = ['*:missing'];
      final result = await _engine(
        client: client,
        migrations: const [],
        properties: properties,
      ).migrate();
      expect(result.getApplied(), isEmpty);
    });

    test('clean-on-validation-error resets the history and re-applies', () async {
      await _engine(client: client, migrations: [_v1()]).migrate();

      final tampered = SqlMigration(
        MigrationVersion.parse('V1__create_users'),
        const ['CREATE TABLE IF NOT EXISTS "users" ("id" INTEGER PRIMARY KEY, "extra" TEXT)'],
      );
      final properties = MigrationProperties()
        ..cleanOnValidationError = true
        ..cleanDisabled = false;

      final result = await _engine(
        client: client,
        migrations: [tampered],
        properties: properties,
      ).migrate();

      expect(result.getApplied(), hasLength(1));
      expect(
        client.recorded.any((statement) => statement.sql.contains('DROP TABLE IF EXISTS "jetleaf_schema_migrations"')),
        isTrue,
      );
    });

    test('a custom operations factory replaces execution', () async {
      final factory = _CountingOperationsFactory();

      await _engine(
        client: client,
        migrations: [_v1()],
        operationsFactory: factory,
      ).migrate();

      expect(factory.created, 1);
      expect(
        client.recorded.any((statement) => statement.sql.contains('CREATE TABLE IF NOT EXISTS "users"')),
        isFalse,
      );
    });

    test('dry-run writes statements to dry-run-output when configured', () async {
      final directory = await Directory.systemTemp.createTemp('jetleaf_dry_run_');
      addTearDown(() => directory.delete(recursive: true));
      final output = '${directory.path}/dry.sql';

      final properties = MigrationProperties()
        ..dryRun = true
        ..dryRunOutput = output;

      await _engine(client: client, migrations: [_v1()], properties: properties).migrate();

      final written = await File(output).readAsString();
      expect(written, contains('CREATE TABLE IF NOT EXISTS "users"'));
    });

    test('document history works with a document dialect', () async {
      final mongoClient = FakeDatabaseClient();
      final engine = _engine(
        client: mongoClient,
        dialect: const MongoDialect(),
        migrations: [_v1(), _v2()],
      );

      final result = await engine.migrate();

      expect(result.getApplied(), hasLength(2));
      expect(mongoClient.collections['jetleaf_schema_migrations'], hasLength(2));
    });
  });

  group('MigrationRunner (legacy API)', () {
    test('still applies and records migrations', () async {
      final client = FakeDatabaseClient();
      _HistoryBackend().install(client);

      final runner = DefaultMigrationRunner(client, const SqliteDialect());
      final result = await runner.migrate([_v1()]);

      expect(result.getApplied().map((version) => version.getValue()), ['1']);
    });

    test('skips applied migrations and rejects checksum drift', () async {
      final client = FakeDatabaseClient();
      _HistoryBackend().install(client);
      final runner = DefaultMigrationRunner(client, const SqliteDialect());

      await runner.migrate([_v1()]);
      final second = await runner.migrate([_v1()]);

      expect(second.getApplied(), isEmpty);
      expect(second.getSkipped().map((version) => version.getValue()), ['1']);

      final tampered = SqlMigration(
        MigrationVersion.parse('V1__create_users'),
        const ['SELECT 1'],
      );
      expect(
        () => runner.migrate([tampered]),
        throwsA(isA<MigrationException>().having((error) => error.message, 'message', contains('Checksum mismatch'))),
      );
    });

    test('rejects duplicates before touching the database', () async {
      final client = FakeDatabaseClient();
      _HistoryBackend().install(client);
      final runner = DefaultMigrationRunner(client, const SqliteDialect());

      expect(
        () => runner.migrate([_v1(), _v1()]),
        throwsA(isA<MigrationException>()),
      );
      expect(client.recorded, isEmpty);
    });

    test('rolls back a failing migration', () async {
      final client = FakeDatabaseClient();
      _HistoryBackend().install(client);
      client.when((sql, _) {
        if (sql.contains('BOOM')) throw StateError('syntax error');
        return null;
      });

      final runner = DefaultMigrationRunner(client, const SqliteDialect());
      await expectLater(
        () => runner.migrate([SqlMigration(MigrationVersion.parse('V1__boom'), const ['BOOM'])]),
        throwsA(isA<MigrationException>()),
      );

      expect(client.transactionRollbackCount, 1);
      expect(client.transactionCommitCount, 0);
    });

    test('records document history through the document client', () async {
      final client = FakeDatabaseClient();
      final runner = DefaultMigrationRunner(client, const MongoDialect());

      final result = await runner.migrate([_v1(), _v2()]);

      expect(result.getApplied(), hasLength(2));
      expect(client.collections['jetleaf_schema_migrations'], hasLength(2));
    });
  });

  group('MigrationAutoConfiguration', () {
    test('exposes overridable defaults', () {
      const configuration = MigrationAutoConfiguration();
      final properties = configuration.migrationProperties();

      expect(properties.enabled, isTrue);
      expect(properties.mode, MigrationMode.migrate);
      expect(configuration.migrationResolver(), isA<DefaultMigrationResolver>());
      expect(configuration.migrationChecksum(), isA<FnV1aMigrationChecksum>());
      expect(configuration.migrationResourceLoader(), isA<CompositeMigrationResourceLoader>());
      final loaders = (configuration.migrationResourceLoader() as CompositeMigrationResourceLoader).getLoaders();
      expect(loaders.whereType<FileSystemMigrationResourceLoader>(), hasLength(1));
      expect(loaders.whereType<AssetMigrationResourceLoader>(), hasLength(1));
      expect(configuration.schemaDiffer(), isA<DefaultSchemaDiffer>());
      expect(configuration.migrationScriptWriter(), isA<DefaultMigrationScriptWriter>());
      expect(configuration.migrationStrategy(), isA<DefaultMigrationStrategy>());
    });
  });

  group('Migration customization', () {
    test('configurers can replace engine collaborators', () {
      final customization = MigrationCustomization(
        historyRepository: SqlMigrationHistoryRepository(
          client: FakeDatabaseClient(),
          dialect: const SqliteDialect(),
        ),
        placeholders: const PlaceholderReplacer(),
      );

      _MarkerConfigurer().configure(MigrationProperties(), customization);

      expect(customization.resolver, isA<_MarkerResolver>());

      final engine = const DefaultMigrationEngineFactory().create(
        client: FakeDatabaseClient(),
        dialect: const SqliteDialect(),
        properties: MigrationProperties(),
        customization: customization,
      );
      expect(engine.getResolver(), isA<_MarkerResolver>());
    });
  });

  group('SqlInitRunner', () {
    test('executes schema and data scripts in order', () async {
      final directory = await Directory.systemTemp.createTemp('jetleaf_sql_init_');
      addTearDown(() => directory.delete(recursive: true));

      await File('${directory.path}/schema.sql').writeAsString('CREATE TABLE t (id INTEGER);');
      await File('${directory.path}/data.sql').writeAsString('INSERT INTO t VALUES (1);');

      final client = FakeDatabaseClient();
      final properties = SqlInitProperties()
        ..schemaLocations = ['${directory.path}/schema.sql']
        ..dataLocations = ['${directory.path}/data.sql']
        ..mode = SqlInitMode.always;

      await SqlInitRunner(
        client: client,
        dialect: const SqliteDialect(),
        loader: const FileSystemMigrationResourceLoader(),
        properties: properties,
      ).run();

      final statements = client.recorded.map((statement) => statement.sql).toList();
      expect(statements, containsAll(['CREATE TABLE t (id INTEGER)', 'INSERT INTO t VALUES (1)']));
      expect(statements.indexOf('CREATE TABLE t (id INTEGER)'), lessThan(statements.indexOf('INSERT INTO t VALUES (1)')));
    });

    test('never mode executes nothing', () async {
      final client = FakeDatabaseClient();
      final properties = SqlInitProperties()..mode = SqlInitMode.never;

      await SqlInitRunner(
        client: client,
        dialect: const SqliteDialect(),
        loader: const FileSystemMigrationResourceLoader(),
        properties: properties,
      ).run();

      expect(client.recorded, isEmpty);
    });
  });

  group('FileMigrationSource', () {
    test('discovers nested SQL files and splits them into statements', () async {
      final directory = await Directory.systemTemp.createTemp('jetleaf_migrations_');
      addTearDown(() => directory.delete(recursive: true));

      await Directory('${directory.path}/nested').create();
      await File('${directory.path}/V1__create.sql').writeAsString(
        'CREATE TABLE a (id INTEGER);\nCREATE INDEX i ON a (id);',
      );
      await File('${directory.path}/nested/V2__more.sql').writeAsString(
        'ALTER TABLE a ADD COLUMN name TEXT;',
      );
      await File('${directory.path}/R__seed.sql').writeAsString(
        "INSERT INTO a VALUES (1, 'x');",
      );

      final source = FileMigrationSource(
        locations: [directory.path],
        loader: const FileSystemMigrationResourceLoader(),
        namingStrategy: const DefaultMigrationNamingStrategy(),
      );

      final migrations = await source.resolve();
      expect(migrations, hasLength(3));

      final v1 = migrations.firstWhere((migration) => migration.getId() == '1') as SqlMigration;
      expect(v1.getStatements(), hasLength(2));

      final repeatable = migrations.firstWhere((migration) => migration.isRepeatable());
      expect(repeatable.getId(), 'seed');
    });
  });

  group('Migration resource loaders', () {
    test('asset loader accepts package paths, rejects absolute ones, and is read-only', () async {
      const loader = AssetMigrationResourceLoader();

      expect(loader.supports('resources/db/migration'), isTrue);
      expect(loader.supports('/tmp/migrations'), isFalse);

      await expectLater(
        loader.write('resources/db/migration', 'V1__x.sql', '--'),
        throwsA(isA<MigrationException>()),
      );
      await expectLater(
        loader.read('resources/db/migration', 'V1__missing.sql'),
        throwsA(isA<MigrationException>()),
      );
    });

    test('composite aggregates listings and falls through failed reads', () async {
      final empty = _RecordingLoader();
      final populated = _RecordingLoader()..files['db'] = {'V1__x.sql': 'CREATE TABLE x (id INTEGER);'};
      final composite = CompositeMigrationResourceLoader([empty, populated]);

      expect(await composite.list('db'), ['V1__x.sql']);
      expect(await composite.read('db', 'V1__x.sql'), contains('CREATE TABLE'));
    });
  });

  group('Migration generation', () {
    test('diffs entities against the stored snapshot, writes a script, and applies it', () async {
      final client = FakeDatabaseClient();
      _HistoryBackend().install(client);

      final loader = _RecordingLoader();
      final snapshots = InMemorySchemaSnapshotRepository();
      final registry = _FakeMetadataRegistry();

      registry.metadata = _userMetadata(withName: false);

      final generator = EntityMigrationGenerator(
        metadataRegistry: registry,
        snapshotRepository: snapshots,
        differ: const DefaultSchemaDiffer(),
        scriptWriter: const DefaultMigrationScriptWriter(),
        resourceLoader: loader,
        dialect: const SqliteDialect(),
        properties: MigrationProperties(),
      );

      final engine = _engine(
        client: client,
        migrations: const [],
        generator: generator,
        entityTypes: () => [Object],
      );

      final first = await engine.generate([Object]);
      expect(first.getApplied(), hasLength(1));
      expect(loader.files['db/migration'], isNotEmpty);
      expect(await snapshots.load(), isNotNull);

      registry.metadata = _userMetadata(withName: false);
      final second = await engine.generate([Object]);
      expect(second.getApplied(), isEmpty);
    });
  });
}

EntityMetadata<Object> _userMetadata({required bool withName}) => EntityMetadata<Object>(
      entityClass: Class<Object>(),
      entityType: Object,
      simpleName: 'GeneratedUser',
      tableName: 'gen_users',
      columns: [
        const ColumnMetadata(
          name: 'id',
          property: 'id',
          fieldType: int,
          nullable: false,
          isId: true,
        ),
        if (withName)
          const ColumnMetadata(name: 'name', property: 'name', fieldType: String),
      ],
      relationships: const [],
      indexes: const [],
      fields: const {},
    );

final class _FakeMetadataRegistry implements EntityMetadataRegistry {
  EntityMetadata<dynamic>? metadata;

  @override
  EntityMetadata<T> get<T>() => metadata! as EntityMetadata<T>;

  @override
  EntityMetadata<dynamic> getForType(Type entityType) => metadata!;

  @override
  bool contains(Type entityType) => metadata != null;

  @override
  NamingStrategy getNamingStrategy() => throw UnimplementedError();
}

final class _RecordingLoader implements MigrationResourceLoader {
  final Map<String, Map<String, String>> files = {};

  @override
  bool supports(String location) => true;

  @override
  Future<bool> exists(String location) async => true;

  @override
  Future<List<String>> list(String location) async =>
      (files[location] ?? const <String, String>{}).keys.toList();

  @override
  Future<String> read(String location, String name) async => files[location]![name]!;

  @override
  Future<List<int>> readBytes(String location, String name) async =>
      (await read(location, name)).codeUnits;

  @override
  Future<void> write(String location, String name, String content) async {
    files.putIfAbsent(location, () => {})[name] = content;
  }
}

final class _CountingOperationsFactory implements MigrationOperationsFactory {
  int created = 0;

  @override
  MigrationOperations create(DatabaseClient client, PlaceholderReplacer placeholders) {
    created++;
    return RecordingMigrationOperations();
  }
}

final class _MarkerResolver implements MigrationResolver {
  @override
  List<Migration> resolve(
    List<Migration> available, {
    required List<AppliedMigration> applied,
    required MigrationProperties properties,
  }) =>
      available;
}

final class _MarkerConfigurer implements MigrationConfigurer {
  @override
  int getOrder() => 0;

  @override
  void configure(MigrationProperties properties, MigrationCustomization customization) {
    customization.resolver = _MarkerResolver();
  }
}
