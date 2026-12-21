// sample_projects/data_app_mysql/lib/support/parity.dart
//
// A tiny assertion harness. Every check names the jetleaf_data symbols it
// covers, so the app can print a coverage summary at the end.

import 'dart:async';

/// Thrown when a parity assertion fails.
final class ParityFailure implements Exception {
  final String message;
  const ParityFailure(this.message);

  @override
  String toString() => 'ParityFailure: $message';
}

final class CheckResult {
  final String group;
  final String label;
  final List<String> covers;
  final Object? error;

  const CheckResult(this.group, this.label, this.covers, [this.error]);

  bool get passed => error == null;
}

/// Runs named checks, collects failures and prints a summary.
final class Parity {
  final List<CheckResult> results = [];
  final Set<String> covered = {};
  String _group = 'general';

  void group(String name) {
    _group = name;
    print('\n── $name ──────────────────────────────────────────────');
  }

  String get currentGroup => _group;

  List<CheckResult> get failures => [for (final r in results) if (!r.passed) r];

  int get passedCount => results.where((r) => r.passed).length;

  int get failedCount => failures.length;

  bool get success => failedCount == 0;

  Future<void> check(
    String label,
    FutureOr<void> Function() body, {
    List<String> covers = const [],
  }) async {
    try {
      await body();
      results.add(CheckResult(_group, label, covers));
      covered.addAll(covers);
      print('  ✓ $label');
    } catch (error, stackTrace) {
      results.add(CheckResult(_group, label, covers, error));
      print('  ✗ $label\n      $error');
      final firstFrames = stackTrace.toString().split('\n').take(4).join('\n      ');
      print('      $firstFrames');
    }
  }

  // -- assertions -------------------------------------------------------------

  void that(bool condition, String message) {
    if (!condition) throw ParityFailure(message);
  }

  void equal(Object? actual, Object? expected, [String? message]) {
    if (_deepEquals(actual, expected)) return;
    throw ParityFailure(
      '${message ?? 'values differ'}: expected <$expected>, got <$actual>',
    );
  }

  bool _deepEquals(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Set && b is Set) return _deepEquals(a.toList(), b.toList());
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
      }
      return true;
    }
    return a == b;
  }

  void notEqual(Object? actual, Object? unexpected, [String? message]) {
    if (actual == unexpected) {
      throw ParityFailure('${message ?? 'values should differ'}: both <$actual>');
    }
  }

  void contains(String haystack, String needle, [String? message]) {
    if (!haystack.contains(needle)) {
      throw ParityFailure(
        '${message ?? 'missing substring'}: "$needle" not in "$haystack"',
      );
    }
  }

  void notContains(String haystack, String needle, [String? message]) {
    if (haystack.contains(needle)) {
      throw ParityFailure(
        '${message ?? 'unexpected substring'}: "$needle" found in "$haystack"',
      );
    }
  }

  void matches(String text, Pattern pattern, [String? message]) {
    if (!RegExp(pattern is RegExp ? pattern.pattern : pattern.toString(),
            caseSensitive: false, dotAll: true)
        .hasMatch(text)) {
      throw ParityFailure('${message ?? 'no match'}: $pattern against "$text"');
    }
  }

  void isTrue(bool? value, [String? message]) {
    if (value != true) throw ParityFailure(message ?? 'expected true, got $value');
  }

  void isFalse(bool? value, [String? message]) {
    if (value != false) throw ParityFailure(message ?? 'expected false, got $value');
  }

  void isNull(Object? value, [String? message]) {
    if (value != null) throw ParityFailure(message ?? 'expected null, got <$value>');
  }

  void isNotNull(Object? value, [String? message]) {
    if (value == null) throw ParityFailure(message ?? 'expected a value, got null');
  }

  Future<void> throwsA<T>(FutureOr<void> Function() body, {String? message}) async {
    try {
      await body();
    } catch (error) {
      if (error is T) return;
      throw ParityFailure('${message ?? 'wrong exception'}: expected $T, got ${error.runtimeType} ($error)');
    }
    throw ParityFailure('${message ?? 'no exception'}: expected $T');
  }

  // -- summary ----------------------------------------------------------------

  void printSummary({Duration? elapsed}) {
    final groups = <String, List<CheckResult>>{};
    for (final result in results) {
      groups.putIfAbsent(result.group, () => []).add(result);
    }

    print('\n════════════════════ PARITY SUMMARY ════════════════════');
    for (final entry in groups.entries) {
      final groupResults = entry.value;
      final passed = groupResults.where((r) => r.passed).length;
      final failed = groupResults.length - passed;
      final mark = failed == 0 ? '✓' : '✗';
      print('  $mark ${entry.key.padRight(34)} $passed passed, $failed failed');
    }

    print('  ${'─' * 56}');
    print('  checks      : ${results.length}');
    print('  passed      : $passedCount');
    print('  failed      : $failedCount');
    print('  symbols     : ${covered.length} jetleaf_data symbols covered');

    if (elapsed != null) {
      print('  elapsed     : ${elapsed.inMilliseconds}ms');
    }

    if (failures.isNotEmpty) {
      print('\n  FAILURES:');
      for (final failure in failures) {
        print('   - [${failure.group}] ${failure.label}: ${failure.error}');
      }
    }

    print('  RESULT      : ${success ? 'PASS' : 'FAIL'}');
    print('════════════════════════════════════════════════════════');
  }
}
