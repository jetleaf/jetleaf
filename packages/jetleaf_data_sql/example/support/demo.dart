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

/// {@template example_demo_body}
/// A synchronous unit of work shown by the example runner.
///
/// Each demo is self-contained: it prints its own labelled output and either
/// returns normally or throws. The runner catches anything thrown so one
/// failing demo does not hide the others, and turns the failure into a
/// non-zero exit code.
/// {@endtemplate}
typedef DemoBody = void Function();

/// {@template example_demo}
/// One named demonstration in the example application.
///
/// A demo couples the [title] shown in the summary, a one-line [summary] of
/// what it teaches, and the [run] callback that produces the output.
///
/// ### Example
/// ```dart
/// final demo = Demo(
///   title: 'Entity metadata',
///   summary: 'Describe the sample User mapping.',
///   run: runMetadataDemo,
/// );
/// ```
///
/// ### See Also
/// - [runDemos]
/// {@endtemplate}
final class Demo {
  /// {@template example_demo_title}
  /// Short name of the demonstration, used in the section header and the
  /// final pass/fail summary.
  /// {@endtemplate}
  final String title;

  /// {@template example_demo_summary}
  /// One sentence describing what the demonstration shows.
  /// {@endtemplate}
  final String summary;

  /// {@template example_demo_run}
  /// The callback that prints the demonstration output.
  ///
  /// It is invoked once by [runDemos]; any error it throws is reported as a
  /// failure for this demo only.
  /// {@endtemplate}
  final DemoBody run;

  /// {@macro example_demo}
  const Demo({required this.title, required this.summary, required this.run});
}

/// {@template example_run_demos}
/// Runs every [demo] in order and prints a pass/fail summary.
///
/// The output is grouped by demo: a header with its title and summary, the
/// demo's own output, and a closing status line. A demo that throws is caught
/// and reported without stopping the remaining demos, so a single run shows
/// the state of the whole example.
///
/// ### Parameters
/// - [demos]: the demonstrations to run, in display order.
///
/// ### Returns
/// `0` when every demo succeeded, `1` when at least one failed. The entrypoint
/// assigns it to `exitCode`.
///
/// ### See Also
/// - [Demo]
/// {@endtemplate}
int runDemos(List<Demo> demos) {
  final stopwatch = Stopwatch()..start();
  _printBanner('Jetleaf Data SQL - offline dialect example');

  final failures = <String>[];
  for (var index = 0; index < demos.length; index++) {
    final demo = demos[index];
    _printSection(index + 1, demos.length, demo.title, demo.summary);
    try {
      demo.run();
      _printStatus('PASS', demo.title);
    } on Object catch (error) {
      failures.add(demo.title);
      _printStatus('FAIL', demo.title);
      printBlock('$error');
    }
  }

  stopwatch.stop();
  _printSummary(demos.length, failures, stopwatch.elapsedMilliseconds);
  return failures.isEmpty ? 0 : 1;
}

/// {@template example_print_block}
/// Prints [text] indented as a code or SQL block.
///
/// Every line gets the same [indent] prefix, which keeps multi-line SQL
/// statements readable and visually distinct from prose.
///
/// ### Parameters
/// - [text]: the block to print; embedded newlines start a new indented line.
/// - [indent]: the prefix applied to every line, two spaces by default.
/// {@endtemplate}
void printBlock(String text, {String indent = '  '}) {
  for (final line in text.split('\n')) {
    print('$indent$line');
  }
}

/// {@template example_print_label}
/// Prints a short caption above a block of example output.
///
/// ### Parameters
/// - [text]: the caption, for example `SELECT criteria`.
/// {@endtemplate}
void printLabel(String text) => print('  $text');

/// {@template example_print_note}
/// Prints an explanatory note wrapped in the example's note marker.
///
/// Notes carry context that the output alone cannot show, such as why a type
/// renders differently on one engine.
///
/// ### Parameters
/// - [text]: the note to print.
/// {@endtemplate}
void printNote(String text) => print('  note: $text');

void _printBanner(String title) {
  print('');
  print('================================================================');
  print(' $title');
  print('================================================================');
}

void _printSection(int index, int total, String title, String summary) {
  print('');
  print('----------------------------------------------------------------');
  print(' [$index/$total] $title');
  print(' $summary');
  print('----------------------------------------------------------------');
}

void _printStatus(String status, String title) {
  print('');
  print('  [$status] $title');
}

void _printSummary(int total, List<String> failures, int elapsedMs) {
  print('');
  print('================================================================');
  if (failures.isEmpty) {
    print(' Summary: $total demos passed in ${elapsedMs}ms');
  } else {
    print(
      ' Summary: ${total - failures.length}/$total demos passed in ${elapsedMs}ms',
    );
    print(' Failed: ${failures.join(', ')}');
  }
  print('================================================================');
  print('');
}
