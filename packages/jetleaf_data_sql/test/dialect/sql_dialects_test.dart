// test/dialect/sql_dialects_test.dart
//
// Focused smoke tests for the SQL dialects copied into jetleaf_data_sql. The
// metadata is hand-built (see ../query/manual_metadata.dart), so nothing here
// depends on the runtime AOT registry.

import 'package:jetleaf_data/mapping.dart' show EntityIndex;
import 'package:jetleaf_data/query.dart';
import 'package:jetleaf_data_sql/mysql.dart';
import 'package:jetleaf_data_sql/postgres.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../query/manual_metadata.dart';

void main() {
  final metadata = manualUserMetadata();

  group('PostgreSQL', () {
    const dialect = PostgreSqlDialect();

    test('quotes identifiers with double quotes and numbers placeholders', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: metadata,
          predicate: PartCriterion(
            Part(property: 'email', operator_: PartOperator.equals),
          ),
          values: ['ada@example.com'],
        ),
      );

      expect(rendered.getSql(), contains('"email" = \$1'));
      expect(rendered.getParameters(), ['ada@example.com']);
    });

    test('renders CREATE TABLE with a primary key', () {
      final sql = dialect.buildCreateTableQuery(metadata);
      expect(sql, startsWith('CREATE TABLE IF NOT EXISTS "manual_users" ('));
      expect(sql, contains('PRIMARY KEY ("id")'));
      expect(sql, contains('"email" TEXT'));
    });

    test('renders INSERT/UPDATE/DELETE', () {
      expect(
        dialect.buildInsertQuery(metadata),
        contains('INSERT INTO "manual_users"'),
      );
      expect(
        dialect.buildUpdateQuery(metadata),
        contains('UPDATE "manual_users" SET'),
      );
      expect(
        dialect.buildDeleteQuery(metadata),
        contains('DELETE FROM "manual_users"'),
      );
    });

    test('renders CREATE INDEX and DROP TABLE', () {
      final index = dialect.buildCreateIndexQuery(
        metadata,
        const EntityIndex(name: 'idx_users_email', columnList: 'email'),
      );
      expect(index, contains('CREATE INDEX'));
      expect(index, contains('"idx_users_email"'));
      expect(
        dialect.buildDropTableQuery(metadata),
        'DROP TABLE IF EXISTS "manual_users"',
      );
    });
  });

  group('MySQL', () {
    const dialect = MySqlDialect();

    test('quotes identifiers with backticks and uses question marks', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: metadata,
          predicate: PartCriterion(
            Part(property: 'email', operator_: PartOperator.equals),
          ),
          values: ['ada@example.com'],
        ),
      );

      expect(rendered.getSql(), contains('`email` = ?'));
      expect(rendered.getParameters(), ['ada@example.com']);
    });

    test('renders CREATE TABLE with a primary key', () {
      final sql = dialect.buildCreateTableQuery(metadata);
      expect(sql, startsWith('CREATE TABLE IF NOT EXISTS `manual_users` ('));
      expect(sql, contains('PRIMARY KEY (`id`)'));
    });

    test('renders INSERT/UPDATE/DELETE and DROP TABLE', () {
      expect(
        dialect.buildInsertQuery(metadata),
        contains('INSERT INTO `manual_users`'),
      );
      expect(
        dialect.buildUpdateQuery(metadata),
        contains('UPDATE `manual_users` SET'),
      );
      expect(
        dialect.buildDeleteQuery(metadata),
        contains('DELETE FROM `manual_users`'),
      );
      expect(
        dialect.buildDropTableQuery(metadata),
        'DROP TABLE IF EXISTS `manual_users`',
      );
    });
  });

  group('SQLite', () {
    const dialect = SqliteDialect();

    test('quotes identifiers with double quotes and uses question marks', () {
      final rendered = dialect.renderQuery(
        QueryCriteria.select(
          metadata: metadata,
          predicate: PartCriterion(
            Part(property: 'email', operator_: PartOperator.equals),
          ),
          values: ['ada@example.com'],
        ),
      );

      expect(rendered.getSql(), contains('"email" = ?'));
      expect(rendered.getParameters(), ['ada@example.com']);
    });

    test('renders CREATE TABLE and DROP TABLE', () {
      final sql = dialect.buildCreateTableQuery(metadata);
      expect(sql, startsWith('CREATE TABLE IF NOT EXISTS "manual_users" ('));
      expect(
        dialect.buildDropTableQuery(metadata),
        'DROP TABLE IF EXISTS "manual_users"',
      );
    });

    test('renders INSERT/UPDATE/DELETE', () {
      expect(
        dialect.buildInsertQuery(metadata),
        contains('INSERT INTO "manual_users"'),
      );
      expect(
        dialect.buildUpdateQuery(metadata),
        contains('UPDATE "manual_users" SET'),
      );
      expect(
        dialect.buildDeleteQuery(metadata),
        contains('DELETE FROM "manual_users"'),
      );
    });
  });

  group('type mappers', () {
    test('map common Dart types to engine column types', () {
      final email = metadata.columnByProperty('email')!;
      final age = metadata.columnByProperty('age')!;
      final active = metadata.columnByProperty('active')!;

      expect(PostgresTypeMapper().getColumnType(email), contains('TEXT'));
      expect(PostgresTypeMapper().getColumnType(age), 'BIGINT');
      expect(PostgresTypeMapper().getColumnType(active), 'BOOLEAN');

      expect(MySqlTypeMapper().getColumnType(email), 'TEXT');
      expect(MySqlTypeMapper().getColumnType(active), 'TINYINT(1)');

      expect(SqliteTypeMapper().getColumnType(email), 'TEXT');
      expect(SqliteTypeMapper().getColumnType(age), 'INTEGER');
      expect(SqliteTypeMapper().getColumnType(active), 'INTEGER');
    });
  });
}
