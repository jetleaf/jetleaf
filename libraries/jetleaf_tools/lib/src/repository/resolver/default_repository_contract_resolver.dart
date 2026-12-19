import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:jetleaf_core/extensions.dart';
import 'package:jetleaf_core/lang.dart';

import '../repository_contract_model.dart';
import '../repository_diagnostic.dart';
import '../symbol_id.dart';
import '../type_ref.dart';
import 'repository_contract_resolver.dart';

/// {@template jetleaf_tools_default_repository_contract_resolver}
/// Default analyzer-backed implementation of [RepositoryContractResolver].
///
/// Resolution works on the analyzer element model: the declaration's
/// `allSupertypes` are already instantiated with substituted type arguments,
/// so no manual generic substitution across `extends`/`implements`/`with` is
/// needed.
///
/// ### Algorithm
/// | Step | What happens | Failure |
/// | --- | --- | --- |
/// | 1 | Match every supertype against [ContractRoot]s | `JDR001` |
/// | 2 | Validate declaration shape (abstract, extendable/implementable) | `JDR006` |
/// | 3 | Choose the most specific root; its arguments are canonical | `JDR001` |
/// | 4 | Unify entity and identifier across all roots | `JDR002` / `JDR003` |
/// | 5 | Reject non-concrete type arguments | `JDR004` / `JDR005` |
/// | 6 | Assemble the model | — |
///
/// ### What a valid model contains
/// - contract identity and normalized pod name;
/// - entity and identifier [TypeRef]s;
/// - the most specific [RepositoryBaseKind] and every matched root;
/// - declaration modifiers and whether a no-argument constructor exists;
/// - effective interface methods with their query metadata.
///
/// ### Typical edge cases
/// - **No repository root** → only `JDR001`; shape errors are not reported.
/// - **Several roots agree** (e.g. `BaseRepo<Account, String>` and
///   `JetleafRepository<Account, String>`) → one model.
/// - **Several roots disagree** → `JDR002`/`JDR003` with both paths in notes.
/// - **Raw or generic root** (`Repository`, or `T` unresolved) →
///   `JDR004`/`JDR005`, because queries would silently return `null`.
/// - **Nullable entity or id** → `JDR004`/`JDR005`.
/// - **`final`/`sealed` contract** → `JDR006`; no implementation can exist
///   outside the library.
///
/// The resolver is pure: it performs no I/O and returns either a complete
/// model or diagnostics, never both an invalid model and errors.
/// {@endtemplate}
final class DefaultRepositoryContractResolver implements RepositoryContractResolver {
  /// {@macro jetleaf_tools_default_repository_contract_resolver}
  const DefaultRepositoryContractResolver();

