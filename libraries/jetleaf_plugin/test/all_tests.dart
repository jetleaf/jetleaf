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

import 'package:test/test.dart';

import './aot/aot_sub_registrar_writer_test.dart' as aot_sub_registrar_writer_test;
import './convention/plugin_conventions_test.dart' as plugin_conventions_test;
import './exceptions_test.dart' as exceptions_test;
import './extension/abstract_plugin_extension_test.dart' as abstract_plugin_extension_test;
import './extension/plugin_api_version_test.dart' as plugin_api_version_test;
import './extension/plugin_pipeline_vocabulary_test.dart' as plugin_pipeline_vocabulary_test;
import './output/diagnostic_sink_test.dart' as diagnostic_sink_test;

void main() {
  group('Jetleaf Plugin Unit Tests', () {
    aot_sub_registrar_writer_test.main();
    plugin_conventions_test.main();
    exceptions_test.main();
    abstract_plugin_extension_test.main();
    plugin_api_version_test.main();
    plugin_pipeline_vocabulary_test.main();
    diagnostic_sink_test.main();
  });
}
