import 'package:jetleaf_core/lang.dart';

import './symbol_id.dart';
import './type_ref.dart';

/// {@template jetleaf_data_repository_base_kind}
/// The Jetleaf repository contract that a declaration ultimately extends.
///
/// The value records the most specific root found in the supertype graph, so
/// a contract extending `JetleafRepository` reports [jetleafRepository] even
/// though it also transitively extends `Repository`.
/// {@endtemplate}
enum RepositoryBaseKind {
  /// `Repository<T, ID>`: the root contract with query helpers.
  repository,

  /// `CrudRepository<T, ID>`: adds create, read, update and delete.
  crudRepository,

  /// `ListCrudRepository<T, ID>`: CRUD with list-returning bulk operations.
  listCrudRepository,

  /// `PagingAndSortRepository<T, ID>`: adds paging and sorting.
  pagingAndSortRepository,

  /// `ListPagingAndSortRepository<T, ID>`: paging and sorting with list
  /// results.
  listPagingAndSortRepository,

  /// `JetleafRepository<T, ID>`: the flagship contract combining list CRUD,
  /// paging/sorting and batch operations.
  jetleafRepository,
}

/// {@template jetleaf_data_repository_query_metadata}
/// Query annotations attached to a repository method.
///
/// The resolver reads these values from resolved constants, never from source
/// text, so `@Query("...")`, `@Query(value: "...")` and prefixed imports all
/// produce the same model.
/// {@endtemplate}
final class RepositoryQueryMetadata with EqualsAndHashCode {
  /// `@Query` value, or `null` when the method is derived from its name.
  final String? query;

  /// Whether [query] is native SQL rather than JQL.
  final bool nativeQuery;

  /// Whether the method is marked `@Modifying`.
  final bool isModifying;

  /// `@Modifying(clearAutomatically:)` value.
  final bool clearAutomatically;

  /// Whether the method is marked `@Procedure`.
  final bool isProcedure;

  /// `@Procedure(procedureName:)` value, or `null` to use the method name.
  final String? procedureName;

  /// {@macro jetleaf_data_repository_query_metadata}
  const RepositoryQueryMetadata({
    this.query,
    this.nativeQuery = false,
    this.isModifying = false,
    this.clearAutomatically = false,
    this.isProcedure = false,
    this.procedureName,
  });

  /// Whether an explicit `@Query` is present.
  bool get isDeclared => query != null;

  /// {@macro jetleaf_data_repository_query_metadata}
  @override
  List<Object?> equalizedProperties() => [
    query,
    nativeQuery,
    isModifying,
    clearAutomatically,
    isProcedure,
    procedureName,
  ];
}

/// {@template jetleaf_data_repository_parameter_model}
/// A parameter of a resolved repository method.
///
/// Parameters preserve everything the emitter needs to reproduce the exact
/// Dart signature: type, named/optional shape, requiredness, default value and
/// the `@Param` binding used by declared queries.
/// {@endtemplate}
final class RepositoryParameterModel with EqualsAndHashCode {
  /// Parameter name.
  final String name;

  /// Declared parameter type.
  final TypeRef type;

  /// Whether the parameter is named (inside `{}`).
  final bool isNamed;

  /// Whether the parameter is required.
  final bool isRequired;

  /// Whether the parameter is optional.
  final bool isOptional;

  /// Whether the parameter declares a default value.
  final bool hasDefaultValue;

  /// Dart source of the default value, when present.
  ///
  /// Reproduced verbatim in the generated override; defaults that reference
  /// private symbols are rejected by generated-source validation.
  final String? defaultValueCode;

  /// `@Param` name bound to the parameter, when present.
  final String? paramName;

  /// {@macro jetleaf_data_repository_parameter_model}
  const RepositoryParameterModel({
    required this.name,
    required this.type,
    required this.isNamed,
    required this.isRequired,
    required this.isOptional,
    required this.hasDefaultValue,
    this.defaultValueCode,
    this.paramName,
  });

