---
title: Geospatial support
description: "Store Geometry values with @Spatial, index them, and query with Near and Within on SQL and document engines."
---

# Geospatial support

`package:jetleaf_data/geo.dart` exports geometry value objects that both the SQL
and document engines understand. A geometry knows its GeoJSON form (for document
stores) and its Well-Known Text form (for SQL spatial functions). The same values
are the arguments of the `Near` and `Within` query operators.

## Coordinates

- Coordinates are `[longitude, latitude]` pairs in decimal degrees, WGS 84
  (SRID 4326). Longitude comes first in GeoJSON and in WKT.
- No range validation happens in Dart. An out-of-range coordinate is stored as
  given and fails later in the database or spatial function.

## Geometry types

| Type | Constructor | Members |
| --- | --- | --- |
| `GeoPoint` | `GeoPoint(longitude, latitude)` | `longitude`, `latitude`, `fromGeoJson(json)`, `toGeoJson()`, `toWkt()` |
| `GeoPolygon` | `GeoPolygon(List<GeoPoint> points)` | `points`, `fromGeoJson(json)`, `toGeoJson()`, `toWkt()` |
| `GeoCircle` | `GeoCircle(center, radiusMeters)` | `center`, `radiusMeters` |
| `GeoBox` | `GeoBox(southWest, northEast)` | `southWest`, `northEast`, `toGeoJson()` |

`Geometry` is the abstract base of `GeoPoint` and `GeoPolygon`:

| Member | Returns |
| --- | --- |
| `toGeoJson()` | A map with `type` and `coordinates`. |
| `toGeoJsonString()` | The JSON encoding of `toGeoJson()`. |
| `toWkt()` | Well-Known Text, for example `POINT(13.405 52.52)`. |
| `getType()` | The GeoJSON type name read from `toGeoJson()`. |

`GeoCircle` and `GeoBox` are search shapes, not stored geometries: they do not
extend `Geometry` and have no WKT form.

```dart title="lib/place.dart"
import 'package:jetleaf_data/geo.dart';

final berlin = GeoPoint(13.405, 52.52);
final area = GeoCircle(berlin, 5000);
final viewport = GeoBox(
  GeoPoint(13.0, 52.3),
  GeoPoint(13.8, 52.7),
);

print(berlin.toWkt());       // POINT(13.405 52.52)
print(berlin.toGeoJson());   // {type: Point, coordinates: [13.405, 52.52]}
print(viewport.toGeoJson()); // a closed Polygon
```

### `GeoPolygon` details

The constructor copies the ring into an unmodifiable list and closes it: when
the last point differs from the first, the first is appended. An empty ring
stays empty. `GeoPolygon.fromGeoJson` reads only the exterior ring, skips entries
that are not lists of at least two values, and throws `EntityMappingException`
when the type is not `Polygon` or no exterior ring exists.

### `GeoBox` details

`GeoBox` does not check that `southWest` is actually south-west of `northEast`.
Its `toGeoJson()` builds a closed `GeoPolygon` with the four corners in the
order south-west, south-east, north-east, north-west.

## Rebuilding a geometry from stored data

`geometryFromJson(value, targetType)` accepts a JSON string or a decoded map and
returns a `GeoPoint` or `GeoPolygon`:

```dart
final point = geometryFromJson('{"type":"Point","coordinates":[13.4,52.5]}', GeoPoint);
final polygon = geometryFromJson(decodedMap, GeoPolygon);
```

It throws `EntityMappingException` for invalid JSON, a non-object document, or
any target type other than `GeoPoint` and `GeoPolygon`.

## Mapping a geometry field

```dart title="lib/store.dart"
@Entity()
@Table(name: 'stores')
class Store {
  @Id()
  @GeneratedValue()
  int? id;

  String name = '';

  @Spatial(
    srid: 4326,
    columnDefinition: 'geometry(Point, 4326)',
    indexed: true,
  )
  GeoPoint? location;

  Store();
}
```

`@Spatial` options:

| Option | Default | Meaning |
| --- | --- | --- |
| `srid` | `4326` | Spatial reference system id, recorded in metadata. |
| `columnDefinition` | `null` | SQL type override such as `geometry(Point, 4326)`; it wins over the dialect's default column type. |
| `indexed` | `false` | Adds an index entry for the field: a 2dsphere index on MongoDB, a normal index on SQL engines. |

`ColumnMetadata.isSpatial()` records the annotation, and the geometry field is
mapped like any other column.

## The geometry converter

`GeometryConverter` is a built-in `TypeConverter`:

- `canConvertToColumn` matches `GeoPoint` and `GeoPolygon` only.
- `toColumn` writes `toGeoJsonString()` for a `Geometry`.
- `fromColumn` rebuilds it with `geometryFromJson`, returning `null` for a null
  value.

Because it only claims those two types, `GeoCircle` and `GeoBox` are query
arguments, not persistable columns. A custom converter can handle more types.

## Indexing

- **SQL:** `@Spatial(indexed: true)` adds a normal index entry to the entity.
  Whether it is a spatial index depends on the engine and the column type.
  PostgreSQL needs PostGIS and typically a GiST index, which you create in a
  migration.
- **MongoDB:** use `@GeoSpatialIndexed(min:, max:, bits:, sparse:, name:)` on the
  field. `MongoIndexSpecification.geoSpatial(collection, field, annotation)`
  renders the `createIndex` document. The index is not created automatically.

