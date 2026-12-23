// test/repository/inheritance_write_test.dart
//
// Repository routing for inheritance writes: joined hierarchies split one
// entity across tables, table-per-class writes one complete table, and deletes
// walk the tables in the opposite order.

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';
import '../support/fake_database_client.dart';
import '../support/test_entities.dart';

void main() {
  setUpAll(ensureAotRegistered);

  late EntityMetadata<TestJoinedDog> dogs;
  late EntityMetadata<TestJoinedPet> pets;
  late EntityMetadata<TestTpcCar> cars;
  late EntityMetadata<TestTpcVehicle> vehicles;

  setUpAll(() {
    dogs = EntityMetadataRegistry.instance.get<TestJoinedDog>();
    pets = EntityMetadataRegistry.instance.get<TestJoinedPet>();
    cars = EntityMetadataRegistry.instance.get<TestTpcCar>();
    vehicles = EntityMetadataRegistry.instance.get<TestTpcVehicle>();
  });

  SimpleJetleafRepository<TestJoinedDog, String> dogRepo(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestJoinedDog, String>(dogs, client, const SqliteDialect());

  SimpleJetleafRepository<TestTpcCar, String> carRepo(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestTpcCar, String>(cars, client, const SqliteDialect());

  SimpleJetleafRepository<TestTpcVehicle, String> vehicleRepo(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestTpcVehicle, String>(vehicles, client, const SqliteDialect());

  TestJoinedDog dog() => TestJoinedDog()
    ..name = 'Rex'
    ..breed = 'collie';

  group('joined hierarchy', () {
    test('insert writes root then leaf, reusing one generated id', () async {
      final client = FakeDatabaseClient();
      final repo = dogRepo(client);

      final saved = await repo.save(dog());

      final inserts = client.recorded.where((s) => s.sql.startsWith('INSERT')).toList();
      expect(inserts, hasLength(2));
      expect(inserts[0].sql, contains('INTO "joined_pets"'));
      expect(inserts[1].sql, contains('INTO "joined_dogs"'));
      expect(inserts[0].sql, isNot(contains('dtype')));
      expect(inserts[1].sql, isNot(contains('dtype')));

      expect(saved.id, isNotNull);
      expect(inserts[0].parameters, contains(saved.id));
      expect(inserts[1].parameters, contains(saved.id));

      expect(client.transactionBeginCount, 1);
      expect(client.transactionCommitCount, 1);
      expect(client.transactionRollbackCount, 0);
    });

    test('update groups columns by owning table and predicates version once', () async {
      final client = FakeDatabaseClient();
      final repo = dogRepo(client);
      final saved = await repo.save(dog());
      client.recorded.clear();

      saved
        ..name = 'Rex II'
        ..breed = 'lab';
      await repo.save(saved);

      final updates = client.recorded.where((s) => s.sql.startsWith('UPDATE')).toList();
      expect(updates, hasLength(2));

      final root = updates.firstWhere((s) => s.sql.contains('"joined_pets"'));
      final leaf = updates.firstWhere((s) => s.sql.contains('"joined_dogs"'));

      expect(root.sql, contains('"version" = ?'));
      expect(root.sql, contains('"version" = ? WHERE'));
      expect(leaf.sql, isNot(contains('"version"')));
      expect(root.parameters, contains(1));
      expect(root.parameters, contains(0));

      expect(saved.version, 1);
    });

    test('delete removes the leaf table before the root', () async {
      final client = FakeDatabaseClient();
      final repo = dogRepo(client);
      final saved = await repo.save(dog());
      client.recorded.clear();

      await repo.delete(saved);

      final deletes = client.recorded.where((s) => s.sql.startsWith('DELETE')).toList();
      expect(deletes, hasLength(2));
      expect(deletes[0].sql, contains('"joined_dogs"'));
      expect(deletes[1].sql, contains('"joined_pets"'));
      expect(deletes[1].sql, contains('"version" = ?'));
      expect(deletes[0].sql, isNot(contains('"version"')));
    });

    test('a derived delete selects owners and fans out across the hierarchy', () async {
      final client = FakeDatabaseClient(defaultRows: [
        {'id': 'pet-1'},
      ]);
      final repo = dogRepo(client);

      final deleted = await repo.executeQueryDelete(
        PartTree.parse('deleteByName', metadata: dogs),
        ['Rex'],
      );

      expect(deleted, 1);
      final deletes = client.recorded.where((s) => s.sql.startsWith('DELETE')).toList();
      expect(deletes, hasLength(2));
      expect(deletes[0].sql, contains('"joined_dogs"'));
      expect(deletes[1].sql, contains('"joined_pets"'));
    });

    test('root deleteAllRecords empties every hierarchy table', () async {
      final client = FakeDatabaseClient();
      final repo = SimpleJetleafRepository<TestJoinedPet, String>(
        pets,
        client,
        const SqliteDialect(),
      );

      await repo.deleteAllRecords();

      final deletes = client.recorded.where((s) => s.sql.startsWith('DELETE')).toList();
      expect(deletes, hasLength(2));
      expect(deletes[0].sql, contains('"joined_dogs"'));
      expect(deletes[1].sql, contains('"joined_pets"'));
    });
  });

  group('table-per-class hierarchy', () {
    test('insert writes only the concrete table', () async {
      final client = FakeDatabaseClient();
      final repo = carRepo(client);

      final saved = await repo.save(TestTpcCar()
        ..label = 'sedan'
        ..model = 'model-s');

      final inserts = client.recorded.where((s) => s.sql.startsWith('INSERT')).toList();
      expect(inserts, hasLength(1));
      expect(inserts.single.sql, contains('INTO "tpc_cars"'));
      expect(inserts.single.sql, contains('"vehicle_label"'));
      expect(inserts.single.sql, contains('"car_model"'));
      expect(inserts.single.sql, isNot(contains('dtype')));
      expect(saved.id, isNotNull);
    });

    test('update writes only the concrete table', () async {
      final client = FakeDatabaseClient();
      final repo = carRepo(client);
      final saved = await repo.save(TestTpcCar()..model = 'model-s');
      client.recorded.clear();

      saved.model = 'model-3';
      await repo.save(saved);

      final updates = client.recorded.where((s) => s.sql.startsWith('UPDATE')).toList();
      expect(updates, hasLength(1));
      expect(updates.single.sql, contains('"tpc_cars"'));
    });

    test('concrete delete writes only its own table', () async {
      final client = FakeDatabaseClient();
      final repo = carRepo(client);
      final saved = await repo.save(TestTpcCar()..model = 'model-s');
      client.recorded.clear();

      await repo.delete(saved);

      final deletes = client.recorded.where((s) => s.sql.startsWith('DELETE')).toList();
      expect(deletes, hasLength(1));
      expect(deletes.single.sql, contains('"tpc_cars"'));
    });

    test('root deleteAllById fans out to every member table', () async {
      final client = FakeDatabaseClient();
      final repo = vehicleRepo(client);

      await repo.deleteAllById(['car-1']);

      final deletes = client.recorded.where((s) => s.sql.startsWith('DELETE')).toList();
      expect(deletes, hasLength(2));
      expect(deletes[0].sql, contains('"tpc_cars"'));
      expect(deletes[1].sql, contains('"tpc_vehicles"'));
      expect(deletes.every((s) => s.sql.contains('IN (?)')), isTrue);
    });
  });
}