  /// Resolves [element] into a complete contract model or diagnostics.
  ///
  /// [typeSystem] is used for subtype-based equivalence, [roots] selects the
  /// contracts that count as repository roots, and [location] is attached to
  /// every diagnostic.
  ///
  /// ### Example
  /// ```dart
  /// const resolver = DefaultRepositoryContractResolver();
  /// final resolution = resolver.resolve(
  ///   classElement,
  ///   typeSystem: resolvedUnit.typeSystem,
  /// );
  /// if (resolution.isValid) {
  ///   print(resolution.model!.entityType.displayName);
  /// }
  /// ```
  ///
  /// Returns a [RepositoryContractResolution] whose model is non-null only
  /// when no error was recorded. A declaration that merely fails to be a
  /// repository yields only `JDR001`, so unrelated abstract classes do not
  /// produce shape noise.
  @override
  RepositoryContractResolution resolve(ClassElement element, {
    required TypeSystem typeSystem,
    List<ContractRoot> roots = RepositoryContractRoots.ALL,
    SourceLocation? location,
  }) {
    final diagnostics = <RepositoryDiagnostic>[];

    // Adds an error diagnostic with the shared location and optional notes.
    void report(String code, String message, {
      RepositoryDiagnosticSeverity severity = RepositoryDiagnosticSeverity.error,
      List<String> notes = const [],
    }) {
      diagnostics.add(
        RepositoryDiagnostic(
          code: code,
          severity: severity,
          message: message,
          location: location,
          notes: notes,
        ),
      );
    }

    final displayName = element.name ?? '<anonymous>';

    // The analyzer has already instantiated every supertype, so no manual
    // substitution is needed here. Collect every path to a known root.
    final matchedRoots = <InterfaceType>[];
    for (final supertype in element.allSupertypes) {
      if (roots.any((root) => root.matches(supertype.element))) {
        matchedRoots.add(supertype);
      }
    }

    if (matchedRoots.isEmpty) {
      report(
        RepositoryDiagnosticCodes.NOT_A_REPOSITORY_CONTRACT,
        '$displayName does not inherit a Jetleaf repository contract '
        '(${roots.map((root) => root.name).join(', ')}).',
      );
      return RepositoryContractResolution(diagnostics: diagnostics);
    }

    // Shape checks only apply to actual repository contracts. Reporting them
    // for every abstract class in the project would flood the build with
    // irrelevant diagnostics.
    //
    // A generated implementation needs an abstract contract. A concrete
    // repository is already handled by the hand-written repository path.
    if (!element.isAbstract) {
      report(
        RepositoryDiagnosticCodes.ILLEGAL_DECLARATION_SHAPE,
        '$displayName is concrete. Concrete repositories use the existing '
        'hand-written repository path; only abstract contracts are generated.',
      );
    }

    // final and sealed classes cannot be extended or implemented outside
    // their library, so no implementation could be generated.
    if (!element.isExtendableOutside && !element.isImplementableOutside) {
      report(
        RepositoryDiagnosticCodes.ILLEGAL_DECLARATION_SHAPE,
        '$displayName cannot be extended or implemented outside its library '
        '(final or sealed class), so no implementation can be generated.',
      );
    }

    // The most specific root carries the canonical type arguments: for
    // example JetleafRepository is more specific than Repository.
    final primary = _mostSpecific(matchedRoots, typeSystem);
    if (primary.typeArguments.length < 2) {
      report(
        RepositoryDiagnosticCodes.NOT_A_REPOSITORY_CONTRACT,
        '$displayName inherits ${primary.getDisplayString()} without both '
        'entity and identifier type arguments.',
      );
      return RepositoryContractResolution(diagnostics: diagnostics);
    }

    final entity = primary.typeArguments[0];
    final id = primary.typeArguments[1];

    // Every other path must agree with the primary. Using the type system
    // instead of string comparison keeps aliases and equivalent types valid,
    // while nullability differences still fail.
    for (final other in matchedRoots) {
      if (identical(other, primary) || other.typeArguments.length < 2) {
        continue;
      }
      if (!_equivalent(entity, other.typeArguments[0], typeSystem)) {
        report(
          RepositoryDiagnosticCodes.CONFLICTING_ENTITY_TYPE,
          '$displayName inherits repository roots with different entity '
          'types: ${entity.getDisplayString()} and '
          '${other.typeArguments[0].getDisplayString()}.',
          notes: [
            'primary: ${primary.getDisplayString()}',
            'conflicting: ${other.getDisplayString()}',
          ],
        );
      }
      if (!_equivalent(id, other.typeArguments[1], typeSystem)) {
        report(
          RepositoryDiagnosticCodes.CONFLICTING_ID_TYPE,
          '$displayName inherits repository roots with different identifier '
          'types: ${id.getDisplayString()} and '
          '${other.typeArguments[1].getDisplayString()}.',
          notes: [
            'primary: ${primary.getDisplayString()}',
            'conflicting: ${other.getDisplayString()}',
          ],
        );
      }
    }

    // Entity and identifier must be concrete enough for metadata lookup and
    // query binding. dynamic would silently make every query return null.
    _checkTypeArgument(
      entity,
      role: 'entity',
      code: RepositoryDiagnosticCodes.NON_CONCRETE_ENTITY_TYPE,
      report: report,
    );
    _checkTypeArgument(
      id,
      role: 'identifier',
      code: RepositoryDiagnosticCodes.NON_CONCRETE_ID_TYPE,
      report: report,
    );

    final hasError = !diagnostics.noneMatch((diagnostic) => diagnostic.severity == RepositoryDiagnosticSeverity.error);
    if (hasError) {
      return RepositoryContractResolution(diagnostics: diagnostics);
    }

    return RepositoryContractResolution(
      model: RepositoryContractModel(
        contract: SymbolId.of(element),
        entityType: TypeRef.fromDartType(entity),
        idType: TypeRef.fromDartType(id),
        baseKind: _baseKindFor(primary.element.name ?? ''),
        contractRoots: _distinctRoots(matchedRoots),
        podName: _resolvePodName(element),
        isAbstract: element.isAbstract,
        canExtend: element.isExtendableOutside,
        canImplement: element.isImplementableOutside,
        hasNoArgConstructor: _hasNoArgConstructor(element),
        hasTypeParameters: element.typeParameters.isNotEmpty,
        methods: _collectMethods(element),
      ),
      diagnostics: diagnostics,
    );
  }

