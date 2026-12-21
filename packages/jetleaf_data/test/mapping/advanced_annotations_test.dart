// test/mapping/advanced_annotations_test.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';

class TestUpperCaseConverter extends BaseTypeConverter {
  const TestUpperCaseConverter();

  @override
  bool canConvertToColumn(Type attributeType) => attributeType == String;

  @override
  Object? toColumn(Object? value) => value?.toString().toUpperCase();

  @override
  Object? fromColumn(Object? value, Type attributeType) => value?.toString().toLowerCase();
}

enum TestMood { calm, excited, furious }

@MappedSuperclass()
class TestAuditBase {
  @CreatedDate()
  DateTime? createdAt;
}

@Embeddable()
class TestOrderKey {
  String? tenant;
  int? number;

  TestOrderKey();

  TestOrderKey.withValues({this.tenant, this.number});
}

@Inheritance(strategy: InheritanceType.joined)
@Entity()
@Table(name: 'advanced_orders')
@NamedQuery(name: 'AdvancedOrder.byTenant', query: 'SELECT o FROM AdvancedOrder o')
@SoftDelete(column: 'deleted')
class TestAdvancedOrder extends TestAuditBase {
  @EmbeddedId()
  TestOrderKey? id;

  @Enumerated(EnumType.ordinal)
  TestMood? mood;

  @Temporal(TemporalType.date)
  DateTime? day;

  @Lob()
  String? body;

  @Convert(converter: ClassType<TestUpperCaseConverter>())
  String? code;

  bool deleted = false;

  TestAdvancedOrder();
}

@Entity()
@Table(name: 'collection_owners')
class TestCollectionOwner {
  @Id()
  String? id;

  @ElementCollection()
  @CollectionTable(name: 'owner_tags', joinColumn: 'owner_id', valueColumn: 'tag')
  @MappedCollection(name: 'tags')
  List<String> tags = [];

  TestCollectionOwner();
}

void main() {
  setUpAll(ensureAotRegistered);

  late EntityMetadata<TestAdvancedOrder> order;
  late EntityMetadata<TestCollectionOwner> owner;

  setUpAll(() {
    order = EntityMetadataRegistry.instance.get<TestAdvancedOrder>();
    owner = EntityMetadataRegistry.instance.get<TestCollectionOwner>();
  });

  group('embedded identifier', () {
    test('getIdColumn is null and the composite accessor exposes key columns', () {
      expect(order.getIdColumn(), isNull);
      expect(order.hasEmbeddedId(), isTrue);
      expect(order.getEmbeddedIdProperty(), 'id');

      final key = order.getEmbeddedId();
      expect(key, isNotNull);
      expect(key!.map((column) => column.getProperty()), ['id.tenant', 'id.number']);
      expect(key.map((column) => column.getName()), ['id_tenant', 'id_number']);
      expect(key.every((column) => column.isId()), isTrue);
      expect(key.every((column) => column.isEmbeddedId()), isTrue);
    });

    test('embedded key columns are inserted but never updated', () {
      final inserted = order.getInsertColumns().map((column) => column.getProperty());
      final updated = order.getUpdateColumns().map((column) => column.getProperty());

      expect(inserted, containsAll(['id.tenant', 'id.number']));
      expect(updated, isNot(contains('id.tenant')));
      expect(updated, isNot(contains('id.number')));
    });
  });

  test('inheritance and mapped superclass metadata are recorded', () {
    expect(order.getInheritanceStrategy(), InheritanceType.joined);
    expect(order.getMappedSuperclasses(), contains('TestAuditBase'));
    expect(order.columnByProperty('createdAt'), isNotNull);
  });

  test('named queries are stored and looked up by name', () {
    expect(order.getNamedQuery('AdvancedOrder.byTenant'), 'SELECT o FROM AdvancedOrder o');
    expect(order.getNamedQueries(), hasLength(1));
    expect(order.getNamedQuery('missing'), isNull);
  });

  test('soft delete metadata is resolved from the entity annotation', () {
    expect(order.isSoftDeleteEnabled(), isTrue);
    expect(order.getSoftDeleteColumn()?.getProperty(), 'deleted');
    expect(order.getSoftDeleteActiveValue(), false);
    expect(order.getSoftDeleteDeletedValue(), true);
  });

  test('converter, enumerated, temporal and lob annotations are recorded', () {
    expect(order.columnByProperty('code')?.getConverterClass(), isNotNull);
    expect(order.columnByProperty('mood')?.getEnumeratedType(), EnumType.ordinal);
    expect(order.columnByProperty('day')?.getTemporalType(), TemporalType.date);
    expect(order.columnByProperty('body')?.isLob(), isTrue);
  });

  test('field-level converter wins over the global registry converter', () {
    final converters = TypeConverterRegistry.defaults();
    final code = order.columnByProperty('code')!;

    expect(converters.toColumnValue(code, 'hello'), 'HELLO');
    expect(converters.fromColumnValue(code, 'HELLO'), 'hello');

    // A plain String column still uses the global chain.
    final plain = order.columnByProperty('body')!;
    expect(converters.toColumnValue(plain, 'hello'), 'hello');
  });

  test('@Enumerated(ordinal) stores and restores the declaration index', () {
    final converters = TypeConverterRegistry.defaults();
    final mood = order.columnByProperty('mood')!;

    expect(converters.toColumnValue(mood, TestMood.furious), 2);
    expect(converters.fromColumnValue(mood, 2), TestMood.furious);
    expect(converters.fromColumnValue(mood, 0), TestMood.calm);
  });

  test('@Temporal(date) keeps only the calendar date', () {
    final converters = TypeConverterRegistry.defaults();
    final day = order.columnByProperty('day')!;

    final stored = converters.toColumnValue(day, DateTime(2024, 5, 1, 12, 30)) as String;
    expect(stored, startsWith('2024-05-01T00:00'));

    final restored = converters.fromColumnValue(day, stored) as DateTime;
    expect([restored.year, restored.month, restored.day], [2024, 5, 1]);
  });

  test('@ElementCollection records the collection table and join column', () {
    final relationship = owner.relationshipByProperty('tags')!;

    expect(relationship.isElementCollection(), isTrue);
    expect(relationship.getType(), RelationshipType.oneToMany);
    expect(relationship.getCollectionTable(), 'owner_tags');
    expect(relationship.getJoinColumn(), 'owner_id');
    expect(relationship.getJoinTable(), 'owner_tags');
    expect(relationship.getMappedCollection(), 'tags');
    expect(relationship.getTargetEntity(), String);
  });
}
