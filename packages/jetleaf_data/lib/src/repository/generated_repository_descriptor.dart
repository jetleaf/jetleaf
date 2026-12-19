import '../exception/data_access_exception.dart';

/// {@template jetleaf_generated_repository_descriptor}
/// Version guard shared by generated repository implementations.
///
/// Generated repositories are AOT artifacts. If the descriptor schema changes
/// and a stale `_jetleaf` file is loaded against a newer `jetleaf_data`, method
/// names, metadata or dispatch assumptions may no longer match. The generated
/// class embeds the descriptor version it was built with and validates it at
/// construction time, so the failure is an explicit exception instead of a
/// confusing missing method or cast error.
///
/// Regeneration (`jl build`) is the only fix; the check never falls back.
/// {@endtemplate}
abstract final class GeneratedRepositoryDescriptor {
  /// Version of the descriptor schema understood by this runtime.
  ///
  /// Bump it when the generated repository contract changes incompatibly, and
  /// update the generator's emitted literal in the same change.
  static const int CURRENT_VERSION = 1;

  /// Identifier of the generator that produces data repositories.
  static const String GENERATOR_NAME = 'jetleaf_data_proxy';

  /// Verifies that a generated descriptor with [version] can run here.
  ///
  /// Throws [RepositoryMetadataVersionException] when [version] differs from
  /// [CURRENT_VERSION].
  static void ensureCompatible(int version) {
    if (version != CURRENT_VERSION) {
      throw RepositoryMetadataVersionException(version, CURRENT_VERSION);
    }
  }
}

/// {@template jetleaf_repository_metadata_version_exception}
/// Thrown when a generated repository descriptor is incompatible with the
/// running `jetleaf_data` runtime.
///
/// The message names both versions and instructs the user to regenerate with
/// `jl build`.
/// {@endtemplate}
class RepositoryMetadataVersionException extends DataAccessException {
  /// Version embedded in the generated artifact.
  final int generatedVersion;

  /// Version expected by the runtime.
  final int runtimeVersion;

  /// {@macro jetleaf_repository_metadata_version_exception}
  RepositoryMetadataVersionException(this.generatedVersion, this.runtimeVersion)
      : super(
          'Generated repository metadata version $generatedVersion is not '
          'compatible with the running Jetleaf runtime ($runtimeVersion). '
          'Run `jl build` to regenerate the repository proxies.',
        );
}