  /// Returns the most specific root in [matches].
  ///
  /// `JetleafRepository` is more specific than `Repository`, so its type
  /// arguments are the canonical ones. When roots are unrelated, the first
  /// one is kept and the unification check reports any disagreement. The
  /// result is deterministic because [matches] preserves the order produced
  /// by `allSupertypes`.
  InterfaceType _mostSpecific(List<InterfaceType> matches, TypeSystem typeSystem) {
    var candidate = matches.first;
    for (final other in matches.skip(1)) {
      if (typeSystem.isSubtypeOf(other, candidate)) {
        candidate = other;
      }
    }
    return candidate;
  }

  /// Whether [a] and [b] denote the same type.
  ///
  /// Structural equality covers identical instances; mutual subtyping covers
  /// equivalent forms such as expanded type aliases. Nullability differences
  /// are not equivalent because subtyping is one-directional for `?`:
  /// `String` is a subtype of `String?`, but not the reverse.
  bool _equivalent(DartType a, DartType b, TypeSystem typeSystem) =>
      a == b || (typeSystem.isSubtypeOf(a, b) && typeSystem.isSubtypeOf(b, a));

  /// Reports [type] when it cannot be used as a repository type argument.
  ///
  /// ### Rejected forms
  /// | Form | Why |
  /// | --- | --- |
  /// | `dynamic` | Queries would silently return `null`. |
  /// | `void` / `Never` | No value can be stored or read. |
  /// | Type parameter | The generic was never specialized. |
  /// | `Object` / `Null` | Too wide to map to an entity. |
  /// | Nullable | Entity metadata is keyed by a non-nullable type. |
  /// | Function / record | Not an entity class. |
  /// | Nested unresolved | An argument is itself not concrete. |
  ///
  /// [role] names the slot (`entity` or `identifier`) in the message, [code]
  /// is the stable diagnostic code, and [report] is the resolver's shared
  /// diagnostic sink so every message carries the same source location.
  void _checkTypeArgument(DartType type, {
    required String role,
    required String code,
    required void Function(
      String code,
      String message, {
      RepositoryDiagnosticSeverity severity,
      List<String> notes,
    }) report,
  }) {
    String? problem;

    if (type is DynamicType) {
      problem = 'is dynamic';
    } else if (type is VoidType) {
      problem = 'is void';
    } else if (type is NeverType) {
      problem = 'is Never';
    } else if (type is TypeParameterType) {
      problem = 'is the unresolved type parameter "${type.element.name}"';
    } else if (type.isDartCoreObject) {
      problem = 'is Object';
    } else if (type.isDartCoreNull) {
      problem = 'is Null';
    } else if (type.nullabilitySuffix == NullabilitySuffix.question) {
      problem = 'is nullable';
    } else if (type is FunctionType) {
      problem = 'is a function type';
    } else if (type is RecordType) {
      problem = 'is a record type';
    } else if (type is InterfaceType &&
        type.typeArguments.any(_containsUnresolved)) {
      problem = 'contains an unresolved type argument';
    }

    if (problem != null) {
      report(
        code,
        'The repository $role type ${type.getDisplayString()} $problem and '
        'cannot be used for query resolution. Use a concrete, non-nullable type.',
      );
    }
  }

