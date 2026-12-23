// test/query/sql_dml_hierarchy_test.dart
//
// Tests for the explicit-column DML entry points used to split a hierarchy
// write across tables. Metadata is hand-built, so no runtime registry is
// involved.

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/mysql.dart';
import 'package:jetleaf_data_sql/postgres.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import 'inheritance_metadata.dart';

final class _SimpleRow {}

/// Metadata for a flat table with an id, two scalar columns and a version.
EntityMetadata<_SimpleRow> simpleMetadata({String? schema}) => EntityMetadata<_SimpleRow>(
  entityClass: Class<_SimpleRow>(null, PackageNames.DATA),
  entityType: _SimpleRow,
  simpleName: 'SimpleRow',
  tableName: 'simple_rows',
  schema: schema,
  columns: const [
    ColumnMetadata(name: 'id', property: 'id', fieldType: int, isId: true),
    ColumnMetadata(name: 'name', property: 'name', fieldType: String),
    ColumnMetadata(name: 'age', property: 'age', fieldType: int),
    ColumnMetadata(name: 'version', property: 'version', fieldType: int, isVersion: true),
  ],
  relationships: const [],
  indexes: const [],
  fields: const {},
);

void main() {
  final metadata = simpleMetadata();
  final id = metadata.columnByProperty('id')!;
  final name = metadata.columnByProperty('name')!;
  final age = metadata.columnByProperty('age')!;
  final version = metadata.columnByProperty('version')!;

  const postgres = PostgreSqlDialect();
  const sqlite = SqliteDialect();
  const mysql = MySqlDialect();

  group('buildInsertQueryFor', () {
    test('renders exactly the supplied columns with numbered placeholders', () {
      final sql = postgres.buildInsertQueryFor(metadata, [id, name]);

      expect(
        sql,
        'INSERT INTO "simple_rows" ("id", "name") VALUES (\$1, \$2) RETURNING "id"',
      );
    });

    test('uses question marks on positional dialects', () {
      final sql = sqlite.buildInsertQueryFor(metadata, [name, age]);

      expect(sql, 'INSERT INTO "simple_rows" ("name", "age") VALUES (?, ?) RETURNING "id"');
    });

    test('omits RETURNING when the engine does not support it', () {
      final sql = mysql.buildInsertQueryFor(metadata, [id]);

      expect(sql, 'INSERT INTO `simple_rows` (`id`) VALUES (?)');
    });

    test('an empty subset renders DEFAULT VALUES', () {
      expect(
        postgres.buildInsertQueryFor(metadata, const []),
        'INSERT INTO "simple_rows" DEFAULT VALUES',
      );
    });

    test('a table override replaces the table and keeps the schema', () {
      final scoped = simpleMetadata(schema: 'app');
      final sql = postgres.buildInsertQueryFor(
        scoped,
        [id],
        tableOverride: 'joined_child',
      );

      expect(
        sql,
        'INSERT INTO "app"."joined_child" ("id") VALUES (\$1) RETURNING "id"',
      );
    });

    test('the legacy insert delegates with the metadata default columns', () {
      expect(
        postgres.buildInsertQuery(metadata),
        postgres.buildInsertQueryFor(metadata, metadata.getInsertColumns()),
      );
    });
  });

  group('buildUpdateQueryFor', () {
    test('numbers assignments before the where predicate', () {
      final sql = postgres.buildUpdateQueryFor(
        metadata,
        [name, age],
        whereColumns: [id, version],
      );

      expect(
        sql,
        'UPDATE "simple_rows" SET "name" = \$1, "age" = \$2 '
        'WHERE "id" = \$3 AND "version" = \$4',
      );
    });

    test('a table override targets another hierarchy table', () {
      final sql = sqlite.buildUpdateQueryFor(
        metadata,
        [name],
        whereColumns: [id],
        tableOverride: 'joined_root',
      );

      expect(sql, 'UPDATE "joined_root" SET "name" = ? WHERE "id" = ?');
    });

    test('rejects an empty assignment list', () {
      expect(
        () => postgres.buildUpdateQueryFor(metadata, const [], whereColumns: [id]),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('rejects an empty where list', () {
      expect(
        () => postgres.buildUpdateQueryFor(metadata, [name], whereColumns: const []),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('the legacy update delegates with id and version predicates', () {
      expect(
        postgres.buildUpdateQuery(metadata),
        postgres.buildUpdateQueryFor(
          metadata,
          metadata.getUpdateColumns(),
          whereColumns: [id, version],
        ),
      );
    });
  });

  group('buildDeleteQueryFor', () {
    test('renders the where predicate with its own numbering', () {
      final sql = postgres.buildDeleteQueryFor(metadata, whereColumns: [id, version]);

      expect(
        sql,
        'DELETE FROM "simple_rows" WHERE "id" = \$1 AND "version" = \$2',
      );
    });

    test('a table override targets another hierarchy table', () {
      final sql = mysql.buildDeleteQueryFor(
        metadata,
        whereColumns: [id],
        tableOverride: 'joined_leaf',
      );

      expect(sql, 'DELETE FROM `joined_leaf` WHERE `id` = ?');
    });

    test('rejects an empty where list', () {
      expect(
        () => postgres.buildDeleteQueryFor(metadata, whereColumns: const []),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('the legacy delete delegates with id and version predicates', () {
      expect(
        postgres.buildDeleteQuery(metadata),
        postgres.buildDeleteQueryFor(metadata, whereColumns: [id, version]),
      );
    });
  });

  group('joined hierarchy statements', () {
    final hierarchy = joinedHierarchy();
    final root = hierarchy[0];
    final card = hierarchy[1];
    final rootId = root.columnByProperty('id')!;
    final reference = root.columnByProperty('reference')!;
    final cardNumber = card.columnByProperty('cardNumber')!;
    final version = ColumnMetadata(
      name: 'version',
      property: 'version',
      fieldType: int,
      isVersion: true,
    );

    test('the root insert writes the root table', () {
      expect(
        postgres.buildInsertQueryFor(
          root,
          [rootId, reference],
          tableOverride: root.getTableName(),
        ),
        'INSERT INTO "payments" ("id", "payment_reference") VALUES (\$1, \$2) RETURNING "id"',
      );
    });

    test('the subclass insert writes its own table with the shared id', () {
      expect(
        postgres.buildInsertQueryFor(
          card,
          [cardNumber, rootId],
          tableOverride: card.getTableName(),
        ),
        'INSERT INTO "card_payments" ("card_number", "id") VALUES (\$1, \$2) RETURNING "id"',
      );
    });

    test('the subclass update omits the version predicate on a non-owner table', () {
      expect(
        sqlite.buildUpdateQueryFor(
          card,
          [cardNumber],
          whereColumns: [rootId],
          tableOverride: card.getTableName(),
        ),
        'UPDATE "card_payments" SET "card_number" = ? WHERE "id" = ?',
      );
    });

    test('the root update keeps the version predicate', () {
      expect(
        sqlite.buildUpdateQueryFor(
          root,
          [reference, version],
          whereColumns: [rootId, version],
          tableOverride: root.getTableName(),
        ),
        'UPDATE "payments" SET "payment_reference" = ?, "version" = ? '
        'WHERE "id" = ? AND "version" = ?',
      );
    });

    test('each table deletes by the shared id', () {
      expect(
        sqlite.buildDeleteQueryFor(
          card,
          whereColumns: [rootId],
          tableOverride: card.getTableName(),
        ),
        'DELETE FROM "card_payments" WHERE "id" = ?',
      );
      expect(
        sqlite.buildDeleteQueryFor(
          root,
          whereColumns: [rootId, version],
          tableOverride: root.getTableName(),
        ),
        'DELETE FROM "payments" WHERE "id" = ? AND "version" = ?',
      );
    });
  });
}
