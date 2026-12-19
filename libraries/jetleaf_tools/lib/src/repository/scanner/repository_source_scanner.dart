import 'dart:io';

/// {@template jetleaf_tools_repository_source_scanner}
/// Discovers the Dart source files that repository generation analyzes.
///
/// Discovery is a strategy so projects can adapt generation to their own
/// layout (extra generated directories, build outputs, vendored sources)
/// without changing the AOT writer. The writer asks the scanner for a list,
/// analyzes each file, and emits a repository for every valid contract.
///
/// ### Contract
/// Implementations must:
/// - return **absolute** file paths, because results are compared against
///   analyzer and reachability paths;
/// - return a **deterministic** order (normally sorted), so generated output
///   is reproducible;
/// - return only files meant to be treated as user input, never the
///   generator's own output;
/// - be read-only: scanning must not create or delete files.
///
/// I/O failures are the implementation's responsibility. The default scanner
/// lets directory-listing errors propagate, so a broken project fails loudly
/// instead of silently generating from a partial file set.
///
/// ### Example
/// ```dart
/// const scanner = DefaultRepositorySourceScanner();
/// final files = await scanner.scan(Directory('my_app/lib'));
/// // [ '/abs/my_app/lib/user_repository.dart', ... ]
/// ```
///
/// ### See also
/// - [DefaultRepositorySourceScanner] for the framework implementation.
/// - [isExcluded] on that class for the exclusion rules.
/// {@endtemplate}
abstract interface class RepositorySourceScanner {
  /// Lists the source files under [libDirectory].
  ///
  /// [libDirectory] is the project's `lib/` directory. Returns absolute paths
  /// in a deterministic order; the list may be empty when nothing qualifies.
  Future<List<String>> scan(Directory libDirectory);
}