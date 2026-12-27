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

import 'dart:async';
import 'dart:math' as math;

/// {@template bench_body}
/// A single repeatable unit of work measured by [BenchmarkRunner].
///
/// The body is called many times: first during warmup, then in batches while
/// samples are collected. It must therefore be safe to call repeatedly and
/// should not rely on state that only makes sense for the first invocation.
///
/// Returning a [Future] is supported; the runner awaits it before timing the
/// next call.
/// {@endtemplate}
typedef BenchmarkBody = FutureOr<void> Function();

/// {@template bench_benchmark}
/// One named measurement in a [BenchmarkSuite].
///
/// A benchmark pairs a stable, human-readable [name] with the [body] the runner
/// executes. Keep names unique inside a suite: results and baseline comparisons
/// are keyed by them.
///
/// ### Example
/// ```dart
/// final benchmark = Benchmark('metadata.getInsertColumns', () {
///   metadata.getInsertColumns();
/// });
/// ```
///
/// ### See Also
/// - [BenchmarkSuite]
/// - [BenchmarkRunner]
/// {@endtemplate}
final class Benchmark {
  /// {@template bench_benchmark_name}
  /// Stable identifier used in reports and baseline files.
  ///
  /// Use `<suite>.<operation>` so a result can be traced back to its suite.
  /// {@endtemplate}
  final String name;

  /// {@template bench_benchmark_description}
  /// One-line explanation of what the body exercises.
  /// {@endtemplate}
  final String description;

  /// {@template bench_benchmark_body}
  /// The repeatable work measured by the runner.
  /// {@endtemplate}
  final BenchmarkBody body;

  /// {@template bench_benchmark_constructor}
  /// Creates a benchmark.
  ///
  /// ### Parameters
  /// - [name]: the stable identifier.
  /// - [body]: the work to measure.
  /// - [description]: an optional one-line explanation.
  ///
  /// ### Example
  /// ```dart
  /// Benchmark('sql.postgres.select', () => dialect.renderQuery(criteria));
  /// ```
  /// {@endtemplate}
  const Benchmark(this.name, this.body, {this.description = ''});
}

/// {@template bench_suite}
/// A named group of related [Benchmark]s, optionally with shared setup.
///
/// The CLI selects suites by [name], so keep it short and lowercase. [setUp]
/// runs once before any benchmark of the suite is measured, which makes it the
/// place to build fixtures that are expensive to create (metadata, dialects,
/// in-memory repositories).
///
/// ### Contract and invariants
/// - [setUp] runs at most once per process per suite.
/// - Benchmarks run in declaration order.
/// - A suite never mutates global state that another suite depends on without
///   restoring it.
///
/// ### See Also
/// - [Benchmark]
/// - [BenchmarkRunner]
/// {@endtemplate}
final class BenchmarkSuite {
  /// {@template bench_suite_name}
  /// Short identifier used by `--suite`.
  /// {@endtemplate}
  final String name;

  /// {@template bench_suite_description}
  /// Human-readable summary printed in the report header.
  /// {@endtemplate}
  final String description;

  /// {@template bench_suite_setup}
  /// Optional one-time setup run before the first benchmark.
  /// {@endtemplate}
  final FutureOr<void> Function()? setUp;

  /// {@template bench_suite_benchmarks}
  /// The benchmarks measured by this suite, in order.
  /// {@endtemplate}
  final List<Benchmark> benchmarks;

  /// {@template bench_suite_constructor}
  /// Creates a suite.
  ///
  /// ### Parameters
  /// - [name]: the CLI identifier.
  /// - [description]: the summary printed in the report.
  /// - [benchmarks]: the measurements, in order.
  /// - [setUp]: optional one-time setup.
  /// {@endtemplate}
  const BenchmarkSuite({
    required this.name,
    required this.description,
    required this.benchmarks,
    this.setUp,
  });
}

