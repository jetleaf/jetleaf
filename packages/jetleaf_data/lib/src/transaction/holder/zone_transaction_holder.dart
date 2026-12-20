// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'dart:async';

import 'package:jetleaf_core/lang.dart';

import '../status/transaction_context.dart';

/// {@template jetleaf_zone_transaction_holder}
/// Zone-scoped holder for the **ambient [TransactionContext]**.
///
/// Binds active database transactions to Dart's [Zone] hierarchy so concurrent
/// asynchronous operations within the same isolate remain completely isolated,
/// and `Propagation.requiresNew` / `Propagation.notSupported` can suspend or
/// shadow outer transactions by forking a child [Zone].
///
/// The holder is a namespace of static helpers, not an object you instantiate:
/// the current context lives in a zone value keyed by a private [Symbol], and
/// every lookup walks the current zone's parent chain. Because `Future`
/// continuations run in the zone that created them, a transaction started for
/// one request never leaks into a sibling request running concurrently on the
/// same isolate.
///
/// ### Contract and invariants
/// - [getCurrent] returns the nearest context bound in the current zone chain,
///   or `null` when none is bound.
/// - [run] and [runSync] always fork a new zone, even when [context] is `null`;
///   the forked zone shadows any outer context for the duration of `body`.
/// - [hasActiveTransaction] is exactly `getCurrent() != null`.
/// - The context is restored automatically when the forked zone finishes; no
///   manual cleanup is required.
///
/// ### Notes
/// The binding is per zone, not per isolate or per thread, so code that escapes
/// the zone (for example a detached timer created outside it) will not see the
/// transaction. Keep all work that must join the transaction inside `body`.
///
/// ### See Also
/// - [TransactionContext]
/// - [ZoneTransactionHolder.run]
/// - [ZoneTransactionHolder.runWithout]
/// - [ZoneTransactionHolder.runSync]
/// {@endtemplate}
final class ZoneTransactionHolder {
  /// {@template zone_transaction_holder_class}
  /// Reflective [Class] handle for [ZoneTransactionHolder].
  ///
  /// A [Class] descriptor is JetLeaf's runtime representation of a Dart type:
  /// it carries the type's name, package and generic information so the
  /// container, reflection utilities and type converters can reason about a
  /// type without a live instance. This handle describes the holder class and
  /// is registered under [PackageNames.DATA].
  ///
  /// The holder is a static utility, so the handle is used only for
  /// introspection and registration; it is never used to create an instance.
  ///
  /// ### See Also
  /// - [Class]
  /// - [PackageNames]
  /// {@endtemplate}
  static final Class<ZoneTransactionHolder> CLASS = Class<ZoneTransactionHolder>(null, PackageNames.DATA);

  /// {@template zone_transaction_holder_transaction_key}
  /// The zone-value key under which a [TransactionContext] is stored.
  ///
  /// A [Symbol] is used instead of a string so the key cannot collide with
  /// unrelated zone values and cannot be forged by name from outside this
  /// library. Every read ([getCurrent]) and every write ([run], [runSync])
  /// goes through this single key, which is why the binding is consistent
  /// across the async and sync entry points.
  ///
  /// ### Notes
  /// The symbol is private to this library; callers should treat the binding
  /// as opaque and use the holder's methods instead.
  /// {@endtemplate}
  static const Symbol _transactionKey = #jetleaf_zone_transaction;

  /// {@template zone_transaction_holder_constructor}
  /// Prevents instantiation of this static-only holder.
  ///
  /// All functionality is exposed through static members, so the constructor
  /// is private and named. Subclassing is also impossible because the class is
  /// `final`; the holder exists purely as a namespace.
  ///
  /// ### Notes
  /// There is no public factory. Use the static methods directly.
  /// {@endtemplate}
  const ZoneTransactionHolder._();

