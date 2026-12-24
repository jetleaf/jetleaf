import 'dart:async';

import 'package:jetleaf_core/lang.dart' show IllegalStateException;

/// Outcome of one integration check.
class CheckResult {
  /// Human-readable name of the check.
  final String name;

  /// Whether the check's assertions held.
  final bool passed;

  /// Failure description, or `null` when the check passed.
  final String? failure;

  /// Creates a result.
  const CheckResult({required this.name, required this.passed, this.failure});

  @override
  String toString() => '${passed ? 'PASS' : 'FAIL'}  $name${failure == null ? '' : '  ($failure)'}';
}

/// A named family of checks that can be executed against a [CheckRunner].
abstract interface class CheckGroup {
  /// Name printed in the summary table.
  String obtainName();

  /// Executes every check in this group.
  Future<void> run(CheckRunner runner);
}

/// Collects check outcomes and offers assertion helpers.
///
/// A check body that throws is recorded as a failure; the runner keeps going so
/// one broken family never hides the rest of the report.
class CheckRunner {
  final List<CheckResult> _results = [];

  /// Every recorded result, in execution order.
  List<CheckResult> obtainResults() => List.unmodifiable(_results);

  /// Number of checks that passed.
  int obtainPassedCount() => _results.where((result) => result.passed).length;

  /// Number of checks that failed.
  int obtainFailedCount() => _results.where((result) => !result.passed).length;

  /// Whether every recorded check passed.
  bool hasPassed() => obtainFailedCount() == 0;

  /// Runs [body] and records a PASS/FAIL line under [name].
  Future<void> check(String name, FutureOr<void> Function() body) async {
    try {
      await body();
      _results.add(CheckResult(name: name, passed: true));
    } catch (error) {
      _results.add(CheckResult(name: name, passed: false, failure: error.toString()));
    }
  }

  /// Asserts [condition], failing the current check with [message] otherwise.
  void ensure(bool condition, String message) {
    if (!condition) throw IllegalStateException(message);
  }

  /// Asserts that [actual] equals [expected].
  void ensureEquals(Object? actual, Object? expected, String what) {
    if (actual != expected) {
      throw IllegalStateException('$what: expected <$expected> but was <$actual>');
    }
  }

  /// Runs [body] and asserts that it throws [T].
  Future<void> expectThrows<T>(String name, FutureOr<void> Function() body) {
    return check(name, () async {
      try {
        await body();
      } catch (error) {
        if (error is T) return;
        throw IllegalStateException('Expected $T but caught ${error.runtimeType}: $error');
      }
      throw IllegalStateException('Expected $T but nothing was thrown');
    });
  }
}
