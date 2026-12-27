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

    results.addAll(_validateFragments(model));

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

  /// Validates the fragment composition of [model].
  ///
  /// Fragments are delegated to injected implementations, so the validator
  /// checks what delegation assumes:
  /// - a member is an ordinary method, getter or setter (operators cannot be
  ///   forwarded);
  /// - no member name is declared twice with different signatures, either by
  ///   two fragments or by a fragment and a repository query method.
  ///
  /// Inherited duplicates - the same signature reached through a fragment
  /// chain - are accepted, because one implementation satisfies both.
  ///
  /// ### Parameters
  /// - [model]: the resolved contract, including its fragments and methods.
  ///
  /// ### Returns
  /// One validation entry per fragment with diagnostics; empty when the
  /// composition is unambiguous.
  List<RepositoryMethodValidation> _validateFragments(RepositoryContractModel model) {
    final results = <RepositoryMethodValidation>[];
    final owners = <String, ({String fragment, RepositoryMethodModel method})>{};

    for (final fragment in model.fragments) {
      final diagnostics = <RepositoryDiagnostic>[];
      for (final method in fragment.methods) {
        if (method.isOperator) {
          diagnostics.add(
            RepositoryDiagnostic(
              code: RepositoryDiagnosticCodes.UNSUPPORTED_MEMBER_KIND,
              severity: RepositoryDiagnosticSeverity.error,
              message: 'Fragment member ${method.name} of '
                  '${fragment.contract.name} is an operator; only methods, '
                  'getters and setters can be delegated.',
            ),
          );
          continue;
        }

        final key = _memberKey(method);
        final existing = owners[key];
        if (existing == null) {
          owners[key] = (fragment: fragment.contract.name, method: method);
          continue;
        }
        if (_signature(existing.method) == _signature(method)) continue;

        diagnostics.add(
          RepositoryDiagnostic(
            code: RepositoryDiagnosticCodes.FRAGMENT_METHOD_CONFLICT,
            severity: RepositoryDiagnosticSeverity.error,
            message: 'Fragment method ${method.name} is declared with '
                'different signatures by ${existing.fragment} and '
                '${fragment.contract.name}; delegation would be ambiguous.',
          ),
        );
      }

      if (diagnostics.isNotEmpty) {
        results.add(
          RepositoryMethodValidation(
            methodName: fragment.contract.name,
            diagnostics: diagnostics,
          ),
        );
      }
    }

    return results;
  }

  /// Stable signature of [method], matching the resolver and emitter.
  String _signature(RepositoryMethodModel method) => [
        method.name,
        method.returnType.displayName,
        for (final parameter in method.parameters)
          '${parameter.isNamed ? 'named ' : ''}${parameter.type.displayName}',
      ].join('|');

  /// Distinguishes a getter from a setter with the same property name.
  String _memberKey(RepositoryMethodModel method) {
    if (method.isGetter) return 'get:${method.name}';
    if (method.isSetter) return 'set:${method.name}';
    return 'method:${method.name}';
  }

  /// Whether [type] is supplied by the executor rather than bound as a
  /// predicate value.
  ///
  /// `Pageable` and `Sort` shape the query, and `Class` selects a dynamic
  /// projection at runtime; none of them is a predicate parameter, so they
  /// are excluded from the derived-query arity check.
  bool _isSpecialParameter(TypeRef type) =>
      type.name == 'Pageable' || type.name == 'Sort' || type.name == 'Class';
}