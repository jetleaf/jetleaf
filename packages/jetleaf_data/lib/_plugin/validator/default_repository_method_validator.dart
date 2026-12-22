import '../../src/exception/mapping_exception.dart';
import '../../src/mapping/entity_metadata.dart';
import '../../src/query/part_tree.dart';
import '../emitter/default_repository_source_emitter.dart';
import '../contract/repository_contract_model.dart';
import '../contract/repository_diagnostic.dart';
import '../contract/type_ref.dart';
import './repository_method_validator.dart';

/// {@template jetleaf_data_default_repository_method_validator}
/// Default [RepositoryMethodValidator] backed by the runtime `PartTree`.
///
/// For every derivable method it parses the name with the same parser the
/// application uses. Parse failures become [RepositoryDiagnosticCodes.INVALID_DERIVED_QUERY];
/// a predicate/parameter count mismatch becomes
/// [RepositoryDiagnosticCodes.DERIVED_QUERY_PARAMETER_MISMATCH].
///
/// Nested relationship paths are validated when the target entity is part of
/// the scanned project. Targets outside it cannot be resolved at build time;
/// the runtime metadata registry may still resolve them at runtime.
/// {@endtemplate}
final class DefaultRepositoryMethodValidator
    implements RepositoryMethodValidator {
  /// {@macro jetleaf_data_default_repository_method_validator}
  const DefaultRepositoryMethodValidator();

  /// Validates every derivable method of [model].
  @override
  List<RepositoryMethodValidation> validate({
    required RepositoryContractModel model,
    required EntityMetadata<dynamic> entityMetadata,
    required EntityMetadata<dynamic> Function(String name) metadataResolver,
  }) {
    final results = <RepositoryMethodValidation>[];
    final fragmentNames = <String>{
      for (final fragment in model.fragments)
        for (final method in fragment.methods) method.name,
    };

    for (final method in model.methods) {
      if (!_shouldValidate(method, fragmentNames)) continue;

      // A method backed by a @NamedQuery is a declared query even though it has
      // no @Query annotation; its name is not a derived-query grammar.
      if (entityMetadata.getNamedQuery('${entityMetadata.getSimpleName()}.${method.name}') != null ||
          entityMetadata.getNamedQuery(method.name) != null) {
        continue;
      }

      final diagnostics = <RepositoryDiagnostic>[];
      try {
        final tree = PartTree.parse(
          method.name,
          metadata: entityMetadata,
          metadataResolver: metadataResolver,
        );
        final expected = tree.getParameterCount();
        final actual = method.parameters
            .where((parameter) => !_isSpecialParameter(parameter.type))
            .length;

        if (expected != actual) {
          diagnostics.add(
            RepositoryDiagnostic(
              code: RepositoryDiagnosticCodes
                  .DERIVED_QUERY_PARAMETER_MISMATCH,
              severity: RepositoryDiagnosticSeverity.error,
              message: '${method.name} derives $expected parameter(s) but '
                  'declares $actual.',
            ),
          );
        }
      } on QueryDerivationException catch (error) {
        diagnostics.add(
          RepositoryDiagnostic(
            code: RepositoryDiagnosticCodes.INVALID_DERIVED_QUERY,
            severity: RepositoryDiagnosticSeverity.error,
            message: error.toString(),
          ),
        );
      }

      results.add(
        RepositoryMethodValidation(
          methodName: method.name,
          diagnostics: diagnostics,
        ),
      );
    }

    return results;
  }

  /// Whether [method] reaches the derived-query path in the generated code.
  ///
  /// Mirrors the emitter: declared queries, base members, fragment methods,
  /// static members and accessors/operators are not derived.
  bool _shouldValidate(RepositoryMethodModel method, Set<String> fragmentNames) {
    if (method.query.isDeclared) return false;
    if (method.query.isProcedure) return false;
    // Concrete members are inherited default methods, not derived queries.
    if (!method.isAbstract) return false;
    if (method.isStatic ||
        method.isGetter ||
        method.isSetter ||
        method.isOperator) {
      return false;
    }
    if (DefaultRepositorySourceEmitter.BASE_IMPLEMENTED_METHODS
        .contains(method.name)) {
      return false;
    }
    return !fragmentNames.contains(method.name);
  }

  /// Whether [type] is supplied by the executor rather than bound as a
  /// predicate value.
  bool _isSpecialParameter(TypeRef type) =>
      type.name == 'Pageable' || type.name == 'Sort';
}