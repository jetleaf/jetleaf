import 'dart:convert';
import 'dart:io';

import '../cache/scanner/cache_models.dart';
import 'package:jetleaf_core/declaration.dart';
import 'package:jetleaf_core/lang.dart' hide ClassDeclaration;
import '../utils/jetleaf_json.dart';

/// {@template jetleaf_tools_runtime_manifest}
/// Build-time runtime metadata for a production Jetleaf launcher.
///
/// The manifest is the bridge between the AOT build and the launcher: the
/// build stores what it discovered (components, libraries, packages, assets,
/// subclass edges, annotated methods and runtime hints), and the launcher reads
/// it back without re-running analysis.
///
/// This is deliberately a manifest, not a source-code tree shaker. Jetleaf
/// supports configuration and string-based discovery, so source deletion must
/// wait until all dynamic roots have been proven reachable.
///
/// Instances are immutable snapshots. Use [RuntimeManifest.fromComponents] to
/// create one during a build, [toJson]/[fromJson] to persist it, and
/// [RuntimeManifestStore] to read or write the project files.
/// {@endtemplate}
final class RuntimeManifest {
  /// Version of the persisted manifest schema.
  ///
  /// [RuntimeManifest.fromJson] rejects any document with a different value,
  /// so a launcher never silently reads a manifest written by an
  /// incompatible build.
  static const int CURRENT_SCHEMA_VERSION = 1;

  /// Cache fingerprint of the build that produced this manifest.
  ///
  /// Launchers compare it with the expected build to avoid booting from a
  /// stale manifest.
  final String fingerprint;

  /// Whether this manifest was produced for test sources.
  final bool forTests;

  /// Whether tree shaking was enabled for the build.
  final bool treeShakingEnabled;

  /// Whether tree shaking actually ran and pruned sources.
  ///
  /// Unlike [treeShakingEnabled], this records the applied outcome, which can
  /// be `false` when reachability was inconclusive.
  final bool treeShakingApplied;

  /// UTC timestamp of manifest creation.
  final DateTime generatedAt;

  /// Qualified names of every discovered component, sorted.
  final List<String> componentQualifiedNames;

  /// URIs of the libraries containing the components, deduplicated and sorted.
  final List<String> libraryUris;

  /// Names of the packages that contributed sources, deduplicated and sorted.
  final List<String> packageNames;

  /// File paths of discovered assets, sorted.
  final List<String> assetPaths;

  /// Recorded subclass relationships used by runtime type lookup.
  final List<SubClassEntry> subclassIndex;

  /// Recorded method annotations used by runtime dispatch.
  final List<AnnotatedMethodEntry> annotatedMethods;

  /// Recorded runtime hints for reflective type materialization.
  final List<RuntimeHintEntry> runtimeHints;

  /// Paths removed by the reachability pass, sorted.
  final List<String> prunedPaths;

  /// Imports that could not be resolved during the build.
  final List<String> unresolvedImports;

  /// {@macro jetleaf_tools_runtime_manifest}
  const RuntimeManifest({
    required this.fingerprint,
    required this.forTests,
    required this.treeShakingEnabled,
    this.treeShakingApplied = false,
    required this.generatedAt,
    required this.componentQualifiedNames,
    required this.libraryUris,
    required this.packageNames,
    required this.assetPaths,
    required this.subclassIndex,
    required this.annotatedMethods,
    required this.runtimeHints,
    this.prunedPaths = const [],
    this.unresolvedImports = const [],
  });

