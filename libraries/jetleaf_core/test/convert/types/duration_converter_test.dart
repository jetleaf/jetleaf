import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:test/test.dart';
import '../../lang/meta/test_data.dart' show ensureTestAotRegisteredSync;

@JetleafTest()
void main() {
  ensureTestAotRegisteredSync();
  final service = DefaultConversionService();

  Duration convert(String input) => service.convert<Duration>(input, Class<Duration>())!;

  group('StringToDurationConverter clock style', () {
    test('parses hours, minutes, seconds and milliseconds', () {
      expect(
        convert('1:30:15.500'),
        Duration(hours: 1, minutes: 30, seconds: 15, milliseconds: 500),
      );
    });

    test('parses minutes and seconds', () {
      expect(convert('30:15'), Duration(minutes: 30, seconds: 15));
    });

    test('parses seconds and milliseconds', () {
      expect(convert('15.5'), Duration(seconds: 15, milliseconds: 500));
    });

    test('parses plain seconds', () {
      expect(convert('90'), Duration(seconds: 90));
    });
  });

  group('StringToDurationConverter readable suffixes', () {
    test('parses seconds', () {
      expect(convert('30s'), Duration(seconds: 30));
    });

    test('parses minutes', () {
      expect(convert('10m'), Duration(minutes: 10));
    });

    test('parses hours', () {
      expect(convert('2h'), Duration(hours: 2));
    });

    test('parses days', () {
      expect(convert('1d'), Duration(days: 1));
    });

    test('parses milliseconds', () {
      expect(convert('500ms'), Duration(milliseconds: 500));
    });

    test('parses fractional values', () {
      expect(convert('1.5h'), Duration(hours: 1, minutes: 30));
    });

    test('is case-insensitive for the unit', () {
      expect(convert('2H'), Duration(hours: 2));
    });

    test('parses negative values', () {
      expect(convert('-30s'), Duration(seconds: -30));
    });
  });

  group('StringToDurationConverter ISO-8601', () {
    test('parses PT30S', () {
      expect(convert('PT30S'), Duration(seconds: 30));
    });

    test('parses PT2H', () {
      expect(convert('PT2H'), Duration(hours: 2));
    });

    test('parses P1D', () {
      expect(convert('P1D'), Duration(days: 1));
    });

    test('parses combined date and time sections', () {
      expect(
        convert('P1DT2H30M'),
        Duration(days: 1, hours: 2, minutes: 30),
      );
    });

    test('parses weeks', () {
      expect(convert('P2W'), Duration(days: 14));
    });

    test('parses fractional seconds', () {
      expect(convert('PT1.5S'), Duration(seconds: 1, milliseconds: 500));
    });

    test('parses a negative duration', () {
      expect(convert('-PT30S'), Duration(seconds: -30));
    });
  });

  group('StringToDurationConverter invalid input', () {
    final invalid = <String>[
      '',
      'invalid-duration',
      '10x',
      '1:2:3:4',
      '1:xx:3',
      '1:2:3.abc',
      'P',
      'PT',
      'P1Y',
      'P1DT',
    ];

    for (final input in invalid) {
      test('rejects "$input"', () {
        expect(
          () => service.convert<Duration>(input, Class<Duration>()),
          throwsA(isA<ConversionFailedException>()),
        );
      });
    }
  });
}
