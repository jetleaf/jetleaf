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

/// {@template jetleaf_plugin_package_graph_service}
/// Package ownership queries for the packages resolved by a build.
///
/// The graph is built from the package configuration, so it answers "which
/// package owns this file?" and "where is this package?" without touching the
/// analyzer. Registrars use it to place generated files next to the package
/// they describe and to attribute declarations to their owning package.
///
/// ### Example
/// ```dart
/// final owner = context.readPackages().resolvePackageName(file.path);
/// final root = context.readPackages().resolvePackageRoot('my_app');
/// ```
///
/// ### See Also
/// - `PluginFileSet`
/// - `PluginContext.readPackages`
/// {@endtemplate}
abstract interface class PackageGraphService {
  /// {@template jetleaf_plugin_package_graph_service_class}
  /// Reflective [Class] handle for [PackageGraphService].
  ///
  /// [Class] is the framework's reified type descriptor. This constant lets
  /// code identify the package graph service as a type - for lookups, logging
  /// and reflective dispatch - without an instance. [PackageNames.PLUGIN]
  /// records the package that declares it.
  ///
  /// ### See Also
  /// - [PackageGraphService]
  /// {@endtemplate}
  static final Class<PackageGraphService> CLASS =
      Class<PackageGraphService>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_package_graph_service_resolve_root}
  /// Returns the root URI of [packageName].
  ///
  /// The URI points at the package directory as recorded by the package
  /// configuration, so it can be used to build paths to files inside the
  /// package.
  ///
  /// ### Parameters
  /// - [packageName]: the pub-style package name to look up.
  ///
  /// ### Returns
  /// The root [Uri], or `null` when the package is not part of the build.
  /// {@endtemplate}
  Uri? resolvePackageRoot(String packageName);

  /// {@template jetleaf_plugin_package_graph_service_resolve_name}
  /// Returns the package owning [path].
  ///
  /// Ownership is decided by longest matching root, so a file inside a nested
  /// package is attributed to the nested package rather than to the root that
  /// contains it.
  ///
  /// ### Parameters
  /// - [path]: the file path to attribute.
  ///
  /// ### Returns
  /// The owning package name, or `null` when the path belongs to no known
  /// package.
  /// {@endtemplate}
  String? resolvePackageName(String path);

  /// {@template jetleaf_plugin_package_graph_service_read_names}
  /// Returns every known package name, sorted.
  ///
  /// The list is the complete key set of the graph - the root package plus its
  /// dependencies - and is useful for iterating over packages or for checking
  /// whether a name is known at all.
  ///
  /// ### Returns
  /// A sorted list of package names; empty when the graph has no packages.
  /// {@endtemplate}
  List<String> readPackageNames();
}
