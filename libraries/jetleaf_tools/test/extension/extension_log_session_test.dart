import 'dart:async';

import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_tools/src/plugin/output/extension_log_session.dart';
import 'package:test/test.dart';

void main() {
  group('ExtensionLogOptions', () {
    test('is disabled without the flag', () {
      final options = ExtensionLogOptions.fromArguments(const []);
      expect(options.enabled, isFalse);
      expect(options.shows('anything'), isFalse);
    });

    test('bare flag and =true show every extension', () {
      for (final args in const [
        ['--show-extension-logs'],
        ['--show-extension-logs=true'],
      ]) {
        final options = ExtensionLogOptions.fromArguments(args);
        expect(options.enabled, isTrue);
        expect(options.shows('a'), isTrue);
        expect(options.shows('b'), isTrue);
      }
    });

    test('=false disables logging', () {
      final options =
          ExtensionLogOptions.fromArguments(const ['--show-extension-logs=false']);
      expect(options.enabled, isFalse);
      expect(options.shows('a'), isFalse);
    });

    test('an id only shows that extension', () {
      final options = ExtensionLogOptions.fromArguments(
        const ['--show-extension-logs=my.extension'],
      );
      expect(options.shows('my.extension'), isTrue);
      expect(options.shows('other.extension'), isFalse);
    });

    test('the last occurrence wins', () {
      final options = ExtensionLogOptions.fromArguments(const [
        '--show-extension-logs=true',
        '--show-extension-logs=other',
      ]);
      expect(options.shows('other'), isTrue);
      expect(options.shows('a'), isFalse);
    });
  });

  group('ExtensionLogListener', () {
    test('attributes logs to the active extension and filters by id', () {
      final logger = LogFactory.getLog('extensions');
      final listener = attachExtensionLogging(
        logger,
        const ['--show-extension-logs=a'],
      );
      expect(listener, isNotNull);

      final lines = <String>[];
      runZoned(
        () {
          listener!.activeExtensionId = 'a';
          logger.info('from a');
          listener.activeExtensionId = 'b';
          logger.info('from b');
          listener.activeExtensionId = null;
          logger.info('from nobody');
        },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => lines.add(line),
        ),
      );

      expect(lines, hasLength(1));
      expect(lines.single, contains('[a]'));
      expect(lines.single, contains('from a'));
    });

    test('does nothing when logging is disabled', () {
      final logger = LogFactory.getLog('extensions');
      expect(attachExtensionLogging(logger, const []), isNull);
      expect(logger.logListener, isNull);
    });
  });
}
