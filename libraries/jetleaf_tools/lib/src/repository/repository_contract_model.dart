import 'package:jetleaf_core/lang.dart';

import 'symbol_id.dart';
import 'type_ref.dart';

/// {@template jetleaf_tools_repository_base_kind}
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

/// {@template jetleaf_tools_repository_query_metadata}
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

  /// {@macro jetleaf_tools_repository_query_metadata}
  const RepositoryQueryMetadata({
    this.query,
    this.nativeQuery = false,
    this.isModifying = false,
    this.clearAutomatically = false,
  });

  /// Whether an explicit `@Query` is present.
  bool get isDeclared => query != null;

  /// {@macro jetleaf_tools_repository_query_metadata}
  @override
  List<Object?> equalizedProperties() => [
    query,
    nativeQuery,
    isModifying,
    clearAutomatically,
  ];
}

/// {@template jetleaf_tools_repository_parameter_model}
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

  /// {@macro jetleaf_tools_repository_parameter_model}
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

  /// {@macro jetleaf_tools_repository_parameter_model}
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

/// {@template jetleaf_tools_repository_method_model}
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

  /// Declared parameters.
  final List<RepositoryParameterModel> parameters;

  /// Query annotations attached to the method.
  final RepositoryQueryMetadata query;

  /// {@macro jetleaf_tools_repository_method_model}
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
    required this.parameters,
    required this.query,
  });

  /// {@macro jetleaf_tools_repository_method_model}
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
    parameters,
    query,
  ];
}

/// {@template jetleaf_tools_repository_contract_model}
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

  /// Effective interface members, sorted by name.
  final List<RepositoryMethodModel> methods;

  /// {@macro jetleaf_tools_repository_contract_model}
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
  });

  /// {@macro jetleaf_tools_repository_contract_model}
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
  ];
}