import 'package:jetleaf_core/lang.dart' show IllegalStateException;

/// One recorded verification outcome.
final class CheckResult {
  /// Group the check belongs to.
  final String group;

  /// Short name of the check.
  final String name;

  /// Whether the check passed.
  final bool passed;

  /// Failure detail, or an optional note for a pass.
  final String? detail;

  /// Creates a result.
  const CheckResult({
    required this.group,
    required this.name,
    required this.passed,
    this.detail,
  });

  @override
  String toString() {
    final status = passed ? 'PASS' : 'FAIL';
    final suffix = detail == null || detail!.isEmpty ? '' : ' - $detail';
    return '$status  $group :: $name$suffix';
  }
}

/// Collected outcomes of a verification run.
final class CheckReport {
  final List<CheckResult> _results = [];

  /// Records a passing check.
  void pass(String group, String name, [String? detail]) =>
      _results.add(CheckResult(group: group, name: name, passed: true, detail: detail));

  /// Records a failing check.
  void fail(String group, String name, String detail) =>
      _results.add(CheckResult(group: group, name: name, passed: false, detail: detail));

  /// Every result in execution order.
  List<CheckResult> obtainResults() => List.unmodifiable(_results);

  /// Number of passing checks.
  int obtainPassedCount() => _results.where((result) => result.passed).length;

  /// Number of failing checks.
  int obtainFailedCount() => _results.where((result) => !result.passed).length;

  /// Whether every recorded check passed.
  bool hasPassed() => _results.every((result) => result.passed);

  /// Renders a PASS/FAIL table.
  String render() {
    final buffer = StringBuffer()
      ..writeln('================ WEB SECURITY APP REPORT ================')
      ..writeln('Passed: ${obtainPassedCount()}  Failed: ${obtainFailedCount()}  Total: ${_results.length}');
    for (final result in _results) {
      buffer.writeln(result);
    }
    buffer
      ..writeln('---------------------------------------------------------')
      ..writeln(hasPassed() ? 'RESULT: PASS' : 'RESULT: FAIL')
      ..writeln('=========================================================');
    return buffer.toString();
  }
}

/// Runs checks and records their outcome instead of letting one failure abort
/// the whole run.
final class CheckRunner {
  final CheckReport _report = CheckReport();

  /// The report accumulated so far.
  CheckReport obtainReport() => _report;

  /// Runs [body] and records PASS or FAIL.
  Future<void> check(String group, String name, Future<void> Function() body) async {
    try {
      await body();
      _report.pass(group, name);
    } catch (error) {
      _report.fail(group, name, error.toString());
    }
  }

  /// Synchronous variant of [check].
  void checkSync(String group, String name, void Function() body) {
    try {
      body();
      _report.pass(group, name);
    } catch (error) {
      _report.fail(group, name, error.toString());
    }
  }

  /// Throws when [condition] is false.
  void expect(bool condition, String message) {
    if (!condition) {
      throw IllegalStateException(message);
    }
  }

  /// Throws when [actual] differs from [expected].
  void equals(Object? actual, Object? expected, String label) {
    if (actual != expected) {
      throw IllegalStateException('$label: expected <$expected>, got <$actual>');
    }
  }
}
