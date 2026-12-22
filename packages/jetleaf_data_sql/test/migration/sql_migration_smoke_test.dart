// test/migration/sql_migration_smoke_test.dart
//
// Smoke tests for the SQL migration machinery copied into jetleaf_data_sql:
// snapshot construction/JSON round-trip, schema diffing and DDL script
// generation. The metadata is hand-built, so no AOT registry is needed.

import 'package:jetleaf_data/mapping.dart';
import 'package:jetleaf_data_sql/migration.dart';
import 'package:jetleaf_data_sql/postgres.dart';
import 'package:test/test.dart';

import '../query/manual_metadata.dart';

void main() {
  final metadata = manualUserMetadata();
  final mapper = PostgresTypeMapper();

  SchemaSnapshot snapshotOf(EntityMetadata<dynamic> entity) =>
      SchemaSnapshot.fromEntities([
        entity,
      ], columnType: (entity, column) => mapper.getColumnType(column));

  group('SchemaSnapshot', () {
    test('captures tables, columns and indexes from entity metadata', () {
      final snapshot = snapshotOf(metadata);
      final table = snapshot.getTable('manual_users');

      expect(table, isNotNull);
      expect(table!.getColumns().keys, containsAll(['id', 'email', 'age']));
    });

    test('round-trips through JSON', () {
      final snapshot = snapshotOf(metadata);
      final restored = SchemaSnapshot.fromJson(snapshot.toJson());

      expect(restored, snapshot);
    });
  });

  group('SchemaDiff', () {
    test('an empty baseline produces create-table changes', () {
      final diff = const DefaultSchemaDiffer().diff(
        SchemaSnapshot(tables: const {}),
        snapshotOf(metadata),
      );

      expect(diff.getChanges(), isNotEmpty);
      expect(
        diff.getChanges().any(
          (change) => change.getKind() == SchemaChangeKind.createTable,
        ),
        isTrue,
      );
    });

    test('an identical snapshot produces no changes', () {
      final snapshot = snapshotOf(metadata);
      final diff = const DefaultSchemaDiffer().diff(snapshot, snapshot);

      expect(diff.getChanges(), isEmpty);
    });
  });

  group('MigrationScriptWriter', () {
    test('renders DDL for a create-table diff', () {
      final snapshot = snapshotOf(metadata);
      final diff = const DefaultSchemaDiffer().diff(
        SchemaSnapshot(tables: const {}),
        snapshot,
      );

      final statements = const DefaultMigrationScriptWriter().write(
        diff,
        entities: {metadata.getTableName().toLowerCase(): metadata},
        dialect: const PostgreSqlDialect(),
      );

      expect(statements.join('\n'), contains('CREATE TABLE'));
      expect(statements.join('\n'), contains('"manual_users"'));
    });
  });
}
