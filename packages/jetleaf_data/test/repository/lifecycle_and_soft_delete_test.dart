// test/repository/lifecycle_and_soft_delete_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';
import '../support/fake_database_client.dart';

class TestLifecycleListener {
  static int prePersist = 0;
  static int preUpdate = 0;
  static int preRemove = 0;
  static int postLoad = 0;

  static void reset() {
    prePersist = 0;
    preUpdate = 0;
    preRemove = 0;
    postLoad = 0;
  }

  @PrePersist()
  void beforePersist(Object entity) => prePersist++;

  @PreUpdate()
  void beforeUpdate(Object entity) => preUpdate++;

  @PreRemove()
  void beforeRemove(Object entity) => preRemove++;

  @PostLoad()
  void afterLoad(Object entity) => postLoad++;
}

@Entity()
@Table(name: 'lifecycle_records')
@EntityListeners([ClassType<TestLifecycleListener>()])
class TestLifecycleRecord {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String? name;

  @Transient()
  int prePersistCount = 0;

  @Transient()
  int postPersistCount = 0;

  @Transient()
  int preUpdateCount = 0;

  @Transient()
  int postUpdateCount = 0;

  @Transient()
  int preRemoveCount = 0;

  @Transient()
  int postRemoveCount = 0;

  @Transient()
  int postLoadCount = 0;

  @PrePersist()
  void onPrePersist() => prePersistCount++;

  @PostPersist()
  void onPostPersist() => postPersistCount++;

  @PreUpdate()
  void onPreUpdate() => preUpdateCount++;

  @PostUpdate()
  void onPostUpdate() => postUpdateCount++;

  @PreRemove()
  void onPreRemove() => preRemoveCount++;

  @PostRemove()
  void onPostRemove() => postRemoveCount++;

  @PostLoad()
  void onPostLoad() => postLoadCount++;

  TestLifecycleRecord();
}

@Entity()
@Table(name: 'soft_records')
@SoftDelete(column: 'deleted')
class TestSoftRecord {
  @Id()
  String? id;

  String? name;

  bool deleted = false;

  TestSoftRecord();
}

@Embeddable()
class TestCompositeKey {
  String? tenant;
  int? number;

  TestCompositeKey();

  TestCompositeKey.withValues({this.tenant, this.number});
}

@Entity()
@Table(name: 'composite_records')
class TestCompositeRecord {
  @EmbeddedId()
  TestCompositeKey? id;

  String? label;

  TestCompositeRecord();
}

