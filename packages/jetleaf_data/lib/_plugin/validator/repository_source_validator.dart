import 'dart:io';

import '../contract/repository_diagnostic.dart';

/// {@template jetleaf_data_repository_source_validation}
/// Validation outcome for one generated source file.
///
/// Produced by a [RepositorySourceValidator] after the file was written. A
/// validation with [hasErrors] must cause the writer to delete the file and
/// drop it from the manifest; warnings are reported but keep the file.
/// {@endtemplate}
final class RepositorySourceValidation {
  /// Absolute path of the validated file.
  final String sourcePath;

  /// Diagnostics collected for the file.
  final List<RepositoryDiagnostic> diagnostics;

  /// {@macro jetleaf_data_repository_source_validation}
  const RepositorySourceValidation({
    required this.sourcePath,
    this.diagnostics = const [],
  });

  /// Whether any diagnostic has error severity.
  bool get hasErrors => diagnostics.any((diagnostic) => diagnostic.severity == RepositoryDiagnosticSeverity.error);
}

/// {@template jetleaf_data_repository_source_validator}
/// Validates generated repository sources before they are kept.
///
/// The writer generates source, writes it, and then asks a validator whether
/// each file is acceptable. Invalid files are deleted and removed from the
/// manifest, so a build never leaves behind code it cannot vouch for.
///
/// Two levels are available:
/// - syntax validation (parse only), which is cheap and needs no package
///   configuration;
/// - resolved analyzer validation, which also catches type errors but
///   requires the generated file to be resolvable in the project.
///
/// Implementations must be read-only with respect to the sources: the writer
/// owns deletion.
/// {@endtemplate}
abstract interface class RepositorySourceValidator {
  /// Validates [sourcePaths] in [projectRoot].
  ///
  /// Returns one entry per input path, in the same order. Diagnostics carry
  /// [RepositoryDiagnosticCodes.GENERATED_SOURCE_INVALID] and the underlying
  /// tool message.
  Future<List<RepositorySourceValidation>> validate({
    required Directory projectRoot,
    required List<String> sourcePaths,
  });
}