  /// Whether [type] is or contains an unresolved type argument.
  ///
  /// True for type parameters, `dynamic`, `void`, `Never`, and for interface
  /// types whose arguments recursively contain any of those. `Object` and
  /// nullable types are checked separately by [_checkTypeArgument].
  bool _containsUnresolved(DartType type) =>
    type is TypeParameterType ||
    type is DynamicType ||
    type is VoidType ||
    type is NeverType ||
    (type is InterfaceType && type.typeArguments.any(_containsUnresolved));

  /// Maps a root class name to its [RepositoryBaseKind].
  ///
  /// | Root name | Kind |
  /// | --- | --- |
  /// | `CrudRepository` | [RepositoryBaseKind.crudRepository] |
  /// | `ListCrudRepository` | [RepositoryBaseKind.listCrudRepository] |
  /// | `PagingAndSortRepository` | [RepositoryBaseKind.pagingAndSortRepository] |
  /// | `ListPagingAndSortRepository` | [RepositoryBaseKind.listPagingAndSortRepository] |
  /// | `JetleafRepository` | [RepositoryBaseKind.jetleafRepository] |
  /// | anything else | [RepositoryBaseKind.repository] |
  RepositoryBaseKind _baseKindFor(String rootName) => switch (rootName) {
    'CrudRepository' => RepositoryBaseKind.crudRepository,
    'ListCrudRepository' => RepositoryBaseKind.listCrudRepository,
    'PagingAndSortRepository' =>
      RepositoryBaseKind.pagingAndSortRepository,
    'ListPagingAndSortRepository' =>
      RepositoryBaseKind.listPagingAndSortRepository,
    'JetleafRepository' => RepositoryBaseKind.jetleafRepository,
    _ => RepositoryBaseKind.repository,
  };

  /// Returns the unique identities of [types], sorted for determinism.
  ///
  /// Two roots may denote the same declaration through different paths (a
  /// diamond), so identities are collected in a set. Sorting by the rendered
  /// identity keeps the model stable across analyzer iteration order.
  List<SymbolId> _distinctRoots(List<InterfaceType> types) {
    final ids = <SymbolId>{
      for (final type in types) ...{
        SymbolId.of(type.element)
      },
    }.toList();
    ids.sort((a, b) => a.toString().compareTo(b.toString()));
    return ids;
  }

  /// Resolves the logical pod name.
  ///
  /// Registry precedence is mirrored exactly: `@Named` first, then an explicit
  /// stereotype value, then the camel-cased contract name. Values come from
  /// resolved constants, so quoting style and import prefixes do not matter.
  /// Unrelated annotations are ignored.
  String _resolvePodName(ClassElement element) {
    String? stereotypeName;

    for (final annotation in element.metadata.annotations) {
      final value = annotation.computeConstantValue();
      if (value == null) continue;

      final annotationName = value.type?.element?.name;
      if (annotationName == 'Named') {
        final name = value.getField('name')?.toStringValue() ?? value.getField('value')?.toStringValue();
        if (name != null && name.isNotEmpty) return name;
      }

      if (annotationName == 'Repository' || annotationName == 'Component' || annotationName == 'Service') {
        final name = value.getField('value')?.toStringValue() ?? value.getField('name')?.toStringValue();
        if (name != null && name.isNotEmpty) {
          stereotypeName ??= name;
        }
      }
    }

    return stereotypeName ?? _camelCase(element.name ?? 'repository');
  }

  /// Whether [element] has an unnamed constructor without required parameters.
  ///
  /// The generated implementation cannot forward arbitrary constructor
  /// dependencies in this increment, so contracts without a no-argument
  /// constructor are rejected. `new` is the analyzer's name for an unnamed
  /// constructor, and optional parameters are allowed because they all have
  /// defaults.
  bool _hasNoArgConstructor(ClassElement element) {
    if (element.constructors.isEmpty) return true;
    return element.constructors.any(
      (constructor) => (constructor.name == null || constructor.name == 'new') &&
        constructor.formalParameters.every((parameter) => !parameter.isRequired),
    );
  }

