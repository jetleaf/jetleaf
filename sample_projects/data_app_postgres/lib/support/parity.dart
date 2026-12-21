// sample_projects/data_app_postgres/lib/support/parity.dart

/// One checked symbol of the jetleaf_data surface.
final class ParityCheck {
  /// The area the symbol belongs to (annotations, repository, paging, ...).
  final String area;

  /// The symbol under test, usually an annotation or API name.
  final String symbol;

  /// Whether the check passed.
  final bool passed;

  /// Whether the check was deliberately not run.
  final bool skipped;

  /// Extra evidence: the asserted SQL fragment, mapped value, or failure.
  final String detail;

  const ParityCheck(this.area, this.symbol, this.passed, [this.detail = '']) : skipped = false;

  /// A check that was not run because the framework has no behavior for it.
  const ParityCheck.skipped(this.area, this.symbol, this.detail)
      : passed = false,
        skipped = true;

  @override
  String toString() =>
      '${skipped ? 'SKIP' : passed ? 'PASS' : 'FAIL'} [$area] $symbol${detail.isEmpty ? '' : ' :: $detail'}';
}

/// Collects parity checks and renders the closing summary.
///
/// Every check is isolated: a thrown error is recorded as a failure instead of
/// aborting the run, so one broken symbol never hides the rest of the surface.
final class ParityReport {
  ParityReport._();

  /// The process-wide report shared by the application and `main`.
  static final ParityReport instance = ParityReport._();

  /// Every check, in execution order.
  final List<ParityCheck> checks = [];

  /// Records a passing check.
  void pass(String area, String symbol, [String detail = '']) =>
      checks.add(ParityCheck(area, symbol, true, detail));

  /// Records a failing check.
  void fail(String area, String symbol, Object error) =>
      checks.add(ParityCheck(area, symbol, false, error.toString()));

  /// Records a check that was not run, with the reason.
  void skip(String area, String symbol, String reason) =>
      checks.add(ParityCheck.skipped(area, symbol, reason));

  /// Asserts [condition] for [symbol], recording a failure when false.
  void expect(String area, String symbol, bool condition, [String detail = '']) {
    if (condition) {
      pass(area, symbol, detail);
    } else {
      fail(area, symbol, detail.isEmpty ? 'assertion failed' : detail);
    }
  }

  /// Asserts that [actual] equals [expected] for [symbol].
  void expectEquals(String area, String symbol, Object? actual, Object? expected) =>
      expect(area, symbol, actual == expected, 'expected <$expected>, got <$actual>');

  /// Runs [body] as one check, catching and recording any error.
  Future<void> run(String area, String symbol, Future<void> Function() body) async {
    try {
      await body();
      pass(area, symbol);
    } catch (error) {
      fail(area, symbol, error);
    }
  }

  /// Whether at least one check failed.
  bool get failed => checks.any((check) => !check.passed && !check.skipped);

  /// Number of passing checks.
  int get passedCount => checks.where((check) => check.passed).length;

  /// Number of failing checks.
  int get failedCount => checks.where((check) => !check.passed && !check.skipped).length;

  /// Number of skipped checks.
  int get skippedCount => checks.where((check) => check.skipped).length;

  /// Distinct areas covered, in first-seen order.
  List<String> get areas {
    final seen = <String>[];
    for (final check in checks) {
      if (!seen.contains(check.area)) seen.add(check.area);
    }
    return seen;
  }

  /// Per-area (passed, total) counts.
  Map<String, (int, int)> get areaCounts => {
        for (final area in areas)
          area: (
            checks.where((check) => check.area == area && check.passed).length,
            checks.where((check) => check.area == area).length,
          ),
      };

  /// The human-readable parity summary printed by `main`.
  String summary() {
    final buffer = StringBuffer()
      ..writeln('')
      ..writeln('══════════════════════════════════════════════════════════════════')
      ..writeln(' jetleaf_data × PostgreSQL parity summary')
      ..writeln('══════════════════════════════════════════════════════════════════');
    for (final entry in areaCounts.entries) {
      final (passed, total) = entry.value;
      buffer.writeln('  ${entry.key.padRight(28)} $passed/$total');
    }
    buffer
      ..writeln('──────────────────────────────────────────────────────────────────')
      ..writeln('  TOTAL                        $passedCount/${checks.length}${skippedCount > 0 ? ' ($skippedCount skipped)' : ''}');
    if (failed) {
      buffer.writeln('  FAILURES:');
      for (final check in checks.where((check) => !check.passed && !check.skipped)) {
        buffer.writeln('    ✗ [${check.area}] ${check.symbol}');
        buffer.writeln('      ${check.detail}');
      }
    } else {
      buffer.writeln('  RESULT: all parity checks passed');
    }
    buffer.writeln('══════════════════════════════════════════════════════════════════');
    return buffer.toString();
  }
}
