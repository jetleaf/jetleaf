import 'dart:io';

import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:meta/meta.dart';

/// Temporarily adjusts the workspace `.pubignore` around a publish command.
///
/// `dart pub publish` reads the workspace root `.pubignore` even when it runs
/// inside a child package. The root `.pubignore` excludes `libraries/` and
/// `packages/` so those trees stay out of the root `jetleaf` archive, but that
/// also empties every child archive. [protect] gives subclasses a chance to
/// suspend that exclusion for the duration of one command and restore it
/// afterwards.
///
/// The template method keeps the restore in a `finally`, so a failed dry run or
/// publish cannot leave `.pubignore` modified.
@internal
abstract class PubIgnoreShield {
  /// Creates a shield.
  const PubIgnoreShield();

  /// Runs [action], with the ignore rules suspended for [packageDirectory].
  ///
  /// [packageDirectory] is relative to the workspace root; `.` means the root
  /// package, which keeps the original `.pubignore`.
  ///
  /// ### Throws
  /// Whatever [action] throws, after [resume] has restored the file.
  Future<T> protect<T>(
    String packageDirectory,
    Future<T> Function() action,
  ) async {
    final state = await suspend(packageDirectory);
    try {
      return await action();
    } finally {
      await resume(state);
    }
  }

  /// Applies the temporary change and returns whatever [resume] needs to undo
  /// it.
  @protected
  Future<Object?> suspend(String packageDirectory);

  /// Undoes a change made by [suspend].
  @protected
  Future<void> resume(Object? state);
}

/// A [PubIgnoreShield] that never touches the filesystem.
///
/// Used by tests and by callers that already control `.pubignore`.
@internal
class NoopPubIgnoreShield extends PubIgnoreShield {
  /// Creates a no-op shield.
  const NoopPubIgnoreShield();

  @override
  Future<Object?> suspend(String packageDirectory) async => null;

  @override
  Future<void> resume(Object? state) async {}
}

/// Strips the `libraries/` and `packages/` rules from the workspace root
/// `.pubignore` while a child package is being packaged.
@internal
class RootPubIgnoreShield extends PubIgnoreShield {
  /// Absolute path of the workspace root.
  final String rootDirectory;

  /// Creates a shield for the workspace at [rootDirectory].
  const RootPubIgnoreShield(this.rootDirectory);

  String get _pubignorePath => rootDirectory.endsWith('/')
      ? '${rootDirectory.substring(0, rootDirectory.length - 1)}/.pubignore'
      : '$rootDirectory/.pubignore';

  @override
  Future<Object?> suspend(String packageDirectory) async {
    if (packageDirectory == '.') return null;

    final file = File(_pubignorePath);
    try {
      if (!await file.exists()) return null;
      final original = await file.readAsString();
      final filtered = original
          .split('\n')
          .where((line) => line.trim() != 'libraries/' && line.trim() != 'packages/')
          .join('\n');
      if (filtered == original) return null;
      await file.writeAsString(filtered);
      return original;
    } on FileSystemException catch (error) {
      throw IllegalStateException(
        'Could not adjust the workspace .pubignore before publishing.',
        cause: error,
      );
    }
  }

  @override
  Future<void> resume(Object? state) async {
    if (state is! String) return;
    try {
      await File(_pubignorePath).writeAsString(state);
    } on FileSystemException catch (error) {
      throw IllegalStateException(
        'Could not restore the workspace .pubignore after publishing.',
        cause: error,
      );
    }
  }
}
