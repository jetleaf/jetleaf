import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../repository_contract_model.dart';
import '../repository_diagnostic.dart';

/// {@template jetleaf_tools_repository_method_validation}
/// Validation outcome for one repository method.
///
/// A result with [hasErrors] blocks generation of the whole contract: the
/// writer logs the diagnostics and writes no implementation.
/// {@endtemplate}
final class RepositoryMethodValidation with EqualsAndHashCode {
  /// Name of the validated method.
  final String methodName;

  /// Diagnostics collected for the method.
  final List<RepositoryDiagnostic> diagnostics;

  /// {@macro jetleaf_tools_repository_method_validation}
  const RepositoryMethodValidation({
    required this.methodName,
    this.diagnostics = const [],
  });

  /// Whether any diagnostic has error severity.
  bool get hasErrors => diagnostics.any(
        (diagnostic) =>
            diagnostic.severity == RepositoryDiagnosticSeverity.error,
      );

  /// {@macro jetleaf_tools_repository_method_validation}
  @override
  List<Object?> equalizedProperties() => [methodName, diagnostics];
}

/// {@template jetleaf_tools_repository_method_validator}
/// Validates derived repository query methods against an entity metadata model.
///
/// The validator reuses the runtime `PartTree` parser, so build-time acceptance
/// matches runtime acceptance. It only checks methods the generated
/// implementation will actually derive: declared `@Query` methods, fragment
/// methods, base CRUD members and non-method members are skipped.
/// {@endtemplate}
abstract interface class RepositoryMethodValidator {
  /// Validates the derivable methods of [model].
  ///
  /// [entityMetadata] describes the repository's entity and
  /// [metadataResolver] resolves nested relationship targets by entity name.
  /// Returns one entry per validated method; entries without diagnostics mean
  /// the method is valid.
  List<RepositoryMethodValidation> validate({
    required RepositoryContractModel model,
    required EntityMetadata<dynamic> entityMetadata,
    required EntityMetadata<dynamic> Function(String name) metadataResolver,
  });
}