void main() {
  setUpAll(ensureAotRegistered);

  late EntityMetadataRegistry registry;

  setUp(() {
    registry = EntityMetadataRegistry.instance;
    TestLifecycleListener.reset();
  });

  SimpleJetleafRepository<TestLifecycleRecord, String> lifecycleRepo(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestLifecycleRecord, String>(
        registry.get<TestLifecycleRecord>(),
        client,
        const SqliteDialect(),
      );

  SimpleJetleafRepository<TestSoftRecord, String> softRepo(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestSoftRecord, String>(
        registry.get<TestSoftRecord>(),
        client,
        const SqliteDialect(),
      );

  SimpleJetleafRepository<TestCompositeRecord, TestCompositeKey> compositeRepo(FakeDatabaseClient client) =>
      SimpleJetleafRepository<TestCompositeRecord, TestCompositeKey>(
        registry.get<TestCompositeRecord>(),
        client,
        const SqliteDialect(),
      );

  group('lifecycle callbacks', () {
    test('insert fires pre/post persist on the entity and its listener', () async {
      final repo = lifecycleRepo(FakeDatabaseClient());
      final record = TestLifecycleRecord()..name = 'created';

      await repo.save(record);

      expect(record.prePersistCount, 1);
      expect(record.postPersistCount, 1);
      expect(TestLifecycleListener.prePersist, greaterThanOrEqualTo(1));
    });

    test('update fires pre/post update', () async {
      final repo = lifecycleRepo(FakeDatabaseClient());
      final record = TestLifecycleRecord()
        ..id = 'record-1'
        ..name = 'updated';

      await repo.save(record);

      expect(record.preUpdateCount, 1);
      expect(record.postUpdateCount, 1);
      expect(TestLifecycleListener.preUpdate, greaterThanOrEqualTo(1));
    });

    test('delete fires pre/post remove', () async {
      final repo = lifecycleRepo(FakeDatabaseClient());
      final record = TestLifecycleRecord()..id = 'record-1';

      await repo.delete(record);

      expect(record.preRemoveCount, 1);
      expect(record.postRemoveCount, 1);
      expect(TestLifecycleListener.preRemove, greaterThanOrEqualTo(1));
    });

    test('mapping a row fires post load', () async {
      final client = FakeDatabaseClient(defaultRows: [
        {'id': 'record-1', 'name': 'loaded'},
      ]);
      final repo = lifecycleRepo(client);

      final loaded = await repo.findById('record-1');

      expect(loaded, isNotNull);
      expect(loaded!.postLoadCount, 1);
      expect(TestLifecycleListener.postLoad, greaterThanOrEqualTo(1));
    });
  });

  group('soft delete', () {
    test('reads add the active-row filter', () async {
      final client = FakeDatabaseClient();
      final repo = softRepo(client);

      await repo.findAll();

      final sql = client.recorded.single.sql;
      expect(sql, contains('"deleted" = ?'));
      expect(client.recorded.single.parameters, [0]);
    });

    test('delete writes the flag instead of deleting the row', () async {
      final client = FakeDatabaseClient();
      final repo = softRepo(client);
      final record = TestSoftRecord()
        ..id = 'soft-1'
        ..name = 'keep me';

      await repo.delete(record);

      final statement = client.recorded.single;
      expect(statement.sql, startsWith('UPDATE'));
      expect(statement.sql, contains('"deleted" = ?'));
      expect(statement.sql, isNot(contains('DELETE')));
      expect(statement.parameters, [1, 'soft-1']);
      expect(record.deleted, isTrue);
    });

    test('deleteById loads through the filter then soft deletes', () async {
      final client = FakeDatabaseClient(defaultRows: [
        {'id': 'soft-1', 'name': 'row', 'deleted': 0},
      ]);
      final repo = softRepo(client);

      await repo.deleteById('soft-1');

      expect(client.recorded, hasLength(2));
      expect(client.recorded[0].sql, contains('"deleted" = ?'));
      expect(client.recorded[1].sql, startsWith('UPDATE'));
    });
  });

  group('embedded identifier repository access', () {
    test('readId returns the embedded identifier object', () {
      final repo = compositeRepo(FakeDatabaseClient());
      final record = TestCompositeRecord()
        ..id = TestCompositeKey.withValues(tenant: 'acme', number: 7);

      final id = repo.readId(record);
      expect(id, isNotNull);
      expect(id!.tenant, 'acme');
      expect(id.number, 7);
    });

    test('findById queries every key column and hydrates the embedded id', () async {
      final client = FakeDatabaseClient(defaultRows: [
        {'id_tenant': 'acme', 'id_number': 7, 'label': 'first'},
      ]);
      final repo = compositeRepo(client);

      final found = await repo.findById(TestCompositeKey.withValues(tenant: 'acme', number: 7));

      expect(found, isNotNull);
      expect(found!.id!.tenant, 'acme');
      expect(found.id!.number, 7);
      expect(found.label, 'first');

      final statement = client.recorded.single;
      expect(statement.sql, contains('"id_tenant" = ? AND "id_number" = ?'));
      expect(statement.parameters, ['acme', 7]);
    });

    test('update predicates on every key column', () async {
      final client = FakeDatabaseClient();
      final repo = compositeRepo(client);
      final record = TestCompositeRecord()
        ..id = TestCompositeKey.withValues(tenant: 'acme', number: 7)
        ..label = 'changed';

      await repo.save(record);

      final statement = client.recorded.single;
      expect(statement.sql, startsWith('UPDATE'));
      expect(statement.sql, contains('WHERE "id_tenant" = ? AND "id_number" = ?'));
      expect(statement.parameters, ['changed', 'acme', 7]);
    });

    test('delete predicates on every key column', () async {
      final client = FakeDatabaseClient();
      final repo = compositeRepo(client);
      final record = TestCompositeRecord()
        ..id = TestCompositeKey.withValues(tenant: 'acme', number: 7);

      await repo.delete(record);

      final statement = client.recorded.single;
      expect(statement.sql, startsWith('DELETE FROM'));
      expect(statement.sql, contains('WHERE "id_tenant" = ? AND "id_number" = ?'));
      expect(statement.parameters, ['acme', 7]);
    });
  });
}