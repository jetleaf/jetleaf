import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type_system.dart';
import 'package:jetleaf_core/lang.dart';

import '../repository_contract_model.dart';
import '../repository_diagnostic.dart';

/// {@template jetleaf_tools_contract_root}
/// A repository root that contract resolution looks for.
///
/// A root is identified by its class name and, in production, by the canonical
/// library URI that declares it. Tests may omit [libraryUri] to match a
/// locally declared stand-in by name; production code must always supply the
/// URI so an unrelated application class with the same name is never matched.
///
/// The URI must be the library that actually *declares* the class. A public
/// barrel that merely re-exports it is a different library and will not match.
///
/// ### Matching
/// | Field | Required | Compared against |
/// | --- | --- | --- |
/// | [name] | always | `InterfaceElement.name` |
/// | [libraryUri] | when set | `InterfaceElement.library.uri` |
///
/// ### Example
/// ```dart
/// const root = ContractRoot(
///   name: 'JetleafRepository',
///   libraryUri: 'package:jetleaf_data/src/repository/jetleaf_repository.dart',
/// );
///
/// root.matches(someElement); // true only for that exact declaration
/// ```
///
/// ### See also
/// - [RepositoryContractRoots] for the roots shipped by `jetleaf_data`.
/// - [RepositoryContractResolver] for how roots are consumed.
/// {@endtemplate}
final class ContractRoot with EqualsAndHashCode {
  /// Contract class name, for example `JetleafRepository`.
  final String name;

  /// Canonical library URI, or `null` to match the name in any library.
  ///
  /// Omitting the URI is intended for isolated tests. Two roots with the same
  /// name but different URIs are different identities.
  final String? libraryUri;

  /// {@macro jetleaf_tools_contract_root}
  const ContractRoot({required this.name, this.libraryUri});

  /// Whether [element] is this root.
  ///
  /// The name is always compared; the library URI is compared when supplied.
  /// Returns `false` as soon as the name differs, so a class in another
  /// library is never accepted by accident.
  bool matches(InterfaceElement element) {
    if (element.name != name) return false;
    if (libraryUri == null) return true;
    return element.library.uri.toString() == libraryUri;
  }

  /// {@macro jetleaf_tools_contract_root}
  @override
  List<Object?> equalizedProperties() => [name, libraryUri];
}

/// {@template jetleaf_tools_repository_contract_roots}
/// Well-known repository roots shipped by `jetleaf_data`.
///
/// Keeping them in one namespace means the resolver, the writer and tests use
/// the same canonical identities instead of repeating string literals.
///
/// Each entry points at the library that declares the contract, not at the
/// `repository.dart` barrel. This matters because a contract's
/// `InterfaceElement.library` is its declaring library; matching the barrel
/// would only ever find `Repository<T, ID>` itself, and the most specific root
/// would be lost.
///
/// ### Available roots
/// | Constant | Contract |
/// | --- | --- |
/// | [REPOSITORY] | `Repository<T, ID>` |
/// | [CRUD_REPOSITORY] | `CrudRepository<T, ID>` |
/// | [LIST_CRUD_REPOSITORY] | `ListCrudRepository<T, ID>` |
/// | [PAGING_AND_SORT_REPOSITORY] | `PagingAndSortRepository<T, ID>` |
/// | [LIST_PAGING_AND_SORT_REPOSITORY] | `ListPagingAndSortRepository<T, ID>` |
/// | [JETLEAF_REPOSITORY] | `JetleafRepository<T, ID>` |
///
/// ### Example
/// ```dart
/// final resolution = resolver.resolve(
///   element,
///   typeSystem: typeSystem,
///   roots: RepositoryContractRoots.ALL,
/// );
/// ```
/// {@endtemplate}
abstract final class RepositoryContractRoots {
  /// The root contract `Repository<T, ID>`.
  ///
  /// Declared directly in the public barrel library.
  static const ContractRoot REPOSITORY = ContractRoot(
    name: 'Repository',
    libraryUri: 'package:jetleaf_data/repository.dart',
  );

  /// The CRUD contract `CrudRepository<T, ID>`.
  static const ContractRoot CRUD_REPOSITORY = ContractRoot(
    name: 'CrudRepository',
    libraryUri: 'package:jetleaf_data/src/repository/crud_repository.dart',
  );

  /// The list CRUD contract `ListCrudRepository<T, ID>`.
  static const ContractRoot LIST_CRUD_REPOSITORY = ContractRoot(
    name: 'ListCrudRepository',
    libraryUri: 'package:jetleaf_data/src/repository/crud_repository.dart',
  );

  /// The paging and sorting contract `PagingAndSortRepository<T, ID>`.
  static const ContractRoot PAGING_AND_SORT_REPOSITORY = ContractRoot(
    name: 'PagingAndSortRepository',
    libraryUri: 'package:jetleaf_data/src/repository/paging_and_sort_repository.dart',
  );

