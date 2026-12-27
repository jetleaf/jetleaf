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

import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/lang.dart';

import 'src/harness.dart';
import 'src/suites/collection_suite.dart';
import 'src/suites/metadata_suite.dart';
import 'src/suites/mongo_suite.dart';
import 'src/suites/repository_suite.dart';
import 'src/suites/schema_suite.dart';
import 'src/suites/sql_suite.dart';
import 'src/support/fixtures.dart';

/// {@template bench_cli}
/// Command-line entry point for the Jetleaf Data benchmark harness.
///
/// It builds the fixtures once, selects suites, runs every benchmark with the
/// configured [BenchmarkRunner], prints a table and optionally writes a JSON
/// baseline or compares against one.
///
/// ### Usage
/// ```bash
/// dart run benchmark/jetleaf_data/benchmark.dart --list
/// dart run benchmark/jetleaf_data/benchmark.dart --suite sql,mongo
/// dart run benchmark/jetleaf_data/benchmark.dart --iterations 500 --json baseline.json
/// ```
///
/// Run it from the repository root so Dart resolves the workspace package
/// configuration. No build step is required.
///
/// ### Exit codes
/// - `0` on success.
/// - `1` on an unknown option or suite.
/// - `2` when `--baseline` points at an unreadable document.
/// {@endtemplate}
Future<void> main(List<String> arguments) async {
  late final _Options options;
  try {
    options = _Options.parse(arguments);
  } on IllegalArgumentException catch (error) {
    stderr.writeln(error.message);
    stderr.writeln(_usage);
    exitCode = 1;
    return;
  }

  if (options.showHelp) {
    stdout.writeln(_usage);
    return;
  }

  final fixtures = BenchFixtures();
  final built = [
    metadataSuite(fixtures),
    repositorySuite(fixtures),
    sqlSuite(fixtures),
    mongoSuite(fixtures),
    collectionSuite(fixtures),
    schemaSuite(fixtures),
  ];
  final suites = {for (final suite in built) suite.name: suite};

  if (options.list) {
    stdout.writeln('Available suites:');
    for (final suite in suites.values) {
      stdout.writeln('  ${suite.name.padRight(12)} ${suite.description}');
    }
    return;
  }

  final selected = options.selectedSuites;
  final unknown = selected.where((name) => !suites.containsKey(name)).toList();
  if (unknown.isNotEmpty) {
    stderr.writeln('Unknown suite(s): ${unknown.join(', ')}');
    stderr.writeln('Run with --list to see the available suites.');
    exitCode = 1;
    return;
  }

  final runner = BenchmarkRunner(
    warmup: options.warmup,
    iterations: options.iterations,
    targetSampleMicros: options.targetMicros,
  );

  final results = <BenchmarkResult>[];
  for (final name in selected) {
    final suite = suites[name]!;
    stdout.writeln('Running ${suite.name}: ${suite.description}');
    await suite.setUp?.call();
    for (final benchmark in suite.benchmarks) {
      final result = await runner.run(benchmark, suite: suite.name);
      results.add(result);
      stdout.writeln(
        '  ${result.name.padRight(44)} ${result.opsPerSecond.round().toString().padLeft(12)} ops/s',
      );
    }
  }

  stdout.writeln();
  stdout.writeln(
    'Protocol: warmup=${options.warmup} calls, iterations=${options.iterations} samples, '
    'target=${options.targetMicros.toStringAsFixed(0)} µs per sample',
  );
  stdout.writeln(BenchmarkReport.render(results));

  if (options.jsonPath != null) {
    final document = BenchmarkReport.renderJson(
      results,
      metadata: {
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'config': {
          'warmup': options.warmup,
          'iterations': options.iterations,
          'targetMicros': options.targetMicros,
        },
      },
    );
    File(
      options.jsonPath!,
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(document));
    stdout.writeln('Wrote ${options.jsonPath}');
  }

  if (options.baselinePath != null) {
    final baselineFile = File(options.baselinePath!);
    if (!baselineFile.existsSync()) {
      stderr.writeln('Baseline not found: ${options.baselinePath}');
      exitCode = 2;
      return;
    }
    final decoded = jsonDecode(baselineFile.readAsStringSync());
    if (decoded is! Map<String, Object?> || decoded['results'] is! List) {
      stderr.writeln(
        'Baseline is not a benchmark document: ${options.baselinePath}',
      );
      exitCode = 2;
      return;
    }
    final baseline = [
      for (final entry in decoded['results'] as List)
        BenchmarkResult.fromJson(Map<String, Object?>.from(entry as Map)),
    ];
    stdout.writeln(BenchmarkReport.compare(results, baseline));
  }
}

