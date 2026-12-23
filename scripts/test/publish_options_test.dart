import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:test/test.dart';

import '../src/models.dart';

void main() {
  group('PublishOptions', () {
    test('parses flags', () {
      expect(PublishOptions.parse([]), const PublishOptions());
      expect(
        PublishOptions.parse(['--yes', '--dry-run']),
        const PublishOptions(yes: true, dryRun: true),
      );
      expect(PublishOptions.parse(['-y']).yes, isTrue);
      expect(PublishOptions.parse(['-h']).help, isTrue);
    });

    test('rejects unknown flags with a Jetleaf exception', () {
      expect(
        () => PublishOptions.parse(['--nope']),
        throwsA(isA<IllegalArgumentException>()),
      );
    });
  });
}
