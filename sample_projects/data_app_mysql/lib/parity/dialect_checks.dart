// sample_projects/data_app_mysql/lib/parity/dialect_checks.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/mysql.dart';

import '../domain/entities.dart';
import '../support/parity.dart';

/// Checks that exercise [MySqlDialect] and [MySqlTypeMapper] directly.
Future<void> runDialectChecks(
  Parity parity,
  MySqlDialect dialect,
  EntityMetadataRegistry metadataRegistry,
) async {
  parity.group('MySQL dialect');

  await parity.check('identity, placeholders and capability switches', () {
    parity.equal(dialect.getName(), 'mysql', 'dialect name');
    parity.equal(dialect.getParameterStyle(), SqlParameterStyle.questionMark);
    parity.isFalse(dialect.supportsReturning(), 'MySQL has no INSERT ... RETURNING');
    parity.isFalse(dialect.supportsCreateIndexIfNotExists());
    parity.isTrue(dialect.isRelational());
    parity.equal(dialect.getUnboundedLimitLiteral(), '18446744073709551615');
    parity.isFalse(dialect.hasInlineAutoIncrementPrimaryKey());
    parity.equal(
      dialect.placeholderAt(7),
      '?',
      'question-mark dialects ignore the index',
    );
  }, covers: ['MySqlDialect', 'SqlDialect', 'SqlParameterStyle']);

  await parity.check('identifier escaping uses backticks and doubles them', () {
    final users = metadataRegistry.get<AppUser>();
    parity.equal(users.getTableName(), 'app_users');
    parity.equal(dialect.escapeIdentifier('users'), '`users`');
    parity.equal(dialect.escapeIdentifier('a`b'), '`a``b`');
    parity.equal(dialect.escapeStringLiteral("O'Hara"), "O''Hara");
  }, covers: ['MySqlDialect.escapeIdentifier', 'escapeStringLiteral']);

  await parity.check('upsert suffix renders ON DUPLICATE KEY UPDATE', () {
    parity.equal(
      dialect.upsertSuffix(['name', 'age']),
      ' ON DUPLICATE KEY UPDATE `name` = VALUES(`name`), `age` = VALUES(`age`)',
    );
    parity.equal(
      dialect.buildUpsertSuffix([]),
      ' ON DUPLICATE KEY UPDATE ',
      'empty column list still renders the clause head',
    );
  }, covers: ['MySqlDialect.buildUpsertSuffix', 'MySqlDialect.upsertSuffix']);

  await parity.check('type mapper maps Dart types to MySQL column types', () {
    final mapper = dialect.getTypeMapper();
    parity.equal(
      mapper.getColumnType(ColumnMetadata(name: 's', property: 's', fieldType: String, length: 120)),
      'VARCHAR(120)',
    );
    parity.equal(mapper.getColumnType(ColumnMetadata(name: 's', property: 's', fieldType: String)), 'TEXT');
    parity.equal(mapper.getColumnType(ColumnMetadata(name: 'i', property: 'i', fieldType: int)), 'BIGINT');
    parity.equal(mapper.getColumnType(ColumnMetadata(name: 'b', property: 'b', fieldType: bool)), 'TINYINT(1)');
    parity.equal(mapper.getColumnType(ColumnMetadata(name: 'd', property: 'd', fieldType: DateTime)), 'DATETIME(6)');
    parity.equal(mapper.getColumnType(ColumnMetadata(name: 'f', property: 'f', fieldType: double)), 'DOUBLE');
    parity.equal(mapper.getColumnType(ColumnMetadata(name: 'j', property: 'j', fieldType: Map)), 'JSON');
    parity.equal(
      dialect.buildColumnType(
        metadataRegistry.get<AppUser>(),
        ColumnMetadata(
          name: 'id',
          property: 'id',
          fieldType: int,
          isId: true,
          isGenerated: true,
          generationStrategy: GenerationStrategy.autoIncrement,
        ),
      ),
      'BIGINT AUTO_INCREMENT',
    );
    parity.equal(
      mapper.getColumnType(ColumnMetadata(name: 'v', property: 'v', fieldType: int, isVersion: true)),
      'BIGINT',
    );
    parity.equal(
      mapper.getColumnType(ColumnMetadata(name: 'n', property: 'n', fieldType: double, precision: 10, scale: 2)),
      'NUMERIC(10, 2)',
    );
    parity.equal(
      mapper.getColumnType(ColumnMetadata(name: 'l', property: 'l', fieldType: String, isLob: true)),
      'TEXT',
    );
  }, covers: ['MySqlTypeMapper', 'SqlTypeMapper']);

  await parity.check('introspection SQL targets information_schema + DATABASE()', () {
    final users = metadataRegistry.get<AppUser>();
    final columns = dialect.buildInspectColumnsQuery(users);
    parity.contains(columns, 'information_schema.columns');
    parity.contains(columns, "table_name = 'app_users'");
    parity.contains(columns, 'table_schema = DATABASE()');

    final indexes = dialect.buildInspectIndexesQuery(users);
    parity.contains(indexes, 'information_schema.statistics');
    parity.contains(indexes, 'SELECT DISTINCT index_name');
  }, covers: ['MySqlDialect.buildInspectColumnsQuery', 'buildInspectIndexesQuery']);

  await parity.check('ALTER column uses MySQL MODIFY COLUMN syntax', () {
    final users = metadataRegistry.get<AppUser>();
    final email = users.getColumnByProperty('email')!;

    final retype = dialect.buildAlterColumnTypeQuery(users, email, 'VARCHAR(255)');
    parity.equal(
      retype,
      'ALTER TABLE `app_users` MODIFY COLUMN `email_address` VARCHAR(255)',
    );

    final notNull = dialect.buildAlterColumnNullabilityQuery(users, email, false);
    parity.contains(notNull, 'MODIFY COLUMN `email_address`');
    parity.contains(notNull, 'NOT NULL');

    final nullable = dialect.buildAlterColumnNullabilityQuery(users, email, true);
    parity.contains(nullable, 'NULL');
    parity.notContains(nullable, 'NOT NULL');
  }, covers: ['MySqlDialect.buildAlterColumnTypeQuery', 'buildAlterColumnNullabilityQuery']);

  await parity.check('CREATE TABLE renders MySQL types for a uuid entity', () {
    final users = metadataRegistry.get<AppUser>();
    final ddl = dialect.buildCreateTableQuery(users);
    parity.contains(ddl, 'CREATE TABLE IF NOT EXISTS `app_users`');
    parity.contains(ddl, '`id`');
    parity.contains(ddl, 'PRIMARY KEY (`id`)');
    parity.contains(ddl, '`email_address` VARCHAR(320) NOT NULL UNIQUE');
    parity.contains(ddl, '`created_at` DATETIME(6)');
    parity.contains(ddl, '`version` BIGINT');
    parity.contains(ddl, '`city`');
    parity.notContains(ddl, '"app_users"', 'MySQL must never use double quotes');
  }, covers: ['SqlDdlSupport.buildCreateTableQuery', 'buildColumnDefinition']);

  await parity.check('CREATE TABLE renders BIGINT AUTO_INCREMENT for ids', () {
    final records = metadataRegistry.get<SequenceRecord>();
    final ddl = dialect.buildCreateTableQuery(records);
    parity.contains(ddl, '`id` BIGINT AUTO_INCREMENT');
    parity.contains(ddl, 'PRIMARY KEY (`id`)');
  }, covers: ['MySqlTypeMapper.getAutoIncrementColumnType', 'GeneratedValue.autoIncrement']);

  await parity.check('CREATE TABLE renders boolean and json columns', () {
    final soft = metadataRegistry.get<SoftRecord>();
    final softDdl = dialect.buildCreateTableQuery(soft);
    parity.contains(softDdl, '`deleted` TINYINT(1)');

    final tagged = metadataRegistry.get<TaggedRecord>();
    final taggedDdl = dialect.buildCreateTableQuery(tagged);
    parity.contains(taggedDdl, '`labels` JSON');
  }, covers: ['MySqlTypeMapper.getBooleanType', 'getJsonType']);

  await parity.check('column DDL helpers add/drop/rename with backticks', () {
    final users = metadataRegistry.get<AppUser>();
    final email = users.getColumnByProperty('email')!;

    parity.contains(
      dialect.buildAddColumnQuery(users, email),
      'ALTER TABLE `app_users` ADD COLUMN `email_address`',
    );
    parity.equal(
      dialect.buildDropColumnQuery(users, email),
      'ALTER TABLE `app_users` DROP COLUMN `email_address`',
    );
    parity.equal(
      dialect.buildRenameColumnQuery(users, 'email_address', 'mail'),
      'ALTER TABLE `app_users` RENAME COLUMN `email_address` TO `mail`',
    );
    parity.equal(
      dialect.buildDropTableQuery(users),
      'DROP TABLE IF EXISTS `app_users`',
    );
  }, covers: ['SqlDdlSupport.buildAddColumnQuery', 'buildDropColumnQuery', 'buildRenameColumnQuery', 'buildDropTableQuery']);

  await parity.check('CREATE INDEX omits IF NOT EXISTS on MySQL', () {
    final users = metadataRegistry.get<AppUser>();
    final index = users.getIndexes().firstWhere((i) => i.getName() == 'idx_user_age');
    final ddl = dialect.buildCreateIndexQuery(users, index);
    parity.contains(ddl, 'CREATE INDEX `idx_user_age`');
    parity.contains(ddl, 'ON `app_users`');
    parity.notContains(ddl, 'IF NOT EXISTS');
  }, covers: ['SqlDdlSupport.buildCreateIndexQuery', 'EntityIndex']);
}