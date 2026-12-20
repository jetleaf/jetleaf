import '../query/query_method.dart';

/// {@template jetleaf_repository_query_lookup_strategy}
/// Decides how a repository query method is executed.
///
/// A repository query method is a method on a repository contract that is
/// neither a CRUD operation nor an object method: it either carries a `@Query`
/// statement or has a name that encodes a query (`findByNameAndAge`). This
/// strategy is the single hook that chooses between those two paths, so an
/// application can change the precedence without rewriting the repository.
///
/// By default the decision comes from the method metadata: `@Query` means
/// [QueryExecution.declared], otherwise the name is parsed as a derived query.
/// A custom strategy can change that precedence, for example to prefer derived
/// parsing over a declared statement, or to route certain methods elsewhere.
///
/// The decision is taken per invocation, inside the repository proxy, after
/// CRUD dispatch and after the method has been analyzed into a [QueryMethod].
/// The strategy therefore only chooses between the query paths; it cannot turn
/// a CRUD call into a query or change the analyzed method.
///
/// ### Contract and invariants
/// - [resolve] receives an already analyzed [QueryMethod], never a raw method.
/// - The result only selects a path: [QueryExecution.declared] runs the
///   `@Query` statement and [QueryExecution.derived] parses the method name.
/// - Returning [QueryExecution.declared] for a method without `@Query` is
///   rejected by the repository proxy.
/// - Returning [QueryExecution.derived] for a method that has a `@Query` is
///   allowed; the statement is ignored and the name is parsed on demand.
///
/// ### Notes
/// - The proxy calls [resolve] once for every intercepted query invocation, so
///   an implementation should be cheap and free of side effects it does not
///   intend to repeat.
/// - The strategy is read from the repository factory when the proxy is built;
///   it is not consulted for CRUD methods.
///
/// ### Example
/// ```dart
/// final class PreferDerived implements RepositoryQueryLookupStrategy {
///   const PreferDerived();
///
///   @override
///   QueryExecution resolve(QueryMethod method, QueryExecution defaultExecution) {
///     return method.getName().startsWith('search')
///         ? QueryExecution.derived
///         : defaultExecution;
///   }
/// }
/// ```
///
/// ### See Also
/// - [DefaultRepositoryQueryLookupStrategy]
/// - [QueryMethod]
/// - [QueryExecution]
/// {@endtemplate}
abstract interface class RepositoryQueryLookupStrategy {
  /// {@template jetleaf_query_lookup_strategy_resolve}
  /// Chooses the execution for [method].
  ///
  /// [defaultExecution] is the framework's decision, read from
  /// [QueryMethod.getExecution]: [QueryExecution.declared] when the method
  /// carries `@Query`, [QueryExecution.derived] otherwise. Return it unchanged
  /// to keep that behavior, or return another [QueryExecution] to override it.
  ///
  /// The repository proxy calls this after CRUD dispatch and after it has
  /// analyzed the method, so the strategy cannot change how a CRUD operation
  /// runs. Implementations must return a value for every input; there is no
  /// "no opinion" result other than returning [defaultExecution].
  ///
  /// ### Parameters
  /// - [method]: the analyzed method, with its declared query, parsed tree and
  ///   execution mode. A declared method has a non-null
  ///   [QueryMethod.getDeclaredQuery] and a `null` [QueryMethod.getTree]; a
  ///   derived method is the reverse.
  /// - [defaultExecution]: the mode the framework selected for [method], equal
  ///   to [QueryMethod.getExecution].
  ///
  /// ### Returns
  /// The mode to execute: [QueryExecution.declared] runs the `@Query`
  /// statement, [QueryExecution.derived] parses and runs the method name.
  ///
  /// ### Throws
  /// This method does not throw. The repository proxy raises
  /// `QueryDerivationException` afterwards when:
  /// - the result is [QueryExecution.declared] but [method] has no `@Query`;
  /// - the result is [QueryExecution.derived] and the method name cannot be
  ///   parsed as a derived query.
  ///
  /// ### Example
  /// ```dart
  /// final class AlwaysDerived implements RepositoryQueryLookupStrategy {
  ///   const AlwaysDerived();
  ///
  ///   @override
  ///   QueryExecution resolve(QueryMethod method, QueryExecution defaultExecution) {
  ///     return QueryExecution.derived;
  ///   }
  /// }
  /// ```
  /// {@endtemplate}
  QueryExecution resolve(QueryMethod method, QueryExecution defaultExecution);
}

/// {@template jetleaf_default_repository_query_lookup_strategy}
/// A [RepositoryQueryLookupStrategy] that keeps the framework's decision.
///
/// [resolve] returns its `defaultExecution` argument unchanged, so a repository
/// configured with this strategy behaves as if no strategy were set: a `@Query`
/// method runs as declared and every other method runs as derived.
///
/// It is the explicit no-op value for APIs that accept an optional strategy,
/// such as the repository factory. Those APIs default to `null`, which the
/// proxy treats the same way; use this class when you want to pass a non-null
/// strategy that states the intent. The class is `final`, so compose another
/// strategy by delegation instead of extending it.
///
/// ### See Also
/// - [RepositoryQueryLookupStrategy]
/// - [QueryExecution]
/// {@endtemplate}
final class DefaultRepositoryQueryLookupStrategy implements RepositoryQueryLookupStrategy {
  /// {@template jetleaf_default_query_lookup_strategy_constructor}
  /// Creates a stateless strategy that keeps the framework's decision.
  ///
  /// The instance holds no configuration; every call to [resolve] returns its
  /// `defaultExecution` argument. The constructor is `const`, so a single
  /// canonical instance is enough and can be shared across repositories.
  ///
  /// ### Example
  /// ```dart
  /// const strategy = DefaultRepositoryQueryLookupStrategy();
  ///
  /// final factory = RepositoryFactorySupport(
  ///   client: databaseClient,
  ///   queryLookupStrategy: strategy,
  /// );
  /// ```
  /// {@endtemplate}
  const DefaultRepositoryQueryLookupStrategy();

  @override
  QueryExecution resolve(QueryMethod method, QueryExecution defaultExecution) =>
      defaultExecution;
}