  /// {@template zone_transaction_holder_get_current}
  /// Returns the [TransactionContext] bound to the current [Zone], or `null`
  /// when no transaction is active.
  ///
  /// The lookup reads the zone value stored under the holder's private key.
  /// Because zone values are inherited from parent zones, the result is the
  /// nearest (innermost) context in the current chain: a forked zone with its
  /// own binding shadows any outer transaction.
  ///
  /// ### Returns
  /// The active [TransactionContext], or `null` when neither the current zone
  /// nor any ancestor has a transaction bound.
  ///
  /// ### See Also
  /// - [hasActiveTransaction]
  /// - [run]
  /// {@endtemplate}
  static TransactionContext? getCurrent() => Zone.current[_transactionKey] as TransactionContext?;

  /// {@template zone_transaction_holder_has_active_transaction}
  /// Returns `true` if a [TransactionContext] is bound to the current [Zone].
  ///
  /// This is a convenience predicate over [getCurrent] for callers that only
  /// need to branch on whether a transaction is active, such as propagation
  /// checks that must decide between joining and starting a transaction.
  ///
  /// ### Returns
  /// `true` when [getCurrent] is non-`null`, otherwise `false`.
  ///
  /// ### See Also
  /// - [getCurrent]
  /// {@endtemplate}
  static bool hasActiveTransaction() => getCurrent() != null;

  /// {@template zone_transaction_holder_run}
  /// Executes [body] inside a forked [Zone] bound to [context] (or shadowing
  /// any outer transaction when [context] is `null`).
  ///
  /// The forked zone stores [context] under the holder's private key and runs
  /// [body] in it, so every async continuation created inside [body] can read
  /// the same context through [getCurrent]. Passing `null` does not remove the
  /// key; it binds `null`, which deliberately hides an outer transaction while
  /// [body] runs. This is how non-transactional or suspended executions are
  /// isolated from the surrounding transaction.
  ///
  /// ### Parameters
  /// - [context]: the transaction context to expose, or `null` to run with no
  ///   visible transaction.
  /// - [body]: the asynchronous work to execute inside the forked zone.
  ///
  /// ### Returns
  /// A future completing with `body`'s result or error. The zone binding lasts
  /// for the duration of that future and is then discarded.
  ///
  /// ### Example
  /// ```dart
  /// final result = await ZoneTransactionHolder.run(context, () async {
  ///   return repository.save(entity);
  /// });
  /// ```
  ///
  /// ### See Also
  /// - [runWithout]
  /// - [runSync]
  /// {@endtemplate}
  static Future<T> run<T>(TransactionContext? context, Future<T> Function() body) {
    return Zone.current.fork(zoneValues: {_transactionKey: context}).run(body);
  }

  /// {@template zone_transaction_holder_run_without}
  /// Executes [body] inside a forked [Zone] with no active transaction.
  ///
  /// Shorthand for `run(null, body)`. It shadows any outer transaction for the
  /// duration of [body], which is useful for `Propagation.notSupported` or for
  /// code that must not accidentally enlist in an ambient transaction.
  ///
  /// ### Parameters
  /// - [body]: the asynchronous work to execute without a visible transaction.
  ///
  /// ### Returns
  /// A future completing with `body`'s result or error.
  ///
  /// ### See Also
  /// - [run]
  /// {@endtemplate}
  static Future<T> runWithout<T>(Future<T> Function() body) => run(null, body);

  /// {@template zone_transaction_holder_run_sync}
  /// Synchronous variant of [run].
  ///
  /// Forks a zone bound to [context] and invokes [body] directly, returning its
  /// value. Use it when the work is synchronous but still needs the ambient
  /// context, for example a callback that reads [getCurrent] without awaiting
  /// anything.
  ///
  /// If [body] returns a `Future`, the binding still applies to continuations
  /// created inside it, but this method does not await them: it returns the
  /// future as the value of type [T].
  ///
  /// ### Parameters
  /// - [context]: the transaction context to expose, or `null` to shadow an
  ///   outer transaction.
  /// - [body]: the synchronous work to execute inside the forked zone.
  ///
  /// ### Returns
  /// Whatever [body] returns, with the zone binding active during its
  /// execution.
  ///
  /// ### See Also
  /// - [run]
  /// {@endtemplate}
  static T runSync<T>(TransactionContext? context, T Function() body) {
    return Zone.current.fork(zoneValues: {_transactionKey: context}).run(body);
  }
}
