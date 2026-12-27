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

import 'dart:io';

import 'demo/aggregation_demo.dart';
import 'demo/criteria_demo.dart';
import 'demo/index_demo.dart';
import 'demo/template_demo.dart';
import 'demo/update_demo.dart';

/// Runs every demo in order and reports a summary.
///
/// Each demo is independent, so one failure is printed with its stack trace
/// and the rest still run. The process exits with code `1` when any demo
/// failed, which makes the example usable as an integration check.
Future<void> main() async {
  print('Jetleaf Data MongoDB example');
  print('Runs fully offline: no MongoDB server and no extra dependencies.');

  final demos = <(String, Future<void> Function())>[
    ('criteria', runCriteriaDemo),
    ('update', runUpdateDemo),
    ('aggregation', runAggregationDemo),
    ('template', runTemplateDemo),
    ('index', runIndexDemo),
  ];

  var failed = 0;
  for (final (name, run) in demos) {
    try {
      await run();
    } catch (error, stackTrace) {
      failed++;
      stderr.writeln('Demo "$name" failed: $error');
      stderr.writeln(stackTrace);
    }
  }

  print('');
  if (failed == 0) {
    print('Summary: ${demos.length} demos passed.');
  } else {
    print('Summary: $failed of ${demos.length} demos failed.');
    exitCode = 1;
  }
}
