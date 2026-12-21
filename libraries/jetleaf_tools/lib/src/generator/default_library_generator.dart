import 'dart:io';

import '../cache/indexer/declaration_builder.dart';
import '../cache/indexer/discovered_files.dart';
import 'package:jetleaf_core/lang.dart';
import './library_generator.dart';

/// {@template default_library_generator}
/// Default AST-based implementation of [LibraryGenerator].
///
/// Builds a cache of [Package] metadata, wraps the input files in a
/// [DiscoveredFiles] model attributed to the root package, runs the analyzer
/// through [DeclarationBuilder], and registers the resulting declarations with
/// the runtime's materialized library.
/// {@endtemplate}
base class DefaultLibraryGenerator extends LibraryGenerator {
  /// Whether the library list should be refreshed.
  ///
  /// Stored for callers and subclasses; [generate] itself does not read it.
  final bool refresh;

  /// Cache storing resolved [Package] metadata.
  ///
  /// Populated at the start of every [generate] call and keyed by package
  /// name. Entries are overwritten rather than cleared, so the cache always
  /// reflects the most recent package list.
  final Map<String, Package> packageCache = {};

  /// {@macro default_library_generator}
  DefaultLibraryGenerator({
    required super.configuration,
    required super.packages,
    this.refresh = true,
  });

  /// Builds and registers declarations for [dartFiles].
  ///
  /// Steps:
  /// 1. Indexes [LibraryGenerator.packages] into [packageCache].
  /// 2. Resolves the root package name, falling back to
  ///    [Constant.UNKNOWN_PACKAGE_NAME].
  /// 3. Adds every file to a [DiscoveredFiles] model attributed to that root
  ///    package.
  /// 4. Runs [DeclarationBuilder] over the model.
  /// 5. Registers the declarations with `registerCachedDeclarations` from
  ///    `jetleaf_core`.
  ///
  /// Files are attributed to the root package regardless of where they were
  /// discovered; [dartFiles] is expected to contain project sources. The scan
  /// [configuration] is not applied here because filtering happened before the
  /// files were handed to the generator.
  @override
  Future<void> generate(List<File> dartFiles) async {
    for (final package in packages) {
      packageCache[package.getName()] = package;
    }

    final rootPkg = packages.where((p) => p.getIsRootPackage()).firstOrNull?.getName() ?? Constant.UNKNOWN_PACKAGE_NAME;
    final discoveredFiles = DiscoveredFiles();
    for (final file in dartFiles) {
      discoveredFiles.add(file, packageName: rootPkg);
    }

    final declarationBuilder = DeclarationBuilder();
    final declarations = await declarationBuilder.build(
      files: discoveredFiles,
      packageName: rootPkg,
    );

    registerCachedDeclarations(declarations);
  }
}