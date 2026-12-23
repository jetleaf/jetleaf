import 'dart:io';

import 'package:meta/meta.dart';

/// The terminal surface the publish orchestrator writes to and reads from.
///
/// Injecting it keeps the orchestrator testable: a fake can capture every line
/// and feed scripted answers to [ask].
@internal
abstract interface class PublishConsole {
  /// Writes a normal progress or summary line.
  void info(String message);

  /// Writes a warning line, typically to stderr.
  void warn(String message);

  /// Shows [prompt] and returns the user's answer, or an empty string at EOF.
  Future<String> ask(String prompt);
}

/// A [PublishConsole] backed by the real stdin/stdout/stderr.
@internal
class SystemPublishConsole implements PublishConsole {
  /// Creates a console over the process streams.
  const SystemPublishConsole();

  @override
  void info(String message) => stdout.writeln(message);

  @override
  void warn(String message) => stderr.writeln(message);

  @override
  Future<String> ask(String prompt) async {
    stdout.write(prompt);
    return stdin.readLineSync() ?? '';
  }
}
