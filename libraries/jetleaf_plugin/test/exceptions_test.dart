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
  group('PluginException', () {
    test('keeps the message as given', () {
      final exception = PluginException('pipeline failed');

      expect(exception.message, 'pipeline failed');
      expect(exception.cause, isNull);
    });

    test('exposes an optional cause', () {
      final cause = StateError('boom');
      final exception = PluginException('pipeline failed', cause: cause);

      expect(exception.cause, same(cause));
    });
  });

  group('PluginCycleException', () {
    test('stores the closed path and formats it', () {
      final exception = PluginCycleException(['a', 'b', 'c', 'a']);

      expect(exception.cycle, ['a', 'b', 'c', 'a']);
      expect(exception.message, 'Plugin ordering cycle: a -> b -> c -> a');
      expect(exception, isA<PluginException>());
    });
  });

  group('PluginUnknownDependencyException', () {
    test('stores every field and names them in the message', () {
      final exception = PluginUnknownDependencyException(
        extensionId: 'orders',
        dependencyId: 'inventory',
        knownIds: ['billing', 'orders'],
      );

      expect(exception.extensionId, 'orders');
      expect(exception.dependencyId, 'inventory');
      expect(exception.knownIds, ['billing', 'orders']);
      expect(
        exception.message,
        'Plugin "orders" runs after unknown plugin "inventory". '
        'Known ids: billing, orders',
      );
    });
  });

  group('PluginDuplicateIdException', () {
    test('quotes the duplicated id', () {
      final exception = PluginDuplicateIdException('orders');

      expect(exception.id, 'orders');
      expect(exception.message, 'Plugin id "orders" is declared more than once');
    });
  });

  group('PluginUnsupportedApiVersionException', () {
    test('stores the range and the host version', () {
      final exception = PluginUnsupportedApiVersionException(
        extensionId: 'orders',
        hostVersion: 3,
        minimumVersion: 1,
        maximumVersion: 2,
      );

      expect(exception.extensionId, 'orders');
      expect(exception.hostVersion, 3);
      expect(exception.minimumVersion, 1);
      expect(exception.maximumVersion, 2);
      expect(
        exception.message,
        'Plugin "orders" supports SPI versions 1..2 but the host implements 3',
      );
    });
  });

  group('PluginMissingException', () {
    test('keeps the raw reference and folds the reason into the message', () {
      final exception = PluginMissingException(
        'build-summry',
        'no built-in extension with that id',
      );

      expect(exception.reference, 'build-summry');
      expect(
        exception.message,
        'Plugin "build-summry" could not be loaded: '
        'no built-in extension with that id',
      );
    });
  });

  group('PluginExecutionException', () {
    test('names the extension and interpolates the original error', () {
      final exception = PluginExecutionException(
        'orders',
        StateError('database is down'),
      );

      expect(exception.extensionId, 'orders');
      expect(exception.message, 'Plugin "orders" failed: Bad state: database is down');
      expect(exception.cause, isNull);
    });
  });
}
