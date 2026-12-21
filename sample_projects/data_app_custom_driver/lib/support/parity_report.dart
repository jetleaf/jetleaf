// sample_projects/data_app_custom_driver/lib/support/parity_report.dart

/// Collects assertion results across the app and prints a parity summary.
///
/// Every check records one line; a failing check never aborts the run, so one
/// execution reports all gaps at once. [finish] prints the summary and sets
/// [hasFailures], which `main` turns into a non-zero exit code.
final class ParityReport {
  /// The most recently created report, so `main` can read the outcome after
  /// the container has shut down.
  static ParityReport? last;

  ParityReport() {
    last = this;
  }

  final List<_Check> _checks = [];
  final List<_Section> _sections = [];
  final List<String> _gaps = [];
  String _current = 'general';

  void section(String name) {
    _current = name;
    _sections.add(_Section(name));
  }

  void expect(bool condition, String description, {Object? actual, Object? expected}) {
    _checks.add(_Check(
      section: _current,
      description: description,
      passed: condition,
      actual: actual,
      expected: expected,
    ));
  }

  void expectEqual(Object? actual, Object? expected, String description) {
    final passed = _deepEquals(actual, expected);
    expect(passed, description, actual: actual, expected: expected);
  }

  /// Records a documented parity gap: printed in the summary but not counted
  /// as a failure. Use it for framework features the app proves are missing,
  /// and mirror the entry in PARITY.md.
  void gap(String description, {Object? observed}) {
    _gaps.add(observed == null ? description : '$description (observed: $observed)');
  }

  bool get hasFailures => _checks.any((check) => !check.passed);

  int get passed => _checks.where((check) => check.passed).length;

  int get failed => _checks.where((check) => !check.passed).length;

  void finish() {
    for (final section in _sections) {
      final checks = _checks.where((check) => check.section == section.name).toList();
      if (checks.isEmpty) continue;
      final ok = checks.where((check) => check.passed).length;
      print('[${section.name}] $ok/${checks.length} checks passed');
      for (final check in checks.where((check) => !check.passed)) {
        print('  FAIL ${check.description}');
        if (check.expected != null || check.actual != null) {
          print('       expected: ${check.expected}');
          print('       actual:   ${check.actual}');
        }
      }
    }
    print('');
    print('PARITY SUMMARY: $passed passed, $failed failed, ${_checks.length} total');
    if (_gaps.isNotEmpty) {
      print('KNOWN GAPS: ${_gaps.length}');
      for (final gap in _gaps) {
        print('  GAP $gap');
      }
    }
    print(hasFailures ? 'RESULT: FAIL' : 'RESULT: OK');
  }

  static bool _deepEquals(Object? a, Object? b) {
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}

final class _Check {
  final String section;
  final String description;
  final bool passed;
  final Object? actual;
  final Object? expected;

  const _Check({
    required this.section,
    required this.description,
    required this.passed,
    this.actual,
    this.expected,
  });
}

final class _Section {
  final String name;

  const _Section(this.name);
}
