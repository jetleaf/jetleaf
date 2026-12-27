// sample_projects/data_app_mysql/lib/parity/migration_checks.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/migration.dart';

import '../domain/entities.dart';
import '../support/parity.dart';
import '../support/parity_env.dart';

Future<void> runMigrationChecks(Parity parity, ParityEnv env) async {
  parity.group('Schema sync & migration');

  SchemaSynchronizer synchronizer(DdlAutoMode mode) =>
      const DefaultSchemaSynchronizerFactory().create(
        client: env.client,
        dialect: env.dialect,
        metadataRegistry: env.metadata,
        mode: mode,
      );

  void declareCompleteAppUser() {
    final users = env.metadata.get<AppUser>();
    // The synchronizer compares the physical table (including relationship
    // join columns) with the entity; derive the expected columns from the DDL
    // the dialect itself generates.
    final ddl = env.dialect.buildCreateTableQuery(users);
    final columns = <String>[
      for (final line in ddl.split('\n'))
        if (RegExp(r'^\s+`([^`]+)`').firstMatch(line) case final match?) match.group(1)!,
    ];
    env.client.declareColumns('app_users', columns);
    env.client.declareIndexes('app_users', [for (final index in users.getIndexes()) index.getName()]);
  }

  await parity.check('create mode emits MySQL CREATE TABLE DDL', () async {
    env.client.reset();
    final result = await synchronizer(DdlAutoMode.create).synchronize([AppUser]);

    parity.that(result.getTablesCreated().contains('app_users'), 'table created: ${result.getTablesCreated()}');
    parity.that(result.getStatementsExecuted().isNotEmpty, 'statements were executed');
    final ddl = env.client.allMatching('CREATE TABLE');
    parity.that(ddl.isNotEmpty, 'CREATE TABLE recorded:\n${env.client.recorded}');
    parity.contains(ddl.first.sql, '`app_users`');
  }, covers: ['SchemaSynchronizer', 'DefaultSchemaSynchronizerFactory', 'DdlAutoMode.create']);

  await parity.check('schema inspection uses the MySQL information_schema SQL', () async {
    env.client.reset();
    await synchronizer(DdlAutoMode.update).synchronize([AppUser]);
    parity.that(
      env.client.recorded.any((s) => s.sql.contains('information_schema.columns')),
      'columns introspected',
    );
    parity.that(
      env.client.recorded.any((s) => s.sql.contains('DATABASE()')),
      'DATABASE() used for the schema name',
    );
  }, covers: ['MySqlDialect.buildInspectColumnsQuery', 'buildInspectIndexesQuery']);

  await parity.check('validate mode passes when every column exists', () async {
    env.client.reset();
    declareCompleteAppUser();
    final result = await synchronizer(DdlAutoMode.validate).synchronize([AppUser]);
    parity.equal(result.getTablesCreated().length, 0);
    parity.equal(result.getColumnsAdded().length, 0);
  }, covers: ['DdlAutoMode.validate']);

  await parity.check('validate mode throws when a column is missing', () async {
    env.client.reset();
    env.client.declareColumns('app_users', ['id']);
    await parity.throwsA<MigrationException>(
      () => synchronizer(DdlAutoMode.validate).synchronize([AppUser]),
    );
  }, covers: ['DdlAutoMode.validate (failure)', 'MigrationException']);

  await parity.check('update mode emits ALTER TABLE ... ADD COLUMN', () async {
    env.client.reset();
    env.client.declareColumns('app_users', ['id']);
    final result = await synchronizer(DdlAutoMode.update).synchronize([AppUser]);

    parity.that(result.getColumnsAdded().isNotEmpty, 'columns added: ${result.getColumnsAdded()}');
    final alter = env.client.allMatching('ALTER TABLE `app_users` ADD COLUMN');
    parity.that(alter.isNotEmpty, 'ALTER TABLE recorded:\n${env.client.recorded}');
  }, covers: ['DdlAutoMode.update', 'SqlDdlSupport.buildAddColumnQuery']);

  await parity.check('@SchemaMigration is discoverable through reflection', () {
    final migrationClass = Class<MysqlParityMigration>();
    final annotation = migrationClass.getAnnotation<SchemaMigration>();
    parity.isNotNull(annotation, '@SchemaMigration is present on MysqlParityMigration');
    parity.equal(annotation!.name, 'V1__mysql_parity');
  }, covers: ['SchemaMigration']);

  await parity.check('schema snapshot & differ report MySQL column types', () {
    final users = env.metadata.get<AppUser>();
    final columns = {
      for (final column in users.getColumns())
        column.getName(): SchemaColumn.fromMetadata(column, env.dialect.buildColumnType(users, column)),
    };
    final withoutEmail = Map<String, SchemaColumn>.from(columns)..remove('email_address');

    final previous = SchemaSnapshot(tables: {
      'app_users': SchemaTable(name: 'app_users', columns: withoutEmail),
    });
    final current = SchemaSnapshot(tables: {
      'app_users': SchemaTable(name: 'app_users', columns: columns),
    });

    final diff = const DefaultSchemaDiffer().diff(previous, current);
    parity.that(!diff.isEmpty(), 'the differ reports the added column');
    parity.that(
      diff.getChanges().any((change) => change.getKind() == SchemaChangeKind.addColumn),
      'changes: ${diff.getChanges()}',
    );
  }, covers: ['SchemaSnapshot', 'SchemaTable', 'SchemaColumn', 'DefaultSchemaDiffer', 'SchemaDiff', 'SchemaChangeKind']);
}