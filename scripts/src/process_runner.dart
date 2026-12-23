import 'dart:io';

import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:meta/meta.dart';

/// The captured result of one external process invocation.
///
/// Both streams are captured as text so a failed publish can print exactly what
/// `dart pub` reported. [succeeded] is the only thing the orchestrator branches
/// on; the streams are kept for diagnostics.
@internal
class ProcessOutcome with EqualsAndHashCode {
  /// The process exit code. Zero means success.
  final int exitCode;

  /// Everything the process wrote to stdout.
  final String stdout;

  /// Everything the process wrote to stderr.
  final String stderr;

  /// Creates a captured process result.
  const ProcessOutcome({
    required this.exitCode,
    this.stdout = '',
    this.stderr = '',
  });

  /// Whether the process exited successfully.
  bool get succeeded => exitCode == 0;

  /// Stdout followed by stderr, trimmed, for error messages.
  String get combinedOutput {
    final buffer = StringBuffer();
    if (stdout.trim().isNotEmpty) buffer.writeln(stdout.trimRight());
    if (stderr.trim().isNotEmpty) buffer.writeln(stderr.trimRight());
    return buffer.toString().trimRight();
  }

  @override
  List<Object?> equalizedProperties() => [exitCode, stdout, stderr];
}

/// Runs an external command and captures its result.
///
/// The orchestrator depends on this interface rather than `Process.run` so tests
/// can record commands and script their outcomes.
@internal
abstract interface class ProcessRunner {
  /// Runs [executable] with [arguments] in [workingDirectory].
  ///
  /// ### Throws
  /// - [IllegalStateException] when the executable cannot be started.
  Future<ProcessOutcome> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  });
}

/// A [ProcessRunner] backed by `dart:io`'s [Process].
@internal
class SystemProcessRunner implements ProcessRunner {
  /// Creates a runner that starts real processes.
  const SystemProcessRunner();

  @override
  Future<ProcessOutcome> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
  }) async {
    try {
      final result = await Process.run(
        executable,
        arguments,
        workingDirectory: workingDirectory,
        runInShell: false,
      );
      return ProcessOutcome(
        exitCode: result.exitCode,
        stdout: '${result.stdout}',
        stderr: '${result.stderr}',
      );
    } on ProcessException catch (error) {
      throw IllegalStateException(
        'Failed to start "$executable ${arguments.join(' ')}"',
        cause: error,
      );
    }
  }
}
