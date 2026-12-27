import 'package:jetleaf_core/lang.dart';

import '../contract/repository_contract_model.dart';
import '../contract/repository_diagnostic.dart';

/// {@template jetleaf_data_repository_source_emission}
/// Result of emitting source for one repository contract.
///
/// The result is all-or-nothing like `RepositoryContractResolution`: either
/// [source] is complete and [isValid] is true, or emission failed and
/// [diagnostics] explains why. A caller must never write [source] to disk
/// unless [isValid] is true.
///
/// Equality and `hashCode` come from [EqualsAndHashCode] over
/// [equalizedProperties], so emissions can be compared in tests and caches.
/// {@endtemplate}
final class RepositorySourceEmission with EqualsAndHashCode {
  /// Generated Dart source, or `null` when emission failed.
  ///
  /// Non-null only when every member of the contract could be reproduced
  /// faithfully.
  final String? source;

  /// Name of the generated implementation class.
  ///
  /// Recorded even when emission fails so diagnostics can name the class that
  /// would have been produced.
  final String implementationClassName;

  /// Diagnostics collected during emission.
  ///
  /// Any entry with [RepositoryDiagnosticSeverity.error] means [source] is
  /// `null`; warnings may accompany a successful emission.
  final List<RepositoryDiagnostic> diagnostics;

  /// {@macro jetleaf_data_repository_source_emission}
  const RepositorySourceEmission({
    required this.implementationClassName,
    this.source,
    this.diagnostics = const [],
  });

  /// Whether source was produced without errors.
  ///
  /// True only when [source] is non-null and no diagnostic has
  /// [RepositoryDiagnosticSeverity.error] severity. Warnings do not make an
  /// emission invalid.
  bool get isValid => source != null && diagnostics.noneMatch((diagnostic) => diagnostic.severity == RepositoryDiagnosticSeverity.error);

  /// {@macro jetleaf_data_repository_source_emission}
  @override
  List<Object?> equalizedProperties() => [
    source,
    implementationClassName,
    diagnostics,
  ];
}

/// {@template jetleaf_data_repository_source_emitter}
/// Emits a concrete repository implementation for a resolved contract.
///
/// The emitter is the code-generation half of the repository pipeline: it
/// receives a fully resolved [RepositoryContractModel] and returns Dart source
/// for a class that can be registered as a pod and dispatched through the
/// existing repository executor.
///
/// Implementations are replaceable so the generated Dart shape can evolve
/// (methods, mixin, delegate) without changing the AOT writer. The default
/// implementation emits:
///
/// - a concrete class extending `JetleafRepository<Entity, Id>`, which
///   inherits CRUD, paging and the query helpers, or extending the contract
///   itself when it is an extendable abstract class with default methods;
/// - `implements <Contract>`, so the class satisfies the user's declaration;
/// - `Interceptable`, so the interceptor dispatcher is attached without a
///   wrapper proxy;
/// - `ClassGettable<Contract>`, so the logical contract stays visible to
///   diagnostics while dispatch targets the generated class;
/// - one override per abstract query method, routed through `when(...)` and
///   `query()` / `queryList()` / `querySet()` / `queryIterable()`, or
///   `queryStream()` for methods that return a `Stream`.
///
/// Implementations must be pure: no filesystem access, no global state, and
/// deterministic output for the same model and library URI.
/// {@endtemplate}
abstract interface class RepositorySourceEmitter {
  /// Emits an implementation of [model].
  ///
  /// [implementationLibraryUri] is the `package:` URI of the generated file;
  /// it is used for reflection metadata (`Class.fromQualifiedName`), not for
  /// writing the file.
  ///
  /// Returns a [RepositorySourceEmission]. A contract that cannot be emitted
  /// faithfully produces diagnostics with no source rather than a partial
  /// class.
  RepositorySourceEmission emit({
    required RepositoryContractModel model,
    required String implementationLibraryUri,
  });
}