  /// Creates a manifest from the declarations written to the cache.
  ///
  /// Component names, library URIs, package names and asset paths are
  /// normalized for the manifest: names are deduplicated where the same value
  /// can repeat across declarations, and every list is sorted so repeated
  /// builds produce identical output. [generatedAt] is stamped in UTC.
  ///
  /// Use this factory during a build; use the unnamed constructor when the
  /// values are already normalized (for example when parsing JSON).
  factory RuntimeManifest.fromComponents({
    required String fingerprint,
    required bool forTests,
    required bool treeShakingEnabled,
    bool treeShakingApplied = false,
    required List<ClassDeclaration> components,
    required List<Package> packages,
    required List<Asset> assets,
    required List<SubClassEntry> subclassIndex,
    required List<AnnotatedMethodEntry> annotatedMethods,
    required List<RuntimeHintEntry> runtimeHints,
    List<String> prunedPaths = const [],
    List<String> unresolvedImports = const [],
  }) => RuntimeManifest(
    fingerprint: fingerprint,
    forTests: forTests,
    treeShakingEnabled: treeShakingEnabled,
    treeShakingApplied: treeShakingApplied,
    generatedAt: DateTime.now().toUtc(),
    componentQualifiedNames: components.map((e) => e.getQualifiedName()).toList()..sort(),
    libraryUris: components.map((e) => e.getLibrary().getUri()).toSet().toList()..sort(),
    packageNames: packages.map((e) => e.getName()).toSet().toList()..sort(),
    assetPaths: assets.map((e) => e.getFilePath()).whereType<String>().toList()..sort(),
    subclassIndex: subclassIndex,
    annotatedMethods: annotatedMethods,
    runtimeHints: runtimeHints,
    prunedPaths: prunedPaths,
    unresolvedImports: unresolvedImports,
  );

  /// Encodes the manifest for `runtime.json`.
  ///
  /// The document contains the schema version, identity fields, the ISO-8601
  /// timestamp, summary `counts`, and the full lists. Nested entries are
  /// encoded through their own `toJson`.
  Map<String, dynamic> toJson() => {
    'schemaVersion': CURRENT_SCHEMA_VERSION,
    'fingerprint': fingerprint,
    'forTests': forTests,
    'treeShakingEnabled': treeShakingEnabled,
    'treeShakingApplied': treeShakingApplied,
    'generatedAt': generatedAt.toIso8601String(),
    'counts': {
      'components': componentQualifiedNames.length,
      'libraries': libraryUris.length,
      'packages': packageNames.length,
      'assets': assetPaths.length,
      'runtimeHints': runtimeHints.length,
    },
    'components': componentQualifiedNames,
    'libraries': libraryUris,
    'packages': packageNames,
    'assets': assetPaths,
    'subclasses': subclassIndex.map((e) => e.toJson()).toList(),
    'annotatedMethods': annotatedMethods.map((e) => e.toJson()).toList(),
    'runtimeHints': runtimeHints.map((e) => e.toJson()).toList(),
    'prunedPaths': prunedPaths,
    'unresolvedImports': unresolvedImports,
  };

