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

import 'package:jetleaf_core/lang.dart';

import '../../exception/data_access_exception.dart';
import '../template/database_exception_translator.dart';
import 'package:meta/meta.dart';

/// {@template jetleaf_driver_exception_translator}
/// Driver-level extension of [DatabaseExceptionTranslator].
///
/// It refines the translator concept with a [supports] probe so a
/// [TranslatorRegistry] can pick the right translator for an error instead of
/// having every translator inspect every error. A driver registers one
/// translator per error family and returns `true` from [supports] only for the
/// errors it understands.
///
/// ### Contract and invariants
/// - [supports] is a pure predicate and performs no I/O.
/// - [translate] must honour the inherited contract: pass an existing
///   [DataAccessException] through unchanged and preserve the cause.
/// - A translator whose [supports] returns `false` for an error is never asked
///   to translate it by the registry.
///
/// ### See Also
/// - [DatabaseExceptionTranslator]
/// - [TranslatorRegistry]
/// - [DefaultDatabaseExceptionTranslator]
/// {@endtemplate}
abstract interface class DriverExceptionTranslator implements DatabaseExceptionTranslator {
  /// {@template jetleaf_driver_exception_translator_class}
  /// Reflective [Class] handle for [DriverExceptionTranslator].
  ///
  /// [Class] is JetLeaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the translator SPI to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<DriverExceptionTranslator> CLASS = Class<DriverExceptionTranslator>(null, PackageNames.DATA);

  /// {@template jetleaf_driver_exception_translator_supports}
  /// Reports whether this translator understands [error].
  ///
  /// Implementations typically match on the driver's exception type or on
  /// structured error codes, not on human-readable messages. The registry
  /// calls it before [translate], so a cheap exact check is preferable.
  ///
  /// ### Parameters
  /// - [error]: the raw driver error or exception.
  ///
  /// ### Returns
  /// `true` when [translate] is meaningful for [error].
  /// {@endtemplate}
  bool supports(Object error);
}

/// {@template jetleaf_translator_registry}
/// Ordered collection of [DriverExceptionTranslator]s with a fallback.
///
/// [translate] walks the registered translators in order and uses the first
/// one whose [DriverExceptionTranslator.supports] accepts the error. When none
/// matches it delegates to the fallback translator, which defaults to
/// [DefaultDatabaseExceptionTranslator]. This keeps driver-specific knowledge
/// in the drivers while guaranteeing a [DataAccessException] for every input.
///
/// The registry is immutable: [register] returns a new registry with the
/// translator appended, so a registry can be shared safely.
///
/// ### Usage Example
/// ```dart
/// final registry = TranslatorRegistry()
///     .register(const PostgresExceptionTranslator())
///     .register(const MySqlExceptionTranslator());
/// final exception = registry.translate(error, sql: 'SELECT 1');
/// ```
///
/// ### Contract and invariants
/// - First match wins; registration order is significant.
/// - The fallback is always consulted when no translator matches.
/// - Equality is value-based over the translators and the fallback.
///
/// ### See Also
/// - [DriverExceptionTranslator]
/// - [DatabaseExceptionTranslator]
/// {@endtemplate}
@internal
final class TranslatorRegistry with EqualsAndHashCode {
  /// {@template jetleaf_translator_registry_class}
  /// Reflective [Class] handle for [TranslatorRegistry].
  ///
  /// [Class] is JetLeaf's runtime type descriptor carrying
  /// [PackageNames.DATA]; it identifies the registry to the container and
  /// reflection utilities.
  /// {@endtemplate}
  static final Class<TranslatorRegistry> CLASS = Class<TranslatorRegistry>(null, PackageNames.DATA);

  /// {@template jetleaf_translator_registry_translators}
  /// Driver translators in priority order.
  ///
  /// The constructor copies them into an unmodifiable list; [translate] and
  /// [canTranslate] walk it from first to last, and [register] returns a new
  /// registry with one more entry. Returned by [getTranslators].
  /// {@endtemplate}
  final List<DriverExceptionTranslator> _translators;

