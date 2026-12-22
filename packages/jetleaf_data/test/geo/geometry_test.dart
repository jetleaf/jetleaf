import 'package:jetleaf_data/geo.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:test/test.dart';

void main() {
  group('Geometry', () {
    test('points use value equality from the framework mixin', () {
      const left = GeoPoint(13.4, 52.5);
      const right = GeoPoint(13.4, 52.5);

      expect(left, right);
      expect(left.hashCode, right.hashCode);
    });

    test('polygons close their exterior ring', () {
      final polygon = GeoPolygon([
        const GeoPoint(0, 0),
        const GeoPoint(0, 1),
        const GeoPoint(1, 1),
      ]);

      expect(polygon.points.length, 4);
      expect(polygon.points.first, polygon.points.last);
    });

    test('GeoJSON round-trips through geometryFromJson', () {
      const point = GeoPoint(13.4, 52.5);
      final decoded = geometryFromJson(point.toGeoJsonString(), GeoPoint);

      expect(decoded, point);
    });

    test('invalid GeoJSON raises a Jetleaf exception', () {
      expect(
        () => geometryFromJson('{not json', GeoPoint),
        throwsA(isA<EntityMappingException>()),
      );
      expect(
        () => geometryFromJson('{"type":"Polygon","coordinates":[]}', GeoPoint),
        throwsA(isA<EntityMappingException>()),
      );
    });

    test('a box renders a closed polygon', () {
      final json = const GeoBox(GeoPoint(0, 0), GeoPoint(1, 1)).toGeoJson();

      expect(json['type'], 'Polygon');
    });
  });
}