  /// The list paging and sorting contract `ListPagingAndSortRepository<T, ID>`.
  static const ContractRoot LIST_PAGING_AND_SORT_REPOSITORY = ContractRoot(
    name: 'ListPagingAndSortRepository',
    libraryUri: 'package:jetleaf_data/src/repository/paging_and_sort_repository.dart',
  );

  /// The flagship contract `JetleafRepository<T, ID>`.
  static const ContractRoot JETLEAF_REPOSITORY = ContractRoot(
    name: 'JetleafRepository',
    libraryUri: 'package:jetleaf_data/src/repository/jetleaf_repository.dart',
  );

  /// Every known root, ordered from least to most specific.
  ///
  /// Passed to resolution when no custom root set is needed. Specificity is
  /// resolved by the type system, not by this order.
  static const List<ContractRoot> ALL = [
    REPOSITORY,
    CRUD_REPOSITORY,
    LIST_CRUD_REPOSITORY,
    PAGING_AND_SORT_REPOSITORY,
    LIST_PAGING_AND_SORT_REPOSITORY,
    JETLEAF_REPOSITORY,
  ];
}

/// {@template jetleaf_tools_repository_contract_resolution}
/// Outcome of resolving one repository contract declaration.
///
/// The result is all-or-nothing: either [model] is complete and [isValid] is
/// true, or resolution failed and [diagnostics] explains why. Consumers must
/// never try to use a model alongside error diagnostics.
///
/// ### Reading the result
/// ```dart
/// final resolution = resolver.resolve(element, typeSystem: typeSystem);
///
/// if (!resolution.isValid) {
///   for (final diagnostic in resolution.diagnostics) {
///     print(diagnostic.format());
///   }
///   return;
/// }
///
/// final model = resolution.model!;
/// ```
///
/// Warnings may accompany a valid model; any error means [model] is `null`.
/// {@endtemplate}
final class RepositoryContractResolution with EqualsAndHashCode {
  /// The complete model, or `null` when resolution failed.
  ///
  /// Non-null only when no error diagnostic was produced.
  final RepositoryContractModel? model;

  /// Diagnostics collected during resolution.
  ///
  /// May contain warnings alongside a successful model; any
  /// [RepositoryDiagnosticSeverity.error] means [model] is `null`.
  final List<RepositoryDiagnostic> diagnostics;

  /// {@macro jetleaf_tools_repository_contract_resolution}
  const RepositoryContractResolution({
    this.model,
    this.diagnostics = const [],
  });

  /// Whether a complete model was produced without errors.
  ///
  /// Uses `Iterable.noneMatch` so warnings are tolerated while any error
  /// blocks the result.
  bool get isValid =>
    model != null &&
    diagnostics.noneMatch((diagnostic) => diagnostic.severity == RepositoryDiagnosticSeverity.error);

  /// {@macro jetleaf_tools_repository_contract_resolution}
  @override
  List<Object?> equalizedProperties() => [model, diagnostics];
}

/// {@template jetleaf_tools_repository_contract_resolver}
/// Resolves a repository contract declaration into a complete model or a list
/// of diagnostics.
///
/// Implementations use the analyzer element model, so supertype chains,
/// generic substitution, imports and mixins are resolved by the analyzer
/// rather than by matching source text. Implementations must never return a
/// partially valid model.
///
/// ### Example
/// ```dart
/// const resolver = DefaultRepositoryContractResolver();
/// final resolution = resolver.resolve(
///   classElement,
///   typeSystem: resolvedUnit.typeSystem,
/// );
/// ```
///
/// ### Guarantees
/// - The model is either complete or absent; there is no partial model.
/// - Diagnostics carry the supplied source location.
/// - Resolution is pure and deterministic: no I/O, same inputs → same result.
///
/// ### See also
/// - [RepositoryContractRoots] for the default root set.
/// - [RepositoryContractModel] for the resolved shape.
/// {@endtemplate}
abstract interface class RepositoryContractResolver {
  /// Resolves [element].
  ///
  /// [typeSystem] belongs to the resolved unit that produced [element] and is
  /// used to decide type equivalence. [roots] lists the contracts that mark a
  /// declaration as a repository. [location] is attached to every diagnostic
  /// so build output points at the declaration.
  ///
  /// Returns a [RepositoryContractResolution]: a complete model when the
  /// declaration is a well-formed repository contract, otherwise diagnostics
  /// with no model.
  RepositoryContractResolution resolve(ClassElement element, {
    required TypeSystem typeSystem,
    List<ContractRoot> roots = RepositoryContractRoots.ALL,
    SourceLocation? location,
  });
}