  /// {@template jetleaf_translator_registry_fallback}
  /// Translator used when no entry in [_translators] matches.
  ///
  /// Defaults to [DefaultDatabaseExceptionTranslator], which accepts every
  /// error, so [translate] always returns a [DataAccessException]. Returned by
  /// [getFallback].
  /// {@endtemplate}
  final DatabaseExceptionTranslator _fallback;

  /// {@template jetleaf_translator_registry_constructor}
  /// Creates a registry.
  ///
  /// ### Parameters
  /// - [translators]: driver translators, tried in order. Copied into an
  ///   unmodifiable list. Defaults to none.
  /// - [fallback]: translator used when none matches. Defaults to
  ///   [DefaultDatabaseExceptionTranslator].
  /// {@endtemplate}
  TranslatorRegistry({
    List<DriverExceptionTranslator> translators = const [],
    DatabaseExceptionTranslator fallback = const DefaultDatabaseExceptionTranslator(),
  })  : _translators = List.unmodifiable(translators),
        _fallback = fallback;

  /// {@template jetleaf_translator_registry_translate}
  /// Translates [error] with the first matching translator, or the fallback.
  ///
  /// ### Parameters
  /// - [error]: the raw driver error or exception.
  /// - [sql]: the failing statement, when known.
  /// - [parameters]: the bound values, when known.
  ///
  /// ### Returns
  /// A [DataAccessException]; never `null`.
  ///
  /// ### Contract and invariants
  /// Translators are tried in registration order and the first whose
  /// [DriverExceptionTranslator.supports] is `true` handles the error.
  /// {@endtemplate}
  DataAccessException translate(Object error, {String? sql, List<Object?>? parameters}) {
    for (final translator in _translators) {
      if (translator.supports(error)) {
        return translator.translate(error, sql: sql, parameters: parameters);
      }
    }
    return _fallback.translate(error, sql: sql, parameters: parameters);
  }

  /// {@template jetleaf_translator_registry_can_translate}
  /// Reports whether a registered translator claims [error].
  ///
  /// It does not consider the fallback, which accepts every error, so it
  /// answers "is there driver-specific handling for this error?".
  ///
  /// ### Parameters
  /// - [error]: the raw driver error or exception.
  ///
  /// ### Returns
  /// `true` when some registered translator supports [error].
  /// {@endtemplate}
  bool canTranslate(Object error) => _translators.any((translator) => translator.supports(error));

  /// {@template jetleaf_translator_registry_register}
  /// Returns a new registry with [translator] appended.
  ///
  /// The receiver is unchanged, which makes registries safe to share and
  /// extend incrementally. The appended translator has lower priority than
  /// the existing ones because the first match wins.
  ///
  /// ### Parameters
  /// - [translator]: the translator to append.
  ///
  /// ### Returns
  /// A new registry with the same fallback and one more translator.
  /// {@endtemplate}
  TranslatorRegistry register(DriverExceptionTranslator translator) => TranslatorRegistry(
    translators: [..._translators, translator],
    fallback: _fallback,
  );

  /// {@template jetleaf_translator_registry_get_translators}
  /// Returns the registered translators in priority order.
  ///
  /// ### Returns
  /// An unmodifiable list; empty when none were registered.
  /// {@endtemplate}
  List<DriverExceptionTranslator> getTranslators() => _translators;

  /// {@template jetleaf_translator_registry_get_fallback}
  /// Returns the translator used when no registered one matches.
  ///
  /// ### Returns
  /// The fallback supplied at construction; never `null`.
  ///
  /// ### See Also
  /// - [getTranslators]
  /// {@endtemplate}
  DatabaseExceptionTranslator getFallback() => _fallback;

  @override
  List<Object?> equalizedProperties() => [_translators, _fallback];
}