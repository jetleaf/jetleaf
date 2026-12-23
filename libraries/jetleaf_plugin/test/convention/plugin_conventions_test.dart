// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:test/test.dart';

void main() {
  group('PluginConventions', () {
    test('names the plugin directory and its library path', () {
      expect(PluginConventions.DIRECTORY, '_plugin');
      expect(PluginConventions.LIBRARY_PATH, 'lib/_plugin');
    });

    test('joins a relative fragment under the library path verbatim', () {
      expect(PluginConventions.path('extension'), 'lib/_plugin/extension');
      expect(
        PluginConventions.path('manifest/assets.json'),
        'lib/_plugin/manifest/assets.json',
      );
      expect(PluginConventions.path('../outside'), 'lib/_plugin/../outside');
    });

    test('recognises paths inside a _plugin directory', () {
      expect(PluginConventions.isPluginPath('lib/_plugin/extension'), isTrue);
      expect(PluginConventions.isPluginPath('_plugin/foo.dart'), isTrue);
      expect(PluginConventions.isPluginPath('/repo/lib/_plugin'), isFalse);
    });

    test('treats backslashes as separators', () {
      expect(PluginConventions.isPluginPath(r'lib\_plugin\extension'), isTrue);
    });

    test('requires _plugin to be a whole path segment', () {
      expect(PluginConventions.isPluginPath('my_plugin_tools/x.dart'), isFalse);
      expect(PluginConventions.isPluginPath('lib/other/x.dart'), isFalse);
      expect(PluginConventions.isPluginPath(''), isFalse);
    });
  });
}
