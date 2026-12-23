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
import './repository_contract_resolver.dart';

/// {@template jetleaf_data_default_repository_contract_resolver}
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
  /// {@macro jetleaf_data_default_repository_contract_resolver}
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

    final definitionTypes = _repositoryDefinitionTypes(element);

    final matchedRoots = <InterfaceType>[];
    InterfaceType? primary;
    final DartType entity;
    final DartType id;

    if (definitionTypes != null) {
      // @RepositoryDefinition declares the managed type and identifier
      // directly, without inheriting a repository root.
      entity = definitionTypes.$1;
      id = definitionTypes.$2;
    } else {
      // The analyzer has already instantiated every supertype, so no manual
      // substitution is needed here. Collect every path to a known root.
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

      // The most specific root carries the canonical type arguments: for
      // example JetleafRepository is more specific than Repository.
      primary = _mostSpecific(matchedRoots, typeSystem);
      if (primary.typeArguments.length < 2) {
        report(
          RepositoryDiagnosticCodes.NOT_A_REPOSITORY_CONTRACT,
          '$displayName inherits ${primary.getDisplayString()} without both '
          'entity and identifier type arguments.',
        );
        return RepositoryContractResolution(diagnostics: diagnostics);
      }

      entity = primary.typeArguments[0];
      id = primary.typeArguments[1];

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
    }

    // Shape checks only apply to actual repository contracts.
    if (!element.isAbstract) {
      report(
        RepositoryDiagnosticCodes.ILLEGAL_DECLARATION_SHAPE,
        '$displayName is concrete. Concrete repositories use the existing '
        'hand-written repository path; only abstract contracts are generated.',
      );
    }

    if (!element.isExtendableOutside && !element.isImplementableOutside) {
      report(
        RepositoryDiagnosticCodes.ILLEGAL_DECLARATION_SHAPE,
        '$displayName cannot be extended or implemented outside its library '
        '(final or sealed class), so no implementation can be generated.',
      );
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

    final semantics = _podSemantics(element);

    return RepositoryContractResolution(
      model: RepositoryContractModel(
        contract: SymbolId.of(element),
        entityType: TypeRef.fromDartType(entity),
        idType: TypeRef.fromDartType(id),
        baseKind: primary == null ? RepositoryBaseKind.repository : _baseKindFor(primary.element.name ?? ''),
        contractRoots: _distinctRoots(matchedRoots),
        podName: _resolvePodName(element),
        isAbstract: element.isAbstract,
        canExtend: element.isExtendableOutside,
        canImplement: element.isImplementableOutside,
        hasNoArgConstructor: _hasNoArgConstructor(element),
        hasTypeParameters: element.typeParameters.isNotEmpty,
        methods: _collectMethods(element, entity),
        fragments: _collectFragments(element, matchedRoots, typeSystem, entity),
        isPrimary: semantics.isPrimary,
        isLazy: semantics.isLazy,
        scope: semantics.scope,
        profiles: semantics.profiles,
        negateProfiles: semantics.negateProfiles,
        constructors: [
          for (final constructor in element.constructors)
            RepositoryConstructorModel(
              name: constructor.name == 'new'
                  ? ''
                  : (constructor.name ?? ''),
              isFactory: constructor.isFactory,
              isDefault: constructor.isDefaultConstructor,
              parameters: _parameterModels(constructor.formalParameters),
            ),
        ],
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

  /// Reads the pod-level annotations of [element].
  ///
  /// Only annotations with defined pod semantics are captured:
  /// `@Primary`, `@Lazy` (with its value), `@Scope` (with its value) and
  /// `@Profile` (profiles plus `negate`). Values come from resolved constants,
  /// so import prefixes and quoting style do not matter. Unknown annotations
  /// are ignored.
  ({bool isPrimary, bool isLazy, String? scope, List<String> profiles, bool negateProfiles})
      _podSemantics(ClassElement element) {
    var isPrimary = false;
    var isLazy = false;
    var negateProfiles = false;
    String? scope;
    final profiles = <String>[];

    for (final annotation in element.metadata.annotations) {
      final value = annotation.computeConstantValue();
      if (value == null) continue;

      switch (value.type?.element?.name) {
        case 'Primary':
          isPrimary = true;
        case 'Lazy':
          isLazy = value.getField('value')?.toBoolValue() ?? true;
        case 'Scope':
          scope = value.getField('value')?.toStringValue();
        case 'Profile':
          negateProfiles =
              value.getField('negate')?.toBoolValue() ?? false;
          for (final profile
              in value.getField('profiles')?.toListValue() ?? const []) {
            final name = profile.toStringValue();
            if (name != null && name.isNotEmpty) profiles.add(name);
          }
      }
    }

    return (
      isPrimary: isPrimary,
      isLazy: isLazy,
      scope: scope,
      profiles: profiles,
      negateProfiles: negateProfiles,
    );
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
  List<RepositoryMethodModel> _collectMethods(InterfaceElement element, DartType entityType) {
    final methods = <String, RepositoryMethodModel>{};

    for (final entry in element.interfaceMembers.entries) {
      if (!entry.key.isPublic) continue;
      final member = entry.value;
      final name = member.name;
      if (name == null || name.isEmpty) continue;
      if (member.isStatic || _isObjectMember(name)) continue;

      final model = _methodModel(member, entityType);
      methods.putIfAbsent(_methodSignature(model), () => model);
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
  RepositoryMethodModel _methodModel(ExecutableElement member, DartType entityType) {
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
      typeParametersSource: _typeParametersSource(member.typeParameters),
      typeParameterNames: [
        for (final parameter in member.typeParameters) ?parameter.name,
      ],
      query: _queryMetadata(member),
      projection: _projectionFor(member, entityType),
      parameters: _parameterModels(member.formalParameters),
    );
  }

  /// Stable signature of a resolved [method] model.
  ///
  /// It pairs the name with the return type and the parameter types (marking
  /// named parameters), so two fragments that inherit the same method are
  /// recognized as one and a same-name different-signature member is a real
  /// conflict.
  String _methodSignature(RepositoryMethodModel method) => [
        method.name,
        method.returnType.displayName,
        for (final parameter in method.parameters)
          '${parameter.isNamed ? 'named ' : ''}${parameter.type.displayName}',
      ].join('|');

  /// Describes the DTO projection returned by [member], if any.
  ///
  /// A projection is any non-entity class used as the element type of a
  /// `Future`, `Future<List>`, `Future<Set>`, `Future<Iterable>`,
  /// `Future<Page>` or `Future<Slice>` result. Scalars (`int`, `bool`,
  /// `double`, `num`, `String`), `void`, the entity itself and unresolved
  /// types are not projections.
  ///
  /// The unnamed constructor's parameters become the mapping: each parameter
  /// name must match an entity getter. Abstract projection types are recorded
  /// with [RepositoryProjectionModel.isInterface] so the emitter can reject
  /// them explicitly instead of emitting code that cannot instantiate them.
  RepositoryProjectionModel? _projectionFor(
    ExecutableElement member,
    DartType entityType,
  ) {
    final returnType = member.returnType;
    if (returnType is! InterfaceType || !returnType.isDartAsyncFuture) {
      return null;
    }
    if (returnType.typeArguments.length != 1) return null;

    final valueType = returnType.typeArguments.single;
    final elementTypes = _projectionElementTypes(valueType);
    if (elementTypes.length != 1) return null;

    final projectionType = elementTypes.single;
    if (projectionType is! InterfaceType) return null;
    if (projectionType.element.name == null) return null;
    if (projectionType.isDartCoreInt ||
        projectionType.isDartCoreBool ||
        projectionType.isDartCoreDouble ||
        projectionType.isDartCoreNum ||
        projectionType.isDartCoreString) {
      return null;
    }
    if (entityType is InterfaceType &&
        projectionType.element == entityType.element) {
      return null;
    }

    final constructor = projectionType.element.unnamedConstructor;
    final isInterface = projectionType.element is ClassElement
        ? (projectionType.element as ClassElement).isAbstract
        : true;
    return RepositoryProjectionModel(
      type: SymbolId.of(projectionType.element),
      constructorName: '',
      parameters: [
        if (!isInterface && constructor != null)
          for (final parameter in constructor.formalParameters)
            RepositoryProjectionParameterModel(
              name: parameter.name ?? '',
              isNamed: parameter.isNamed,
            ),
      ],
      isInterface: isInterface,
      members: isInterface
          ? _projectionMembers(projectionType.element)
          : const [],
    );
  }

  /// Collects the getters of an interface projection.
  ///
  /// Public getters become forwarding members. Methods and setters are recorded
  /// with [RepositoryProjectionMemberModel.isGetter] `false` so the emitter can
  /// reject them explicitly. `Object` members are skipped and the list is
  /// sorted by name.
  List<RepositoryProjectionMemberModel> _projectionMembers(
    InterfaceElement element,
  ) {
    final members = <RepositoryProjectionMemberModel>[];

    for (final entry in element.interfaceMembers.entries) {
      if (!entry.key.isPublic) continue;
      final member = entry.value;
      final name = member.name;
      if (name == null || name.isEmpty) continue;
      if (_isObjectMember(name)) continue;

      members.add(
        RepositoryProjectionMemberModel(
          name: name,
          returnType: member.returnType.getDisplayString(),
          isGetter: member is GetterElement,
        ),
      );
    }

    members.sort((a, b) => a.name.compareTo(b.name));
    return members;
  }

  /// Unwraps the supported result containers to their element type.
  ///
  /// Returns the type itself for a single result. Only one-argument
  /// containers are unwrapped, so `Map<K, V>` stays as-is and is treated as
  /// an unsupported projection.
  List<DartType> _projectionElementTypes(DartType type) {
    if (type is InterfaceType && type.typeArguments.length == 1) {
      final name = type.element.name;
      if (name == 'List' ||
          name == 'Set' ||
          name == 'Iterable' ||
          name == 'Page' ||
          name == 'Slice') {
        return [type.typeArguments.single];
      }
    }
    return [type];
  }

  /// Builds parameter models for [parameters].
  ///
  /// Shared by methods and constructors so both preserve the exact Dart shape:
  /// type, named/optional grouping, requiredness, default source and the
  /// `@Param` binding.
  List<RepositoryParameterModel> _parameterModels(
    List<FormalParameterElement> parameters,
  ) =>
      [
        for (final parameter in parameters)
          RepositoryParameterModel(
            name: parameter.name ?? '',
            type: TypeRef.fromDartType(parameter.type),
            isNamed: parameter.isNamed,
            isRequired: parameter.isRequired,
            isOptional: parameter.isOptional,
            hasDefaultValue: parameter.hasDefaultValue,
            defaultValueCode: parameter.defaultValueCode,
            paramName: _paramName(parameter),
          ),
      ];

  /// Reads `@RepositoryDefinition` from [element], returning its entity and
  /// identifier types.
  ///
  /// The annotation carries two `ClassType<T>` constants. Constant evaluation
  /// preserves their generic type arguments, so the managed types are read
  /// directly from the constant's interface type. Returns `null` when the
  /// annotation is absent or either argument cannot be resolved.
  ///
  /// ### Parameters
  /// - [element]: the candidate repository contract.
  (DartType, DartType)? _repositoryDefinitionTypes(ClassElement element) {
    for (final annotation in element.metadata.annotations) {
      final value = annotation.computeConstantValue();
      if (value == null || value.type?.element?.name != 'RepositoryDefinition') {
        continue;
      }

      final domain = value.getField('domainType')?.toTypeValue();
      final id = value.getField('idType')?.toTypeValue();
      if (domain != null && id != null) return (domain, id);
    }
    return null;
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
    var isProcedure = false;
    String? procedureName;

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
        case 'Procedure':
          isProcedure = true;
          procedureName = value.getField('procedureName')?.toStringValue();
      }
    }

    return RepositoryQueryMetadata(
      query: query,
      nativeQuery: nativeQuery,
      isModifying: isModifying,
      clearAutomatically: clearAutomatically,
      isProcedure: isProcedure,
      procedureName: procedureName,
    );
  }

  /// Renders type parameter declarations for a method signature.
  ///
  /// Returns an empty string when there are none. Bounds are kept when they add
  /// information (`T extends User`), and omitted for an implicit `Object`
  /// bound.
  String _typeParametersSource(List<TypeParameterElement> parameters) {
    if (parameters.isEmpty) return '';

    final rendered = parameters.map((parameter) {
      final bound = parameter.bound;
      final boundText = bound == null || bound.isDartCoreObject
          ? ''
          : ' extends ${bound.getDisplayString()}';
      return '${parameter.name ?? ''}$boundText';
    }).join(', ');

    return '<$rendered>';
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

  /// Collects non-repository interfaces composed into [element].
  ///
  /// A candidate is any supertype that:
  /// - is not part of the repository hierarchy (not a subtype of a matched
  ///   root);
  /// - is declared in the same package as the contract (or in a file-based
  ///   library during tests);
  /// - is not a framework library (`dart:`, `jetleaf_core`, `jetleaf_data`,
  ///   `meta`, ...).
  ///
  /// Candidates are ordered most-derived first, so an inherited fragment
  /// method is owned once by the fragment that can actually implement it, and
  /// ties are broken by identity for deterministic output. A fragment that
  /// contributes no unclaimed method is dropped: its more-derived descendant
  /// already covers it.
  ///
  /// Each kept fragment records the fragments it inherits from and its
  /// conventional implementation type name.
  List<RepositoryFragmentModel> _collectFragments(
    InterfaceElement element,
    List<InterfaceType> matchedRoots,
    TypeSystem typeSystem,
    DartType entityType,
  ) {
    final contractPackage = _packageNameOf(element.library.uri);

    final candidates = <InterfaceType>[];
    for (final supertype in element.allSupertypes) {
      final candidate = supertype.element;
      final uri = candidate.library.uri.toString();
      if (_isFrameworkLibrary(uri)) continue;
      if (_packageNameOf(candidate.library.uri) != contractPackage) continue;
      if (matchedRoots.any((root) => typeSystem.isSubtypeOf(supertype, root))) {
        continue;
      }
      candidates.add(supertype);
    }

    candidates.sort((a, b) {
      if (identical(a.element, b.element)) return 0;
      if (typeSystem.isSubtypeOf(a, b)) return -1;
      if (typeSystem.isSubtypeOf(b, a)) return 1;
      return SymbolId.of(a.element)
          .toString()
          .compareTo(SymbolId.of(b.element).toString());
    });

    final fragments = <RepositoryFragmentModel>[];
    final seen = <String>{};
    final claimedMethods = <String>{};

    for (final supertype in candidates) {
      final candidate = supertype.element;
      final id = SymbolId.of(candidate);
      if (!seen.add(id.toString())) continue;

      final methods = <RepositoryMethodModel>[];
      for (final entry in candidate.interfaceMembers.entries) {
        if (!entry.key.isPublic) continue;
        final member = entry.value;
        final name = member.name;
        if (name == null || name.isEmpty) continue;
        if (member.isStatic || _isObjectMember(name)) continue;

        final model = _methodModel(member, entityType);
        if (!claimedMethods.add(_methodSignature(model))) continue;
        methods.add(model);
      }

      if (methods.isEmpty) continue;

      fragments.add(
        RepositoryFragmentModel(
          contract: id,
          methods: methods,
          inheritedFrom: _fragmentAncestors(supertype, candidates, typeSystem),
          implementationName: '${candidate.name}Impl',
        ),
      );
    }

    return fragments;
  }

  /// Returns the identities of the fragments [fragment] inherits from.
  ///
  /// A candidate is an ancestor when [fragment] is a subtype of it and the two
  /// denote different declarations. The result is sorted so the model does not
  /// depend on analyzer iteration order.
  List<SymbolId> _fragmentAncestors(
    InterfaceType fragment,
    List<InterfaceType> candidates,
    TypeSystem typeSystem,
  ) {
    final ancestors = <SymbolId>[
      for (final other in candidates)
        if (!identical(other.element, fragment.element) &&
            typeSystem.isSubtypeOf(fragment, other))
          SymbolId.of(other.element),
    ]..sort((a, b) => a.toString().compareTo(b.toString()));
    return ancestors;
  }

  /// Whether [uri] belongs to a framework or SDK library that never
  /// contributes repository fragments.
  bool _isFrameworkLibrary(String uri) =>
      uri.startsWith('dart:') ||
      uri.startsWith('package:jetleaf_core/') ||
      uri.startsWith('package:jetleaf_data/') ||
      uri.startsWith('package:meta/') ||
      uri.startsWith('package:collection/') ||
      uri.startsWith('package:path/');

  /// Package name of a `package:` URI, or `null` for file and other URIs.
  String? _packageNameOf(Uri uri) {
    if (uri.scheme != 'package') return null;
    final path = uri.path;
    final slash = path.indexOf('/');
    return slash <= 0 ? null : path.substring(0, slash);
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