// test/mapping/embedded_mapping_test.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:test/test.dart';

import '../support/ensure_registry.dart';

@Embeddable()
class TestAddress {
  String? city;

  @Column(name: 'street_line')
  String? street;

  int? zip;

  TestAddress();
}

@Embeddable()
class TestGeo {
  double? lat;
  double? lng;

  TestGeo();
}

@Embeddable()
class TestLocation {
  String? label;

  @Embedded()
  TestGeo? geo;

  TestLocation();
}

@Entity()
@Table(name: 'embedded_people')
class TestEmbeddedPerson {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  @Embedded()
  TestAddress? address;

  @Embedded()
  @AttributeOverrides([
    AttributeOverride(name: 'city', column: Column(name: 'work_city')),
    AttributeOverride(name: 'street', column: Column(name: 'work_street')),
  ])
  TestAddress? work;

  @Embedded()
  TestLocation? location;

  TestEmbeddedPerson();
}

void main() {
  setUpAll(ensureAotRegistered);

  late EntityMetadata<TestEmbeddedPerson> metadata;

  setUpAll(() {
    metadata = EntityMetadataRegistry.instance.get<TestEmbeddedPerson>();
  });

  test('embedded fields expand into deterministic nested columns', () {
    expect(metadata.columnByProperty('address.city')?.getName(), 'address_city');
    expect(metadata.columnByProperty('address.street')?.getName(), 'street_line');
    expect(metadata.columnByProperty('address.zip')?.getName(), 'address_zip');

    // Nested embeddable: prefix accumulates.
    expect(metadata.columnByProperty('location.geo.lat')?.getName(), 'location_geo_lat');
  });

  test('@AttributeOverrides rename individual nested columns', () {
    expect(metadata.columnByProperty('work.city')?.getName(), 'work_city');
    expect(metadata.columnByProperty('work.street')?.getName(), 'work_street');
    expect(metadata.columnByProperty('work.zip')?.getName(), 'work_zip');
  });

  test('readAttribute and writeAttribute support dotted paths', () {
    final person = TestEmbeddedPerson();

    metadata.writeAttribute(person, 'address.city', 'Paris');
    metadata.writeAttribute(person, 'address.zip', 75001);
    metadata.writeAttribute(person, 'location.geo.lat', 48.8566);

    expect(person.address, isNotNull);
    expect(person.address!.city, 'Paris');
    expect(person.address!.zip, 75001);
    expect(person.location!.geo!.lat, 48.8566);

    expect(metadata.readAttribute(person, 'address.city'), 'Paris');
    expect(metadata.readAttribute(person, 'location.geo.lat'), 48.8566);
    expect(metadata.readAttribute(person, 'address.missing'), isNull);
  });

  test('row mapper hydrates nested paths', () {
    final mapper = EntityRowMapper<TestEmbeddedPerson>(metadata);

    final person = mapper.mapRow({
      'id': 'person-1',
      'address_city': 'Paris',
      'street_line': 'Rue de Rivoli',
      'address_zip': 75001,
      'work_city': 'Lyon',
      'location_geo_lat': 45.75,
    });

    expect(person.id, 'person-1');
    expect(person.address!.city, 'Paris');
    expect(person.address!.street, 'Rue de Rivoli');
    expect(person.address!.zip, 75001);
    expect(person.work!.city, 'Lyon');
    expect(person.location!.geo!.lat, 45.75);
  });
}
