// sample_projects/data_app_mongo/lib/support/parity_report.dart

import 'dart:async';

/// A named check outcome.
enum CheckStatus { passed, failed, skipped }

/// One row of the parity report.
final class CheckResult {
  final String section;
  final String name;
  final CheckStatus status;
  final String? message;

  const CheckResult(this.section, this.name, this.status, [this.message]);

  @override
  String toString() => '${status.name.padRight(7)} $section :: $name${message == null ? '' : ' -- $message'}';
}

/// Collects check outcomes, prints a summary and decides the process exit code.
///
/// Sections mirror the jetleaf_data annotation families (entity, id,
/// relationships, mongo, ...). A check that throws is recorded as failed with
/// the thrown object; a check that calls [skip] is recorded as skipped with a
/// reason and does not fail the run.
final class ParityReport {
  final List<CheckResult> _results = [];
  String _section = 'general';

  List<CheckResult> get results => List.unmodifiable(_results);

  int get passed => _results.where((result) => result.status == CheckStatus.passed).length;
  int get failed => _results.where((result) => result.status == CheckStatus.failed).length;
  int get skipped => _results.where((result) => result.status == CheckStatus.skipped).length;
  int get total => _results.length;

  /// Every failed result, for the final report.
  List<CheckResult> get failures =>
      [for (final result in _results) if (result.status == CheckStatus.failed) result];

  /// Every skipped result, for the final report.
  List<CheckResult> get skips =>
      [for (final result in _results) if (result.status == CheckStatus.skipped) result];

  /// Starts a new section.
  void section(String name) => _section = name;

  /// Runs [body] and records the outcome under [name].
  Future<void> check(String name, FutureOr<void> Function() body) async {
    try {
      await body();
      _results.add(CheckResult(_section, name, CheckStatus.passed));
    } on SkippedCheck catch (skipped) {
      _results.add(CheckResult(_section, name, CheckStatus.skipped, skipped.reason));
    } on Object catch (error, stackTrace) {
      _results.add(CheckResult(_section, name, CheckStatus.failed, '$error\n$stackTrace'));
    }
  }

  /// Records a skipped check with [reason].
  void skip(String name, String reason) =>
      _results.add(CheckResult(_section, name, CheckStatus.skipped, reason));

  /// Fails the current check with [message].
  Never fail(String message) => throw StateError(message);

  /// Skips the current check with [reason].
  Never skipCurrent(String reason) => throw SkippedCheck(reason);

  /// Prints the report.
  void printSummary({bool verbose = true}) {
    if (verbose) {
      for (final result in _results) {
        // ignore: avoid_print
        print(result);
      }
    }

    // ignore: avoid_print
    print('');
    // ignore: avoid_print
    print('==================== PARITY SUMMARY ====================');
    // ignore: avoid_print
    print('checks: $total   passed: $passed   failed: $failed   skipped: $skipped');

    final sections = <String, List<CheckResult>>{};
    for (final result in _results) {
      sections.putIfAbsent(result.section, () => []).add(result);
    }
    for (final entry in sections.entries) {
      final sectionPassed = entry.value.where((result) => result.status == CheckStatus.passed).length;
      final sectionFailed = entry.value.where((result) => result.status == CheckStatus.failed).length;
      final sectionSkipped = entry.value.where((result) => result.status == CheckStatus.skipped).length;
      // ignore: avoid_print
      print('  ${entry.key.padRight(24)} ${entry.value.length.toString().padLeft(3)} checks  '
          'ok=$sectionPassed fail=$sectionFailed skip=$sectionSkipped');
    }

    if (_results.any((result) => result.status == CheckStatus.skipped)) {
      // ignore: avoid_print
      print('');
      // ignore: avoid_print
      print('Skipped:');
      for (final result in skips) {
        // ignore: avoid_print
        print('  - ${result.section} :: ${result.name}: ${result.message}');
      }
    }

    if (failures.isEmpty) {
      // ignore: avoid_print
      print('');
      // ignore: avoid_print
      print('PARITY RESULT: PASS');
    } else {
      // ignore: avoid_print
      print('');
      // ignore: avoid_print
      print('PARITY RESULT: FAIL (${failures.length})');
      for (final result in failures) {
        // ignore: avoid_print
        print('  ✗ ${result.section} :: ${result.name}');
        // ignore: avoid_print
        print('    ${result.message}');
      }
    }
    // ignore: avoid_print
    print('========================================================');
  }

  /// Process exit code: 0 when every check passed or was skipped, 1 otherwise.
  int get exitCode => failed == 0 ? 0 : 1;
}

/// Thrown by [ParityReport.skipCurrent] to mark a check as skipped.
final class SkippedCheck implements Exception {
  final String reason;
  const SkippedCheck(this.reason);
  @override
  String toString() => 'SkippedCheck($reason)';
}

/// Minimal expectation helpers so the app has no test-package dependency.

/// Asserts [condition] is true.
void expectTrue(bool condition, [String message = 'expected condition to be true']) {
  if (!condition) throw StateError(message);
}

/// Asserts [actual] equals [expected] (by `==`).
void expectEquals(Object? actual, Object? expected, [String context = '']) {
  if (actual != expected) {
    throw StateError('$context expected <$expected> but was <$actual>');
  }
}

/// Asserts [actual] is structurally equal to [expected] (maps and lists
/// compared recursively).
void expectDeepEquals(Object? actual, Object? expected, [String context = '']) {
  if (!_deepEquals(actual, expected)) {
    throw StateError('$context expected <$expected> but was <$actual>');
  }
}

/// Asserts [value] is not null and returns it.
T expectNotNull<T>(T? value, [String context = '']) {
  if (value == null) throw StateError('$context expected a non-null value');
  return value;
}

/// Asserts [value] is null.
void expectNull(Object? value, [String context = '']) {
  if (value != null) throw StateError('$context expected null but was <$value>');
}

/// Asserts running [body] throws an [E].
Future<void> expectThrows<E extends Object>(FutureOr<void> Function() body, [String context = '']) async {
  try {
    await body();
  } on E {
    return;
  } on Object catch (error) {
    throw StateError('$context expected $E but threw ${error.runtimeType}: $error');
  }
  throw StateError('$context expected $E but nothing was thrown');
}

bool _deepEquals(Object? left, Object? right) {
  if (identical(left, right) || left == right) return true;
  if (left is Map && right is Map) {
    if (left.length != right.length) return false;
    for (final entry in left.entries) {
      if (!right.containsKey(entry.key) || !_deepEquals(entry.value, right[entry.key])) return false;
    }
    return true;
  }
  if (left is List && right is List) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (!_deepEquals(left[i], right[i])) return false;
    }
    return true;
  }
  return false;
}