  /// Collects the effective public interface members of [element].
  ///
  /// `interfaceMembers` already applies Dart override and inheritance rules,
  /// including mixins. Object members are skipped because every Dart class
  /// provides them, and entries are deduplicated by name and signature so a
  /// diamond cannot produce the same method twice.
  ///
  /// The result is sorted by method name so the model is deterministic.
  List<RepositoryMethodModel> _collectMethods(InterfaceElement element) {
    final methods = <String, RepositoryMethodModel>{};

    for (final entry in element.interfaceMembers.entries) {
      if (!entry.key.isPublic) continue;
      final member = entry.value;
      final name = member.name;
      if (name == null || name.isEmpty) continue;
      if (member.isStatic || _isObjectMember(name)) continue;

      final model = _methodModel(member);
      final signature = [
        entry.key.name,
        model.returnType.displayName,
        for (final parameter in model.parameters) ...[
          '${parameter.isNamed ? 'named ' : ''}${parameter.type.displayName}'
        ],
      ].join('|');

      methods.putIfAbsent(signature, () => model);
    }

    final result = methods.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  /// Builds the model for one interface [member].
  ///
  /// Captures the member identity, name, return type, member kind, generic
  /// arity, query metadata and every parameter (type, named/optional shape,
  /// default source and `@Param` binding) so the emitter can reproduce the
  /// signature exactly.
  RepositoryMethodModel _methodModel(ExecutableElement member) {
    final isGetter = member is GetterElement;
    final isSetter = member is SetterElement;
    final isOperator = member is MethodElement && member.isOperator;

    return RepositoryMethodModel(
      method: SymbolId.of(member),
      name: member.name ?? '',
      returnType: TypeRef.fromDartType(member.returnType),
      isAbstract: member.isAbstract,
      isGetter: isGetter,
      isSetter: isSetter,
      isOperator: isOperator,
      isStatic: member.isStatic,
      hasTypeParameters: member.typeParameters.isNotEmpty,
      query: _queryMetadata(member),
      parameters: [
        for (final parameter in member.formalParameters) ...[
          RepositoryParameterModel(
            name: parameter.name ?? '',
            type: TypeRef.fromDartType(parameter.type),
            isNamed: parameter.isNamed,
            isRequired: parameter.isRequired,
            isOptional: parameter.isOptional,
            hasDefaultValue: parameter.hasDefaultValue,
            defaultValueCode: parameter.defaultValueCode,
            paramName: _paramName(parameter),
          )
        ],
      ],
    );
  }

  /// Reads `@Query` and `@Modifying` from [member]'s resolved constants.
  ///
  /// Missing annotations keep the defaults: no declared query, not native,
  /// not modifying, no automatic clear.
  RepositoryQueryMetadata _queryMetadata(ExecutableElement member) {
    String? query;
    var nativeQuery = false;
    var isModifying = false;
    var clearAutomatically = false;

    for (final annotation in member.metadata.annotations) {
      final value = annotation.computeConstantValue();
      if (value == null) continue;

      switch (value.type?.element?.name) {
        case 'Query':
          query = value.getField('value')?.toStringValue();
          nativeQuery = value.getField('nativeQuery')?.toBoolValue() ?? false;
        case 'Modifying':
          isModifying = true;
          clearAutomatically = value.getField('clearAutomatically')?.toBoolValue() ?? false;
      }
    }

    return RepositoryQueryMetadata(
      query: query,
      nativeQuery: nativeQuery,
      isModifying: isModifying,
      clearAutomatically: clearAutomatically,
    );
  }

  /// Reads the `@Param` name from [parameter]'s resolved constants.
  ///
  /// Returns `null` when the parameter is not annotated.
  String? _paramName(FormalParameterElement parameter) {
    for (final annotation in parameter.metadata.annotations) {
      final value = annotation.computeConstantValue();
      if (value == null) continue;
      if (value.type?.element?.name == 'Param') {
        return value.getField('name')?.toStringValue();
      }
    }
    return null;
  }

  /// Whether [name] is a member every `Object` provides.
  ///
  /// Such members are never repository queries and are excluded from the
  /// effective method set.
  bool _isObjectMember(String name) => const {
    'toString',
    'hashCode',
    'runtimeType',
    'noSuchMethod',
    '==',
  }.contains(name);

  /// Lower-cases the first character of [input].
  ///
  /// Used for the default pod name derived from the contract class name.
  static String _camelCase(String input) => input.isEmpty ? input : input[0].toLowerCase() + input.substring(1);
}