/// {@template bench_result}
/// The statistics collected for one [Benchmark].
///
/// Latencies are microseconds per operation. The runner records one sample per
/// batch, divides by the batch size, and derives the percentiles from those
/// per-operation samples. Ops/sec is `1e6 / mean`.
///
/// ### Contract and invariants
/// - [iterations] is the number of samples, not the number of operations.
/// - [operations] is the total number of body calls measured, so
///   `operations == iterations * batchSize`.
/// - Percentiles use linear interpolation between the nearest ranks.
///
/// ### See Also
/// - [BenchmarkRunner]
/// {@endtemplate}
final class BenchmarkResult {
  /// {@template bench_result_name}
  /// The benchmark name this result belongs to.
  /// {@endtemplate}
  final String name;

  /// {@template bench_result_suite}
  /// The suite name this result belongs to.
  /// {@endtemplate}
  final String suite;

  /// {@template bench_result_description}
  /// The benchmark's one-line description.
  /// {@endtemplate}
  final String description;

  /// {@template bench_result_iterations}
  /// Number of measured samples.
  /// {@endtemplate}
  final int iterations;

  /// {@template bench_result_batch_size}
  /// Operations per sample, chosen by calibration.
  /// {@endtemplate}
  final int batchSize;

  /// {@template bench_result_operations}
  /// Total operations measured.
  /// {@endtemplate}
  final int operations;

  /// {@template bench_result_ops_per_second}
  /// Throughput derived from the mean latency.
  /// {@endtemplate}
  final double opsPerSecond;

  /// {@template bench_result_mean_micros}
  /// Arithmetic mean latency in microseconds per operation.
  /// {@endtemplate}
  final double meanMicros;

  /// {@template bench_result_p50_micros}
  /// Median latency in microseconds per operation.
  /// {@endtemplate}
  final double p50Micros;

  /// {@template bench_result_p95_micros}
  /// 95th percentile latency in microseconds per operation.
  /// {@endtemplate}
  final double p95Micros;

  /// {@template bench_result_p99_micros}
  /// 99th percentile latency in microseconds per operation.
  /// {@endtemplate}
  final double p99Micros;

  /// {@template bench_result_min_micros}
  /// Fastest observed sample, in microseconds per operation.
  /// {@endtemplate}
  final double minMicros;

  /// {@template bench_result_max_micros}
  /// Slowest observed sample, in microseconds per operation.
  /// {@endtemplate}
  final double maxMicros;

  /// {@template bench_result_constructor}
  /// Creates a result. Instances are produced by [BenchmarkRunner].
  /// {@endtemplate}
  const BenchmarkResult({
    required this.name,
    required this.suite,
    required this.description,
    required this.iterations,
    required this.batchSize,
    required this.operations,
    required this.opsPerSecond,
    required this.meanMicros,
    required this.p50Micros,
    required this.p95Micros,
    required this.p99Micros,
    required this.minMicros,
    required this.maxMicros,
  });

  /// {@template bench_result_from_json}
  /// Restores a result from a baseline document.
  ///
  /// Numeric fields accept [num] and are widened to [double], so a JSON
  /// decoder (which produces [int] for whole numbers) round-trips cleanly.
  ///
  /// ### Parameters
  /// - [json]: a map produced by [toJson].
  ///
  /// ### Returns
  /// A result with the same identifier and statistics.
  /// {@endtemplate}
  factory BenchmarkResult.fromJson(Map<String, Object?> json) =>
      BenchmarkResult(
        name: json['name']!.toString(),
        suite: json['suite']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        iterations: (json['iterations'] as num?)?.toInt() ?? 0,
        batchSize: (json['batchSize'] as num?)?.toInt() ?? 1,
        operations: (json['operations'] as num?)?.toInt() ?? 0,
        opsPerSecond: (json['opsPerSecond'] as num?)?.toDouble() ?? 0,
        meanMicros: (json['meanMicros'] as num?)?.toDouble() ?? 0,
        p50Micros: (json['p50Micros'] as num?)?.toDouble() ?? 0,
        p95Micros: (json['p95Micros'] as num?)?.toDouble() ?? 0,
        p99Micros: (json['p99Micros'] as num?)?.toDouble() ?? 0,
        minMicros: (json['minMicros'] as num?)?.toDouble() ?? 0,
        maxMicros: (json['maxMicros'] as num?)?.toDouble() ?? 0,
      );