  /// {@macro jetleaf_data_repository_parameter_model}
  @override
  List<Object?> equalizedProperties() => [
    name,
    type,
    isNamed,
    isRequired,
    isOptional,
    hasDefaultValue,
    defaultValueCode,
    paramName,
  ];
}

/// {@template jetleaf_data_repository_constructor_model}
/// A constructor declared by a repository contract.
///
/// Recorded so the emitter can forward constructors when it extends the
/// contract. Factory constructors are recorded too, but are never forwarded:
/// they are not inherited.
/// {@endtemplate}
final class RepositoryConstructorModel with EqualsAndHashCode {
  /// Constructor name, or an empty string for the unnamed constructor.
  final String name;

  /// Whether this is a factory constructor.
  final bool isFactory;

  /// Whether this is the implicit default constructor.
  final bool isDefault;

  /// Declared parameters.
  final List<RepositoryParameterModel> parameters;

  /// {@macro jetleaf_data_repository_constructor_model}
  const RepositoryConstructorModel({
    required this.name,
    required this.isFactory,
    required this.isDefault,
    required this.parameters,
  });

  /// {@macro jetleaf_data_repository_constructor_model}
  @override
  List<Object?> equalizedProperties() => [name, isFactory, isDefault, parameters];
}

/// {@template jetleaf_data_repository_projection_parameter}
/// One constructor parameter of a projection type.
///
/// The name is matched against an entity getter when the generated method
/// builds the projection.
/// {@endtemplate}
final class RepositoryProjectionParameterModel with EqualsAndHashCode {
  /// Parameter name, which must match an entity property.
  final String name;

  /// Whether the parameter is named at the call site.
  final bool isNamed;

  /// {@macro jetleaf_data_repository_projection_parameter}
  const RepositoryProjectionParameterModel({
    required this.name,
    required this.isNamed,
  });

  /// {@macro jetleaf_data_repository_projection_parameter}
  @override
  List<Object?> equalizedProperties() => [name, isNamed];
}

/// {@template jetleaf_data_repository_projection_member}
/// One getter of an interface projection.
///
/// The getter name must match an entity property; the generated projection
/// forwards it to the wrapped entity.
/// {@endtemplate}
final class RepositoryProjectionMemberModel with EqualsAndHashCode {
  /// Getter name, which must match an entity property.
  final String name;

  /// Declared getter return type.
  final String returnType;

  /// Whether the member is a getter (`false` for methods or setters).
  final bool isGetter;

  /// {@macro jetleaf_data_repository_projection_member}
  const RepositoryProjectionMemberModel({
    required this.name,
    required this.returnType,
    this.isGetter = true,
  });

  /// {@macro jetleaf_data_repository_projection_member}
  @override
  List<Object?> equalizedProperties() => [name, returnType, isGetter];
}

/// {@template jetleaf_data_repository_projection_model}
/// A DTO projection returned by a repository method.
///
/// The method queries the entity and constructs the projection from its
/// getters. Interface projections are recorded with no constructor parameters
/// and rejected by the emitter, because an interface cannot be instantiated.
/// {@endtemplate}
final class RepositoryProjectionModel with EqualsAndHashCode {
  /// Identity of the projection type.
  final SymbolId type;

  /// Named constructor used for construction, or an empty string.
  final String constructorName;

  /// Constructor parameters, in declaration order.
  final List<RepositoryProjectionParameterModel> parameters;

  /// Whether the projection is an interface or abstract class.
  final bool isInterface;

  /// Getters of an interface projection, empty for class projections.
  final List<RepositoryProjectionMemberModel> members;

  /// {@macro jetleaf_data_repository_projection_model}
  const RepositoryProjectionModel({
    required this.type,
    required this.constructorName,
    required this.parameters,
    required this.isInterface,
    this.members = const [],
  });

