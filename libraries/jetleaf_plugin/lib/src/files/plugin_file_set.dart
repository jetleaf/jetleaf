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

import 'dart:io';

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_plugin_file_set}
/// The source files and package metadata available to an extension.
///
/// This is the read-only view behind `PluginContext.readFiles`. It gathers the
/// Dart sources discovered for the project and its dependencies together with
/// the package graph needed to interpret them: which package each file belongs
/// to and where each package's root lives. Extensions use it to select files to
/// inspect, to resolve `package:` URIs, and to attribute a declaration to the
/// package that owns it.
///
/// The SPI declares the view, while the host's discovered-files model
/// implements it, so extensions depend on this interface instead of the tool
/// package that performs discovery.
///
/// ### Contract and invariants
/// - [packageUris] maps every known package name to its root URI.
/// - [packageNames] maps a file path to the package that owns it; a path that
///   was not recorded has no entry.
/// - [getAnalyzableDartFiles] returns only real Dart sources, excluding
///   generated and build output.
/// - [getGeneratedDataProxyFiles] is the exception: generated proxy sources
///   (data repositories and interception proxies) are excluded from analysis
///   but still returned here for registration.
///
/// ### See Also
/// - `PluginContext.readFiles`
/// - `PackageGraphService`
/// - `DiscoveredFiles`
/// {@endtemplate}
abstract interface class PluginFileSet {
  /// {@template jetleaf_plugin_file_set_class}
  /// Reflective [Class] handle for [PluginFileSet].
  ///
  /// A [Class] descriptor is the runtime representation of a Dart type: its
  /// name, the package that declares it ([PackageNames.PLUGIN]) and its generic
  /// information. The framework's reflection layer keys type registries by
  /// these descriptors, so a stable handle lets code refer to the interface
  /// without building a new descriptor each time.
  ///
  /// The handle is created lazily on first access and reused afterwards. It
  /// carries no link declaration and uses the current protection domain.
  ///
  /// ### See Also
  /// - [Class]
  /// {@endtemplate}
  static final Class<PluginFileSet> CLASS = Class<PluginFileSet>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_file_set_package_uris}
  /// Package roots by package name.
  ///
  /// The key is the package name as it appears in `package:` imports; the value
  /// is the URI of that package's root directory. A URI may be absolute
  /// (`file:///...`) or relative to the project root, so consumers must handle
  /// both. Import resolution uses this map to turn `package:foo/src/a.dart`
  /// into a concrete file.
  ///
  /// The map is empty when discovery recorded no packages, and it is mutable in
  /// the host implementation, which fills it incrementally.
  ///
  /// ### Returns
  /// The package-name to root-URI mapping, never `null`.
  ///
  /// ### See Also
  /// - [packageNames]
  /// - `PackageGraphService`
  /// {@endtemplate}
  Map<String, Uri> get packageUris;

  /// {@template jetleaf_plugin_file_set_package_names}
  /// Owning package name by file path.
  ///
  /// Keys are the paths recorded by discovery, usually [File.path], which may
  /// be relative or absolute; callers looking up a file should try both forms.
  /// The value is the Dart package that owns the file, used to attribute a
  /// declaration to its package and to decide whether a package's sources are
  /// reachability roots.
  ///
  /// ### Returns
  /// The file-path to package-name mapping. A file with no recorded owner has
  /// no entry rather than a `null` value.
  ///
  /// ### See Also
  /// - [packageUris]
  /// {@endtemplate}
  Map<String, String> get packageNames;

  /// {@template jetleaf_plugin_file_set_analyzable_files}
  /// Dart sources eligible for analysis, excluding generated and build output.
  ///
  /// The standard implementation keeps files ending in `.dart` and drops
  /// anything under `.dart_tool`, `build` or the generated `_jetleaf` tree,
  /// along with `.g.dart` files. Analysis and scanning use this filtered view
  /// so generated code does not pollute declarations.
  ///
  /// ### Returns
  /// A fresh set of [File]s; the underlying discovery collection is not
  /// modified.
  ///
  /// ### Notes
  /// Generated data repository proxies are excluded here on purpose; read them
  /// from [getGeneratedDataProxyFiles] when registering pods and types.
  ///
  /// ### See Also
  /// - [getGeneratedDataProxyFiles]
  /// {@endtemplate}
  Set<File> getAnalyzableDartFiles();

  /// {@template jetleaf_plugin_file_set_generated_data_proxies}
  /// Generated data repository proxy files under `_jetleaf/proxies/data`.
  ///
  /// These sources are emitted by the data proxy writer. They are generated
  /// output, so [getAnalyzableDartFiles] excludes them, but the pod and type
  /// registries must still see them: a generated repository is injected by its
  /// contract type, and the proxy supplies that binding. The set is empty when
  /// no proxies were generated.
  ///
  /// ### Returns
  /// A fresh set of [File]s under the generated data proxy directory.
  ///
  /// ### See Also
  /// - [getAnalyzableDartFiles]
  /// {@endtemplate}
  Set<File> getGeneratedDataProxyFiles();
}
