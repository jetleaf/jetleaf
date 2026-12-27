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
  group('PluginPhase', () {
    test('declares the pipeline in execution order', () {
      expect(PluginPhase.values.map((phase) => phase.name), [
        'discovery',
        'analysis',
        'generation',
        'pruning',
        'persistence',
        'registration',
        'finalization',
      ]);
    });

    test('uses the declared order as the index', () {
      expect(PluginPhase.discovery.index, 0);
      expect(PluginPhase.generation.index, 2);
      expect(PluginPhase.finalization.index, PluginPhase.values.length - 1);
    });
  });

  group('PluginMode', () {
    test('exposes the four build modes', () {
      expect(
        PluginMode.values.map((mode) => mode.name),
        ['build', 'test', 'proxy', 'dev'],
      );
    });
  });

  group('PluginDiagnosticSeverity', () {
    test('orders severities from least to most severe', () {
      expect(PluginDiagnosticSeverity.info.index, 0);
      expect(PluginDiagnosticSeverity.warning.index, 1);
      expect(PluginDiagnosticSeverity.error.index, 2);
    });
  });
}