```dart title="lib/place.dart"
@Entity()
@Document('places')
class Place {
  @Id()
  String? id;

  @GeoSpatialIndexed(name: 'idx_places_location')
  GeoPoint? location;

  Place();
}
```

## Querying with `Near` and `Within`

Both operators come from the derived-query grammar:

```dart title="lib/store_repository.dart"
@Repository()
abstract class StoreRepository extends JetleafRepository<Store, int> {
  Future<List<Store>> findByLocationNear(GeoCircle area);

  Future<List<Store>> findByLocationWithin(GeoBox viewport);
}
```

`Near` takes one `GeoCircle`. `Within` takes one `Geometry` or `GeoBox`.

Rendered forms:

| Engine | `Near` | `Within` |
| --- | --- | --- |
| PostgreSQL | `ST_DWithin(column::geography, ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography, $3)` | `ST_Within(column, ST_GeomFromGeoJSON($1))` |
| MySQL | `ST_Distance_Sphere(column, ST_SRID(ST_Point(?, ?), 4326)) <= ?` | `ST_Within(column, ST_GeomFromGeoJSON(?))` |
| SQLite/SpatiaLite | `Distance(GeomFromGeoJSON(column), MakePoint(?, ?, 4326)) <= ?` | `Within(GeomFromGeoJSON(column), GeomFromGeoJSON(?))` |
| MongoDB | `{ field: { $near: { $geometry: ..., $maxDistance: ... } } }` | `{ field: { $geoWithin: { $geometry: ... } } }` |

The circle's center longitude, latitude and radius are bound as three
parameters in that order. A `Within` binds the GeoJSON of the shape as one
parameter.

Passing the wrong argument type throws `QueryDerivationException` before any
statement runs:

```text
Near requires a GeoCircle argument, got GeoPoint
Within requires a Geometry or GeoBox argument, got String
```

## A complete example

The short snippets above show one API at a time; this section wires them into a Jetleaf application.

```dart title="lib/place.dart"
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/geo.dart';

@Entity()
@Table(name: 'places')
class Place {
  @Id()
  @GeneratedValue(strategy: GenerationStrategy.uuid)
  String? id;

  String name = '';

  @Spatial(columnDefinition: 'geometry(Point, 4326)', indexed: true)
  GeoPoint? location;

  Place();
}

@Repository()
abstract class PlaceRepository extends JetleafRepository<Place, String> {
  Future<List<Place>> findByLocationNear(GeoCircle area);
  Future<List<Place>> findByLocationWithin(GeoBox viewport);
}
```

```dart title="lib/place_service.dart"
@Service()
class PlaceService {
  PlaceService(this._places);

  final PlaceRepository _places;

  Future<List<Place>> inBerlin() => _places.findByLocationNear(
        GeoCircle(const GeoPoint(13.405, 52.52), 5000),
      );

  Future<List<Place>> inViewport() => _places.findByLocationWithin(
        GeoBox(const GeoPoint(13.0, 52.3), const GeoPoint(13.8, 52.7)),
      );
}
```

```dart title="lib/data_config.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/sqlite.dart';
import 'package:jetleaf_data_sqlite_driver/sqlite.dart';

@Configuration()
class DataConfig {
  @Pod()
  DatabaseDialect databaseDialect() => const SqliteDialect();

  @Pod()
  DatabaseClient databaseClient() => SqliteDatabaseClient.open(
        SqliteConnectionConfig.file('.jetleaf/app.sqlite'),
      );
}
```

```dart title="bin/main.dart"
import 'package:jetleaf/jetleaf.dart';

import 'package:my_app/data_config.dart';
import 'package:my_app/place_service.dart';

@JetleafApplicationStarter()
class PlaceApplication implements CommandLineRunner {
  PlaceApplication(this._places);

  final PlaceService _places;

  @override
  int getOrder() => 0;

  @override
  Future<void> run(List<String> args) async {
    final nearby = await _places.inBerlin();
    print('nearby: ${nearby.length}');
  }
}

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    PlaceApplication,
    [...args, '--jetleaf.application.type=none'],
  );
  await context?.close();
}
```

## Requirements

- The SQL engine must have spatial functions available (PostGIS for
  PostgreSQL, SpatiaLite for SQLite, spatial extensions for MySQL).
- A MongoDB collection needs a 2dsphere index for `$near` and `$geoWithin` to be
  efficient, and `$near` requires one.
- The geometry column type is engine-specific. Use `columnDefinition` when the
  dialect's default is not the type you want.
- Geometry values are converted only for `GeoPoint` and `GeoPolygon` by the
  built-in converter.

## What can go wrong

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Near requires a GeoCircle argument` | Passed a point or box | Pass `GeoCircle(center, meters)` |
| `Within requires a Geometry or GeoBox argument` | Passed a plain value | Pass a geometry or box |
| Spatial query is slow | No spatial index | Add `@Spatial(indexed: true)`, `@GeoSpatialIndexed`, or a GiST index |
| Query fails on the driver | The engine lacks spatial functions | Install the extension (PostGIS, SpatiaLite, ...) |
| Geometry reads back as text | No converter registered | Ensure `GeometryConverter` is in the registry |
| Polygon has an extra point | The constructor closes the ring | Expected |
| Coordinates are swapped | Latitude was passed first | Longitude comes first |
