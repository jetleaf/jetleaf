import 'dart:io';

import 'package:meta/meta.dart';

import 'package:jetleaf_core/declaration.dart';
import '../scanner/runtime_scanner_configuration.dart';
import '../utils/utils.dart';

/// {@template library_generator}
/// Enhanced declaration generator that creates metadata using AST analysis.
///
/// A generator is the bridge between a runtime scan and Jetleaf's declaration
/// model: it receives the discovered Dart [File]s, applies the scan
/// [configuration] and [packages], and registers declaration metadata through
/// its [generate] implementation.
///
/// Subclasses implement [generate] and use the protected helpers below to
/// apply the same URI, package and exclusion rules as the runtime scanner.
/// {@endtemplate}
abstract class LibraryGenerator {
  /// The runtime scan configuration.
  ///
  /// Carries package filters, test inclusion and file exclusions shared by the
  /// runtime and build scanners.
  final RuntimeScannerConfiguration configuration;

  /// List of packages to process.
  ///
  /// Package metadata used to attribute declarations and resolve package
  /// URIs.
  final List<Package> packages;

  /// {@macro library_generator}
  ///
  /// Protected because generators are created by the framework's scanner
  /// wiring, not directly by application code.
  @protected
  LibraryGenerator({
    required this.configuration,
    required this.packages,
  });

  /// Generates declaration metadata.
  ///
  /// [dartFiles] are the discovered sources. Implementations analyze them and
  /// register the resulting declarations; the method completes when
  /// registration is done.
  Future<void> generate(List<File> dartFiles);

  /// {@macro non_loadable_check}
  @protected
  bool isNonLoadableJetleafFile(Uri uri) => RuntimeUtils.isNonLoadableJetleafFile(uri);

  /// {@macro non_loadable_check}
  @protected
  bool isSkippableJetleafPackage(Uri identifier) => RuntimeUtils.isSkippableJetleafPackage(identifier);

  /// {@macro package_name_extraction}
  @protected
  String? getPackageNameFromUri(dynamic uri) => RuntimeUtils.getPackageNameFromUri(uri);

  /// {@macro is_part_of}
  @protected
  bool isPartOf(String content) => RuntimeUtils.isPartOf(content);

  /// {@macro is_test}
  @protected
  bool isTest(String content) => RuntimeUtils.isTest(content);

  /// {@macro uri_resolution}
  @protected
  Future<Uri?> resolveUri(Uri uri) => RuntimeUtils.resolveUri(uri);

  /// {@macro library_exclusion}
  @protected
  Future<bool> shouldNotIncludeLibrary(Uri uri, RuntimeScannerConfiguration configuration) =>
      RuntimeUtils.shouldNotIncludeLibrary(uri, configuration);
}