  /// {@template bench_result_to_json}
  /// Serializes the result for baseline files.
  ///
  /// ### Returns
  /// A JSON-ready map with the identifier, configuration and every statistic.
  /// {@endtemplate}
  Map<String, Object?> toJson() => {
    'name': name,
    'suite': suite,
    'description': description,
    'iterations': iterations,
    'batchSize': batchSize,
    'operations': operations,
    'opsPerSecond': opsPerSecond,
    'meanMicros': meanMicros,
    'p50Micros': p50Micros,
    'p95Micros': p95Micros,
    'p99Micros': p99Micros,
    'minMicros': minMicros,
    'maxMicros': maxMicros,
  };
}

/// {@template bench_runner}
/// Calibrates, warms up and measures [Benchmark]s with a fixed protocol.
///
/// The protocol is:
/// 1. Run [warmup] calls to let the JIT settle and caches fill.
/// 2. Double a batch size until one batch takes at least [targetSampleMicros],
///    so timer overhead is a small fraction of each sample.
/// 3. Collect [iterations] samples, each timing one batch, and normalize to
///    microseconds per operation.
/// 4. Report mean, p50, p95, p99, min, max and ops/sec.
///
/// The runner is deterministic in its inputs but not in its output: latency
/// depends on the host. Compare runs on the same machine, not across machines.
///
/// ### See Also
/// - [BenchmarkResult]
/// {@endtemplate}
final class BenchmarkRunner {
  /// {@template bench_runner_warmup}
  /// Body calls executed before measuring.
  /// {@endtemplate}
  final int warmup;

  /// {@template bench_runner_iterations}
  /// Number of measured samples per benchmark.
  /// {@endtemplate}
  final int iterations;

  /// {@template bench_runner_target_sample_micros}
  /// Minimum duration of one sample used to pick the batch size.
  /// {@endtemplate}
  final double targetSampleMicros;

  /// {@template bench_runner_max_batch}
  /// Upper bound on the calibrated batch size.
  /// {@endtemplate}
  final int maxBatch;

  /// {@template bench_runner_constructor}
  /// Creates a runner.
  ///
  /// ### Parameters
  /// - [warmup]: body calls before measuring; defaults to 50.
  /// - [iterations]: measured samples; defaults to 200.
  /// - [targetSampleMicros]: minimum sample duration for calibration;
  ///   defaults to 200 microseconds.
  /// - [maxBatch]: batch ceiling; defaults to 65536.
  /// {@endtemplate}
  const BenchmarkRunner({
    this.warmup = 50,
    this.iterations = 200,
    this.targetSampleMicros = 200,
    this.maxBatch = 65536,
  });

  /// {@template bench_runner_run}
  /// Measures [benchmark] as part of [suite].
  ///
  /// ### Parameters
  /// - [benchmark]: the work to measure.
  /// - [suite]: the suite name recorded in the result.
  ///
  /// ### Returns
  /// A [BenchmarkResult] with the calibrated batch and the latency statistics.
  ///
  /// ### Behavior
  /// Warmup calls are not timed. Warmup stops after at least three calls once
  /// 250 milliseconds have elapsed, so slow operations do not pay for the full
  /// call count. Calibration stops at the first batch whose elapsed time
  /// reaches [targetSampleMicros] or when [maxBatch] is reached. Each measured
  /// sample is one batch, normalized by its batch size.
  /// {@endtemplate}
  Future<BenchmarkResult> run(
    Benchmark benchmark, {
    required String suite,
  }) async {
    final warmupWatch = Stopwatch()..start();
    for (var i = 0; i < warmup; i++) {
      await benchmark.body();
      // A slow operation needs few calls to settle, so stop once enough time
      // was spent instead of paying for the full call count.
      if (i >= 2 && warmupWatch.elapsedMilliseconds >= 250) break;
    }
    warmupWatch.stop();

    final stopwatch = Stopwatch();

    var batch = 1;
    while (batch < maxBatch) {
      stopwatch
        ..reset()
        ..start();
      for (var i = 0; i < batch; i++) {
        await benchmark.body();
      }
      stopwatch.stop();
      if (stopwatch.elapsedMicroseconds >= targetSampleMicros) break;
      batch *= 2;
    }

    final samples = <double>[];
    for (var i = 0; i < iterations; i++) {
      stopwatch
        ..reset()
        ..start();
      for (var j = 0; j < batch; j++) {
        await benchmark.body();
      }
      stopwatch.stop();
      samples.add(stopwatch.elapsedMicroseconds / batch);
    }

    samples.sort();
    final total = samples.fold<double>(0, (sum, value) => sum + value);
    final mean = total / samples.length;

    return BenchmarkResult(
      name: benchmark.name,
      suite: suite,
      description: benchmark.description,
      iterations: iterations,
      batchSize: batch,
      operations: iterations * batch,
      opsPerSecond: mean <= 0 ? 0 : 1e6 / mean,
      meanMicros: mean,
      p50Micros: percentile(samples, 50),
      p95Micros: percentile(samples, 95),
      p99Micros: percentile(samples, 99),
      minMicros: samples.first,
      maxMicros: samples.last,
    );
  }

