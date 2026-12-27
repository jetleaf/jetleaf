import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:test/test.dart';

import '../src/registry_client.dart';

void main() {
  group('PackagePublication', () {
    test('detects an already-published version', () {
      const publication = PackagePublication(
        packageName: 'jetleaf_core',
        versions: ['2.0.0', '2.1.0', '2.2.0'],
      );

      expect(publication.contains('2.1.0'), isTrue);
      expect(publication.contains('3.0.0'), isFalse);
      expect(publication.latestVersion, '2.2.0');
    });

    test('parses the pub.dev JSON payload', () {
      final publication = PackagePublication.fromJson('jetleaf_core', '''
{"name":"jetleaf_core","versions":[{"version":"1.0.0"},{"version":"2.0.0"}]}
''');

      expect(publication.packageName, 'jetleaf_core');
      expect(publication.versions, ['1.0.0', '2.0.0']);
    });

    test('wraps malformed registry payloads in a Jetleaf exception', () {
      expect(
        () => PackagePublication.fromJson('broken', '{not json'),
        throwsA(isA<IllegalStateException>()),
      );
      expect(
        () => PackagePublication.fromJson('broken', '{"name":"broken"}'),
        throwsA(isA<IllegalStateException>()),
      );
    });
  });
}