  /// {@macro jetleaf_data_repository_projection_model}
  @override
  List<Object?> equalizedProperties() =>
      [type, constructorName, parameters, isInterface, members];
}

/// {@template jetleaf_data_repository_method_model}
/// A method in the effective interface of a repository contract.
///
/// The effective interface is computed by the analyzer: it already accounts for
/// inheritance, mixins and overrides. Each entry records the member kind and
/// the query metadata needed to classify it later.
/// {@endtemplate}
final class RepositoryMethodModel with EqualsAndHashCode {
  /// Stable identity of the declaring member.
  final SymbolId method;

  /// Method name, including the trailing `=` for setters.
  final String name;

  /// Declared return type.
  final TypeRef returnType;

  /// Whether the member has no body.
  final bool isAbstract;

  /// Whether the member is a getter.
  final bool isGetter;

  /// Whether the member is a setter.
  final bool isSetter;

  /// Whether the member is an operator.
  final bool isOperator;

  /// Whether the member is static.
  final bool isStatic;

  /// Whether the member declares type parameters.
  final bool hasTypeParameters;

  /// Type parameter declaration source, for example `<T extends User>`.
  final String typeParametersSource;

  /// Names of the declared type parameters, in order.
  final List<String> typeParameterNames;

  /// Declared parameters.
  final List<RepositoryParameterModel> parameters;

  /// Query annotations attached to the method.
  final RepositoryQueryMetadata query;

  /// Projection target when the method returns something other than the
  /// entity, or `null` for ordinary entity/scalar results.
  final RepositoryProjectionModel? projection;

  /// {@macro jetleaf_data_repository_method_model}
  const RepositoryMethodModel({
    required this.method,
    required this.name,
    required this.returnType,
    required this.isAbstract,
    required this.isGetter,
    required this.isSetter,
    required this.isOperator,
    required this.isStatic,
    required this.hasTypeParameters,
    required this.typeParametersSource,
    required this.typeParameterNames,
    required this.parameters,
    required this.query,
    this.projection,
  });

  /// {@macro jetleaf_data_repository_method_model}
  @override
  List<Object?> equalizedProperties() => [
    method,
    name,
    returnType,
    isAbstract,
    isGetter,
    isSetter,
    isOperator,
    isStatic,
    hasTypeParameters,
    typeParametersSource,
    typeParameterNames,
    parameters,
    query,
    projection,
  ];
}

/// {@template jetleaf_data_repository_fragment_model}
/// A non-repository interface composed into a repository contract.
///
/// Jetleaf Data-style fragments let a repository inherit behavior from an
/// interface implemented elsewhere. The generated repository receives the
/// fragment implementation as a constructor dependency and delegates the
/// fragment's methods to it.
///
/// A fragment may itself extend other fragments. [inheritedFrom] records those
/// interfaces so the emitter and validator can reason about the composition
/// even though the fragment implementation already satisfies them.
/// {@endtemplate}
final class RepositoryFragmentModel with EqualsAndHashCode {
  /// Identity of the fragment interface.
  final SymbolId contract;

  /// Methods the fragment contributes to the repository.
  final List<RepositoryMethodModel> methods;

  /// Identities of the fragment interfaces this fragment inherits from.
  ///
  /// The list is sorted for determinism and may be empty. Inherited methods
  /// appear once, on the most derived fragment that contributes them.
  final List<SymbolId> inheritedFrom;

  /// Name of the implementation type injected into the generated repository.
  ///
  /// It defaults to the `<Interface>Impl` convention and is empty when the
  /// resolver did not record one, in which case [getImplementationName]
  /// derives it.
  final String implementationName;

  /// {@macro jetleaf_data_repository_fragment_model}
  const RepositoryFragmentModel({
    required this.contract,
    required this.methods,
    this.inheritedFrom = const [],
    this.implementationName = '',
  });