/// {@template bench_usage}
/// Help text printed by `--help`.
/// {@endtemplate}
const String _usage = '''
Jetleaf Data benchmarks

Usage: dart run benchmark/jetleaf_data/benchmark.dart [options]

Options:
  --list                     List the available suites and exit.
  --suite <names>            Comma-separated suites to run (repeatable).
                             Defaults to every suite.
  --iterations <n>           Measured samples per benchmark (default: 200).
  --warmup <n>               Untimed calls before measuring (default: 50).
  --target-micros <n>        Minimum sample duration used to pick the batch
                             size (default: 200).
  --json <path>              Write the results as a JSON baseline.
  --baseline <path>          Compare this run against a saved baseline.
  --help                     Show this message.

Suites: metadata, repository, sql, mongo, collection, schema
''';

/// {@template bench_options}
/// Parsed command-line options.
///
/// The parser is intentionally tiny: the harness has no dependency beyond the
/// Dart SDK. Unknown options fail loudly instead of being ignored, so a typo
/// cannot silently run the wrong configuration.
/// {@endtemplate}
final class _Options {
  /// {@template bench_options_list}
  /// Whether to list suites and exit.
  /// {@endtemplate}
  final bool list;

  /// {@template bench_options_show_help}
  /// Whether to print usage and exit.
  /// {@endtemplate}
  final bool showHelp;

  /// {@template bench_options_selected_suites}
  /// Suites requested on the command line.
  /// {@endtemplate}
  final List<String> selectedSuites;

  /// {@template bench_options_iterations}
  /// Measured samples per benchmark.
  /// {@endtemplate}
  final int iterations;

  /// {@template bench_options_warmup}
  /// Untimed calls before measuring.
  /// {@endtemplate}
  final int warmup;

  /// {@template bench_options_target_micros}
  /// Minimum sample duration for calibration.
  /// {@endtemplate}
  final double targetMicros;

  /// {@template bench_options_json_path}
  /// Destination of the JSON baseline, if any.
  /// {@endtemplate}
  final String? jsonPath;

  /// {@template bench_options_baseline_path}
  /// Baseline to compare against, if any.
  /// {@endtemplate}
  final String? baselinePath;

  const _Options({
    required this.list,
    required this.showHelp,
    required this.selectedSuites,
    required this.iterations,
    required this.warmup,
    required this.targetMicros,
    required this.jsonPath,
    required this.baselinePath,
  });

  /// {@template bench_options_all_suites}
  /// Every suite, in run order.
  /// {@endtemplate}
  static const List<String> allSuites = [
    'metadata',
    'repository',
    'sql',
    'mongo',
    'collection',
    'schema',
  ];

  /// {@template bench_options_parse}
  /// Parses [arguments].
  ///
  /// ### Parameters
  /// - [arguments]: argv without the executable.
  ///
  /// ### Returns
  /// The parsed options; defaults apply when a flag is absent.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for an unknown flag, a missing value or a
  /// non-numeric count. The entry point turns it into a usage message and a
  /// non-zero exit.
  /// {@endtemplate}
  factory _Options.parse(List<String> arguments) {
    var list = false;
    var showHelp = false;
    final selected = <String>[];
    var iterations = 200;
    var warmup = 50;
    var targetMicros = 200.0;
    String? jsonPath;
    String? baselinePath;

    for (var i = 0; i < arguments.length; i++) {
      final argument = arguments[i];
      String value() {
        if (i + 1 >= arguments.length) {
          throw IllegalArgumentException('Missing value for $argument');
        }
        return arguments[++i];
      }

      int intValue() {
        final raw = value();
        final parsed = int.tryParse(raw);
        if (parsed == null) {
          throw IllegalArgumentException(
            'Expected an integer for $argument, got "$raw"',
          );
        }
        return parsed;
      }

      double doubleValue() {
        final raw = value();
        final parsed = double.tryParse(raw);
        if (parsed == null) {
          throw IllegalArgumentException(
            'Expected a number for $argument, got "$raw"',
          );
        }
        return parsed;
      }

      switch (argument) {
        case '--list':
          list = true;
        case '--help':
        case '-h':
          showHelp = true;
        case '--suite':
          selected.addAll(
            value()
                .split(',')
                .map((name) => name.trim())
                .where((name) => name.isNotEmpty),
          );
        case '--iterations':
          iterations = intValue();
        case '--warmup':
          warmup = intValue();
        case '--target-micros':
          targetMicros = doubleValue();
        case '--json':
          jsonPath = value();
        case '--baseline':
          baselinePath = value();
        default:
          throw IllegalArgumentException('Unknown option: $argument');
      }
    }

    return _Options(
      list: list,
      showHelp: showHelp,
      selectedSuites: selected.isEmpty ? allSuites : selected,
      iterations: iterations,
      warmup: warmup,
      targetMicros: targetMicros,
      jsonPath: jsonPath,
      baselinePath: baselinePath,
    );
  }
}