  /// {@template bench_runner_percentile}
  /// Returns the [p]th percentile of the already sorted [sorted] samples.
  ///
  /// Uses linear interpolation between the two nearest ranks, so a percentile
  /// that falls between samples is a weighted average of them rather than a
  /// snap to one side.
  ///
  /// ### Parameters
  /// - [sorted]: ascending samples; the caller sorts them once.
  /// - [p]: percentile in `[0, 100]`.
  ///
  /// ### Returns
  /// The interpolated percentile, or `0` when [sorted] is empty.
  /// {@endtemplate}
  static double percentile(List<double> sorted, double p) {
    if (sorted.isEmpty) return 0;
    if (sorted.length == 1) return sorted.first;
    final rank = (p.clamp(0, 100) / 100) * (sorted.length - 1);
    final lower = rank.floor();
    final upper = rank.ceil();
    if (lower == upper) return sorted[lower];
    final weight = rank - lower;
    return sorted[lower] + (sorted[upper] - sorted[lower]) * weight;
  }
}

/// {@template bench_report}
/// Renders [BenchmarkResult]s as a human-readable table or as JSON.
///
/// The table is grouped by suite and uses microseconds for latencies and plain
/// ops/sec. Keep the output stable: the README documents its columns so two
/// runs can be compared by eye.
///
/// ### See Also
/// - [BenchmarkResult]
/// {@endtemplate}
final class BenchmarkReport {
  /// {@template bench_report_format_number}
  /// Formats a count with thousands separators.
  /// {@endtemplate}
  static String _count(double value) {
    final rounded = value.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < rounded.length; i++) {
      if (i > 0 && (rounded.length - i) % 3 == 0) buffer.write(',');
      buffer.write(rounded[i]);
    }
    return buffer.toString();
  }

  /// {@template bench_report_format_micros}
  /// Formats a latency in microseconds with adaptive precision.
  /// {@endtemplate}
  static String _micros(double value) {
    if (value >= 1000) return '${(value / 1000).toStringAsFixed(2)} ms';
    if (value >= 100) return '${value.toStringAsFixed(0)} µs';
    if (value >= 10) return '${value.toStringAsFixed(1)} µs';
    return '${value.toStringAsFixed(2)} µs';
  }

  /// {@template bench_report_render}
  /// Renders [results] grouped by suite.
  ///
  /// ### Parameters
  /// - [results]: the results to print, in run order.
  ///
  /// ### Returns
  /// The multi-line table as a string. Each row is
  /// `name | ops/sec | p50 | p95 | p99 | mean | batch`.
  /// {@endtemplate}
  static String render(List<BenchmarkResult> results) {
    final buffer = StringBuffer();
    var currentSuite = '';

    for (final result in results) {
      if (result.suite != currentSuite) {
        currentSuite = result.suite;
        buffer.writeln();
        buffer.writeln('== $currentSuite ==');
        buffer.writeln(
          '${'benchmark'.padRight(44)} ${'ops/sec'.padLeft(12)} ${'p50'.padLeft(10)} ${'p95'.padLeft(10)} ${'p99'.padLeft(10)} ${'mean'.padLeft(10)} ${'batch'.padLeft(7)}',
        );
      }

      buffer.writeln(
        '${result.name.padRight(44)} ${_count(result.opsPerSecond).padLeft(12)} ${_micros(result.p50Micros).padLeft(10)} ${_micros(result.p95Micros).padLeft(10)} ${_micros(result.p99Micros).padLeft(10)} ${_micros(result.meanMicros).padLeft(10)} ${result.batchSize.toString().padLeft(7)}',
      );
    }

    return buffer.toString();
  }

  /// {@template bench_report_render_json}
  /// Renders [results] as a JSON-ready document.
  ///
  /// ### Parameters
  /// - [results]: the results to serialize.
  /// - [metadata]: extra top-level fields such as the generator version or
  ///   configuration.
  ///
  /// ### Returns
  /// A map with `results` and the merged [metadata].
  /// {@endtemplate}
  static Map<String, Object?> renderJson(
    List<BenchmarkResult> results, {
    Map<String, Object?> metadata = const {},
  }) => {
    ...metadata,
    'results': [for (final result in results) result.toJson()],
  };

  /// {@template bench_report_compare}
  /// Compares [current] results against a previously saved baseline.
  ///
  /// Matching is by benchmark name. The comparison reports the throughput
  /// ratio and the p95 ratio, which is enough to spot a regression without
  /// pretending the numbers are exact.
  ///
  /// ### Parameters
  /// - [current]: results from this run.
  /// - [baseline]: results loaded from a baseline JSON document.
  ///
  /// ### Returns
  /// A table string. A positive percentage means the current run is faster
  /// for ops/sec and slower for p95.
  /// {@endtemplate}
  static String compare(
    List<BenchmarkResult> current,
    List<BenchmarkResult> baseline,
  ) {
    final previous = {for (final result in baseline) result.name: result};
    final buffer = StringBuffer();
    buffer.writeln();
    buffer.writeln('== baseline comparison ==');
    buffer.writeln(
      '${'benchmark'.padRight(44)} ${'ops/sec Δ'.padLeft(12)} ${'p95 Δ'.padLeft(12)}',
    );

    for (final result in current) {
      final before = previous[result.name];
      if (before == null) continue;
      final opsDelta = before.opsPerSecond <= 0
          ? 0.0
          : (result.opsPerSecond - before.opsPerSecond) /
                before.opsPerSecond *
                100;
      final p95Delta = before.p95Micros <= 0
          ? 0.0
          : (result.p95Micros - before.p95Micros) / before.p95Micros * 100;
      buffer.writeln(
        '${result.name.padRight(44)} ${'${opsDelta >= 0 ? '+' : ''}${opsDelta.toStringAsFixed(1)}%'.padLeft(12)} ${'${p95Delta >= 0 ? '+' : ''}${p95Delta.toStringAsFixed(1)}%'.padLeft(12)}',
      );
    }

    return buffer.toString();
  }
}

