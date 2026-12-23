// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

import '../../core/configuration/data_configurer.dart';
import './dialect_contributor.dart';
import './dialect_registry.dart';

/// {@template jetleaf_dialect_contributor_configurer}
/// [DataConfigurer] that applies every registered [DialectContributor] pod to
/// the application's [ConfigurableDialectRegistry].
///
/// It is the bridge between the dialect SPI and the data configuration hooks.
/// An engine package registers its contributor as an ordinary pod
/// (`@Pod`/`@Component`); the data auto-configuration collects them into this
/// configurer, and the repository context runs it at startup through
/// [configureDialects]. The engine therefore plugs in without importing or
/// modifying `jetleaf_data`.
///
/// ### Contract and invariants
/// - Contributors are applied in the order supplied, so URL patterns keep the
///   registration order the contributors choose.
/// - Applying the same contributor twice is allowed: dialect names are
///   replaced, while URL patterns are appended again.
/// - The configurer never resolves a dialect while applying contributors,
///   because another contributor may not have registered it yet.
///
/// ### See Also
/// - [DataConfigurer]
/// - [DialectContributor]
/// - [ConfigurableDialectRegistry]
/// {@endtemplate}
final class DialectContributorConfigurer extends DataConfigurer {
  /// {@template jetleaf_dialect_contributor_configurer_class}
  /// Reflective [Class] handle for [DialectContributorConfigurer].
  ///
  /// [Class] is Jetleaf's mirror-free type descriptor, scoped here to
  /// [PackageNames.DATA] like the rest of the data family.
  /// {@endtemplate}
  static final Class<DialectContributorConfigurer> CLASS =
      Class<DialectContributorConfigurer>(null, PackageNames.DATA);

  /// {@template jetleaf_dialect_contributor_configurer_contributors}
  /// The contributors applied by [configureDialects], in order.
  ///
  /// The list is an unmodifiable copy of the iterable passed to the
  /// constructor, so later changes to the source do not affect this
  /// configurer.
  /// {@endtemplate}
  final List<DialectContributor> _contributors;

  /// {@template jetleaf_dialect_contributor_configurer_constructor}
  /// Creates a configurer that applies [contributors].
  ///
  /// ### Parameters
  /// - [contributors]: the contributors to apply, in order. An empty iterable
  ///   is allowed and makes [configureDialects] a no-op.
  /// {@endtemplate}
  DialectContributorConfigurer(Iterable<DialectContributor> contributors)
    : _contributors = List<DialectContributor>.unmodifiable(contributors);

  /// {@template jetleaf_dialect_contributor_configurer_get_contributors}
  /// Returns the contributors this configurer applies, in order.
  ///
  /// ### Returns
  /// An unmodifiable list; it is never `null` and may be empty.
  /// {@endtemplate}
  List<DialectContributor> getContributors() => _contributors;

  @override
  void configureDialects(ConfigurableDialectRegistry registry) {
    for (final contributor in _contributors) {
      registry.registerContributor(contributor);
    }
  }
}
