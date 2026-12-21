import '../exception/data_access_exception.dart';

/// {@template jetleaf_generated_repository_descriptor}
/// Version guard shared by generated repository implementations.
///
/// Generated repositories are AOT artifacts: `jl build` writes them into
/// `lib/_jetleaf/`, and they run against whichever `jetleaf_data` version the
/// application links. If the descriptor schema changes and a stale generated
/// file is loaded against a newer runtime, method names, metadata or dispatch
/// assumptions may no longer match.
///
/// The generated class embeds the descriptor version it was built with and
/// validates it at construction time through [ensureCompatible]. The result is
/// an explicit [RepositoryMetadataVersionException] instead of a confusing
/// missing method or cast error.
///
/// ### Contract and invariants
/// - Versions are compared for exact equality; there is no range and no
///   fallback.
/// - The generator and the runtime must agree on [CURRENT_VERSION].
/// - Regeneration with `jl build` is the only fix.
///
/// It is an `abstract final` class: a namespace of constants and one static
/// check, never instantiated or extended.
/// {@endtemplate}
abstract final class GeneratedRepositoryDescriptor {
  /// {@template jetleaf_generated_repository_descriptor_current_version}
  /// Version of the descriptor schema understood by this runtime.
  ///
  /// The generator writes this literal into each generated repository, which
  /// passes it to [ensureCompatible] at construction. Bump it when the
  /// generated repository contract changes incompatibly, and update the
  /// generator's emitted literal in the same change - a mismatch between the
  /// two makes every generated repository fail at startup.
  /// {@endtemplate}
  static const int CURRENT_VERSION = 1;

  /// {@template jetleaf_generated_repository_descriptor_generator_name}
  /// Identifier of the generator that produces data repositories.
  ///
  /// It names the artifact family (`jetleaf_data_proxy`) so tooling and error
  /// reporting can tell which generator produced a descriptor.
  /// {@endtemplate}
  static const String GENERATOR_NAME = 'jetleaf_data_proxy';

  /// {@template jetleaf_generated_repository_descriptor_ensure_compatible}
  /// Verifies that a generated descriptor with [version] can run here.
  ///
  /// ### Parameters
  /// - [version]: the descriptor version embedded in the generated artifact.
  ///
  /// ### Throws
  /// [RepositoryMetadataVersionException] when [version] differs from
  /// [CURRENT_VERSION].
  ///
  /// ### Behavior
  /// The check is exact equality. It never falls back to a best-effort mode,
  /// because a version skew means the generated dispatch may be unsound.
  /// {@endtemplate}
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
/// It is a [DataAccessException], so it is caught by the same handlers as
/// other persistence failures. The message names both versions and instructs
/// the user to regenerate with `jl build`.
/// {@endtemplate}
class RepositoryMetadataVersionException extends DataAccessException {
  /// {@template jetleaf_repository_metadata_version_exception_generated_version}
  /// Version embedded in the generated artifact.
  ///
  /// It is the value the generator wrote when the repository was built.
  /// {@endtemplate}
  final int generatedVersion;

  /// {@template jetleaf_repository_metadata_version_exception_runtime_version}
  /// Version expected by the runtime.
  ///
  /// It is [GeneratedRepositoryDescriptor.CURRENT_VERSION] at the time the
  /// check ran.
  /// {@endtemplate}
  final int runtimeVersion;

  /// {@template jetleaf_repository_metadata_version_exception_constructor}
  /// Creates the exception for a version mismatch.
  ///
  /// ### Parameters
  /// - [generatedVersion]: the version in the generated artifact.
  /// - [runtimeVersion]: the version the runtime expects.
  ///
  /// {@macro jetleaf_repository_metadata_version_exception}
  /// {@endtemplate}
  RepositoryMetadataVersionException(this.generatedVersion, this.runtimeVersion) : super(
    'Generated repository metadata version $generatedVersion is not '
    'compatible with the running Jetleaf runtime ($runtimeVersion). '
    'Run `jl build` to regenerate the repository proxies.',
  );
}