/// {@template bench_log_scale}
/// Formats an integer with a binary-prefixed scale suffix.
///
/// Used by the CLI help to describe batch limits, not by the report.
/// {@endtemplate}
String logScale(int value) {
  if (value >= 1 << 20) return '${(value / (1 << 20)).toStringAsFixed(0)}M';
  if (value >= 1 << 10) return '${(value / (1 << 10)).toStringAsFixed(0)}K';
  return value.toString();
}

/// {@template bench_median_of}
/// Returns the median of an unsorted list, or `0` for an empty list.
///
/// A small helper kept public so suites can summarize generated fixtures
/// without duplicating the sort-and-pick logic.
/// {@endtemplate}
double medianOf(List<double> values) {
  if (values.isEmpty) return 0;
  final sorted = List<double>.of(values)..sort();
  return BenchmarkRunner.percentile(sorted, 50);
}

/// {@template bench_mean_of}
/// Returns the arithmetic mean of [values], or `0` when empty.
/// {@endtemplate}
double meanOf(List<double> values) => values.isEmpty
    ? 0
    : values.fold<double>(0, (sum, value) => sum + value) / values.length;

/// {@template bench_stddev_of}
/// Returns the population standard deviation of [values], or `0` when empty.
///
/// The harness uses it only for diagnostics; the report relies on percentiles
/// because latency distributions are skewed.
/// {@endtemplate}
double stddevOf(List<double> values) {
  if (values.isEmpty) return 0;
  final mean = meanOf(values);
  final variance =
      values.fold<double>(0, (sum, value) => sum + math.pow(value - mean, 2)) /
      values.length;
  return math.sqrt(variance);
}
