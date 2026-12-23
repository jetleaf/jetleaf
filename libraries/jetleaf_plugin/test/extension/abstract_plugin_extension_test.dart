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

final class _FakeExtension extends AbstractPluginExtension {
  const _FakeExtension();

  @override
  String obtainId() => 'fake';

  @override
  Future<void> run(PluginContext context) async {}
}

void main() {
  group('AbstractPluginExtension defaults', () {
    const extension = _FakeExtension();

    test('is const constructible', () {
      expect(extension, isA<PluginExtension>());
      expect(extension.obtainId(), 'fake');
    });

    test('starts at version 1.0.0', () {
      expect(extension.readVersion(), '1.0.0');
    });

    test('supports exactly the current API version', () {
      expect(
        extension.readSupportedApiVersions(),
        equals(PluginApiVersion.CURRENT_RANGE),
      );
    });

    test('runs at the generation phase only', () {
      expect(extension.resolvePhases(), {PluginPhase.generation});
    });

    test('has no ordering constraint, priority or best-effort flag', () {
      expect(extension.resolveRunsAfter(), isEmpty);
      expect(extension.resolvePriority(), 0);
      expect(extension.isBestEffort(), isFalse);
    });
  });
}