  /// Parses and validates a manifest from JSON.
  ///
  /// Throws an [InvalidFormatException] when `schemaVersion` is missing or does not
  /// match [CURRENT_SCHEMA_VERSION]. Optional flags default to `false`, and
  /// missing list entries default to empty lists, so older documents of the
  /// same schema remain readable. Required identity fields
  /// ([fingerprint], [generatedAt]) must be present.
  factory RuntimeManifest.fromJson(Map<String, dynamic> json) {
    if (json['schemaVersion'] != CURRENT_SCHEMA_VERSION) {
      throw InvalidFormatException('Unsupported Jetleaf runtime manifest schema.');
    }

    return RuntimeManifest(
      fingerprint: json['fingerprint'] as String,
      forTests: json['forTests'] as bool? ?? false,
      treeShakingEnabled: json['treeShakingEnabled'] as bool? ?? false,
      treeShakingApplied: json['treeShakingApplied'] as bool? ?? false,
      generatedAt: DateTime.parse(json['generatedAt'] as String),
      componentQualifiedNames: _strings(json['components']),
      libraryUris: _strings(json['libraries']),
      packageNames: _strings(json['packages']),
      assetPaths: _strings(json['assets']),
      subclassIndex: (json['subclasses'] as List<dynamic>? ?? [])
        .map((e) => SubClassEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
      annotatedMethods: (json['annotatedMethods'] as List<dynamic>? ?? [])
        .map((e) => AnnotatedMethodEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
      runtimeHints: (json['runtimeHints'] as List<dynamic>? ?? [])
        .map((e) => RuntimeHintEntry.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
      prunedPaths: _strings(json['prunedPaths']),
      unresolvedImports: _strings(json['unresolvedImports']),
    );
  }

  /// Reads a JSON list as strings, dropping non-string entries.
  ///
  /// A missing or `null` value yields an empty list.
  static List<String> _strings(Object? value) => (value as List<dynamic>? ?? []).whereType<String>().toList();
}

/// {@template jetleaf_tools_runtime_manifest_store}
/// Reads and writes the production manifest for a project.
///
/// All locations come from [JetleafPaths]: the JSON manifest and the generated
/// registry sidecar live in the project's `.jetleaf` workspace. This class is a
/// namespace of static operations and is never instantiated.
/// {@endtemplate}
abstract final class RuntimeManifestStore {
  /// Prevents instantiation of this static-only namespace.
  RuntimeManifestStore._();

  /// Writes the manifest and a small generated registry sidecar.
  ///
  /// Creates the build directory and both parent directories when missing,
  /// encodes [manifest] with [JetleafJson], and flushes both files before the
  /// future completes. The sidecar is Dart source generated by
  /// [_registrySource].
  static Future<void> write(Directory projectRoot, RuntimeManifest manifest) async {
    final dir = JetleafPaths.buildDir(projectRoot);
    await dir.create(recursive: true);

    await JetleafPaths.runtimeManifest(projectRoot).parent.create(recursive: true);
    await JetleafPaths.runtimeRegistry(projectRoot).parent.create(recursive: true);

    final json = JetleafJson.encode(manifest.toJson());
    await JetleafPaths.runtimeManifest(projectRoot).writeAsString(json, flush: true);
    await JetleafPaths.runtimeRegistry(projectRoot).writeAsString(_registrySource(manifest), flush: true);
  }

  /// Loads a manifest only when its schema and optional identity match.
  ///
  /// Returns `null` when the file is missing, cannot be parsed, has an
  /// unsupported schema, or when [fingerprint] / [forTests] are supplied and
  /// differ from the stored values. A mismatch is not an error: callers use
  /// `null` to decide whether to rebuild.
  static RuntimeManifest? load(Directory projectRoot, {
    String? fingerprint,
    bool? forTests,
  }) {
    final file = JetleafPaths.runtimeManifest(projectRoot);
    if (!file.existsSync()) return null;
    try {
      final manifest = RuntimeManifest.fromJson(jsonDecode(file.readAsStringSync()) as Map<String, dynamic>);
      if (fingerprint != null && manifest.fingerprint != fingerprint) {
        return null;
      }
      if (forTests != null && manifest.forTests != forTests) {
        return null;
      }
      return manifest;
    } catch (_) {
      return null;
    }
  }

  /// Renders the registry sidecar as Dart source.
  ///
  /// The generated library exposes the manifest identity and summary counts as
  /// top-level `const` values, plus the component, library, package and runtime
  /// hint lists. It starts with [Constant.getHeader] so generated files share
  /// the framework header.
  static String _registrySource(RuntimeManifest manifest) {
    final buffer = StringBuffer()
      ..write(Constant.getHeader())
      ..writeln()
      ..writeln("const jetleafRuntimeManifestFingerprint = '${manifest.fingerprint}';")
      ..writeln('const jetleafRuntimeTreeShakingApplied = ${manifest.treeShakingApplied};')
      ..writeln('const jetleafRuntimePrunedPathCount = ${manifest.prunedPaths.length};')
      ..writeln('const jetleafRuntimeComponentCount = ${manifest.componentQualifiedNames.length};')
      ..writeln('const jetleafRuntimeLibraryCount = ${manifest.libraryUris.length};')
      ..writeln('const jetleafRuntimeComponents = ${_dartStrings(manifest.componentQualifiedNames)};')
      ..writeln('const jetleafRuntimeLibraries = ${_dartStrings(manifest.libraryUris)};')
      ..writeln('const jetleafRuntimePackages = ${_dartStrings(manifest.packageNames)};')
      ..writeln('const jetleafRuntimeHints = ${_dartStrings(manifest.runtimeHints.map((e) => e.qualifiedName).toList())};');
    return buffer.toString();
  }

  /// Encodes strings as a readable Dart list for generated registry source.
  ///
  /// Registry files are Dart source rather than persisted JSON. The previous
  /// inline join made large registries unreadable and caused the generated
  /// file to differ from the established multiline registry format. JSON
  /// string encoding is still used for each value so quotes, backslashes,
  /// newlines, and dollar signs remain safe in Dart source.
  static String _dartStrings(List<String> values) {
    if (values.isEmpty) return '[]';
    final encoded = const JsonEncoder.withIndent('  ').convert(values);

    // JSON escapes quotes, backslashes, and control characters, but it does
    // not escape `$`. A registry is Dart source, where an unescaped dollar
    // starts interpolation inside a double-quoted string.
    return encoded.replaceAll(r'$', r'\$');
  }
}