  /// {@template jetleaf_data_repository_fragment_model_get_implementation_name}
  /// Returns [implementationName], falling back to the `<Interface>Impl`
  /// convention.
  ///
  /// The generated repository injects this type as a constructor dependency
  /// and delegates the fragment's members to it. The interface itself cannot
  /// be injected because the generated repository also implements it, which
  /// would make interface-based resolution ambiguous or self-referential.
  ///
  /// ### Returns
  /// The recorded implementation name, or `'${contract.name}Impl'`.
  /// {@endtemplate}
  String getImplementationName() => implementationName.isEmpty
      ? '${contract.name}Impl'
      : implementationName;

  /// {@macro jetleaf_data_repository_fragment_model}
  @override
  List<Object?> equalizedProperties() =>
      [contract, methods, inheritedFrom, implementationName];
}

/// {@template jetleaf_data_repository_contract_model}
/// The resolved description of a repository contract.
///
/// A model is produced only when resolution succeeded completely: entity and
/// identifier types are concrete and consistent across every inherited root,
/// and the declaration shape is implementable. The emitter consumes this model
/// together with the contract's annotations.
/// {@endtemplate}
final class RepositoryContractModel with EqualsAndHashCode {
  /// Identity of the user contract.
  final SymbolId contract;

  /// Resolved entity type.
  final TypeRef entityType;

  /// Resolved identifier type.
  final TypeRef idType;

  /// The most specific repository root inherited by the contract.
  final RepositoryBaseKind baseKind;

  /// Identity of every inherited repository root.
  final List<SymbolId> contractRoots;

  /// Normalized logical pod name.
  ///
  /// Precedence matches the registry: `@Named`, then an explicit stereotype
  /// value, then the camel-cased contract name.
  final String podName;

  /// Whether the declaration is abstract.
  final bool isAbstract;

  /// Whether the declaration can be extended outside its library.
  final bool canExtend;

  /// Whether the declaration can be implemented outside its library.
  final bool canImplement;

  /// Whether the declaration has an unnamed constructor with no required
  /// parameters.
  final bool hasNoArgConstructor;

  /// Whether the declaration itself declares type parameters.
  final bool hasTypeParameters;

  /// Whether the contract is marked `@Primary`.
  final bool isPrimary;

  /// Whether the contract is marked `@Lazy` (and its value).
  final bool isLazy;

  /// `@Scope` value, or `null` for the default singleton scope.
  final String? scope;

  /// `@Profile` values, or an empty list when no profile is declared.
  final List<String> profiles;

  /// Whether `@Profile(negate: true)` was declared.
  final bool negateProfiles;

  /// Effective interface members, sorted by name.
  final List<RepositoryMethodModel> methods;

  /// Constructors declared by the contract.
  final List<RepositoryConstructorModel> constructors;

  /// Non-repository interfaces composed into the contract.
  final List<RepositoryFragmentModel> fragments;

  /// {@macro jetleaf_data_repository_contract_model}
  const RepositoryContractModel({
    required this.contract,
    required this.entityType,
    required this.idType,
    required this.baseKind,
    required this.contractRoots,
    required this.podName,
    required this.isAbstract,
    required this.canExtend,
    required this.canImplement,
    required this.hasNoArgConstructor,
    required this.hasTypeParameters,
    required this.methods,
    required this.constructors,
    required this.fragments,
    required this.isPrimary,
    required this.isLazy,
    this.scope,
    this.profiles = const [],
    this.negateProfiles = false,
  });

  /// {@macro jetleaf_data_repository_contract_model}
  @override
  List<Object?> equalizedProperties() => [
    contract,
    entityType,
    idType,
    baseKind,
    contractRoots,
    podName,
    isAbstract,
    canExtend,
    canImplement,
    hasNoArgConstructor,
    hasTypeParameters,
    methods,
    constructors,
    fragments,
    isPrimary,
    isLazy,
    scope,
    profiles,
    negateProfiles,
  ];
}