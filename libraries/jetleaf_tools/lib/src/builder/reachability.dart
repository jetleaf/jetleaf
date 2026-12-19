import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:path/path.dart' as p;

import '../cache/indexer/discovered_files.dart';
import '../utils/jetleaf_json.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_reachability_result}
/// Result of conservative build-time library reachability analysis.
///
/// The result is a snapshot of the import graph walk performed by
/// [ReachabilityAnalyzer.analyze]:
///
/// - [roots] are the files the walk started from, relative to the project root;
/// - [reachablePaths] are every file reached from those roots, as normalized
///   absolute paths;
/// - [prunedPaths] are the indexed files that were never reached;
/// - [unresolvedImports] is the report slot for imports that could not be
///   resolved.
///
/// Pruning is conservative: a file is listed in [prunedPaths] only when no
/// root can reach it through a Dart import, export or part directive. Files
/// whose source cannot be parsed are still marked reachable before parsing,
/// so a parse failure never causes deletion.
/// {@endtemplate}
final class ReachabilityResult {
  /// Normalized absolute paths of every file reached from [roots].
  ///
  /// The set includes the roots themselves and is not sorted; use
  /// [toJson] for a deterministic, sorted rendering.
  final Set<String> reachablePaths;

  /// Project-relative paths of the files the walk started from, sorted.
  ///
  /// Roots are project `lib/` and `bin/` sources (plus `test/` when tests are
  /// included) and every source owned by a Jetleaf package.
  final List<String> roots;

  /// Imports that could not be resolved during the walk.
  ///
  /// The field is part of the report schema. The current conservative walk
  /// treats an unresolvable directive as non-fatal and skips it, so the list
  /// is empty today; it exists so unresolved edges can be surfaced without
  /// changing the result shape.
  final List<String> unresolvedImports;

  /// Normalized absolute paths of indexed files that were not reached, sorted.
  ///
  /// These are the only files the build may prune. Because project sources are
  /// always roots, this normally contains dependency declarations that no
  /// reachable library imports.
  final List<String> prunedPaths;

  /// {@macro jetleaf_tools_reachability_result}
  const ReachabilityResult({
    required this.reachablePaths,
    required this.roots,
    required this.unresolvedImports,
    required this.prunedPaths,
  });

  /// Encodes the result for `reachability_report.json`.
  ///
  /// [reachablePaths] is sorted so repeated builds produce identical reports.
  /// The `conservative` flag is always `true`: consumers must treat the
  /// `pruned` list as safe to delete, never as an exact dependency graph.
  Map<String, dynamic> toJson() => {
    'roots': roots,
    'reachable': reachablePaths.toList()..sort(),
    'pruned': prunedPaths,
    'unresolvedImports': unresolvedImports,
    'conservative': true,
  };
}

/// {@template jetleaf_tools_reachability_analyzer}
/// Follows Dart imports from annotated entry files.
///
/// Project `lib/` and `bin/` files remain roots because Jetleaf can discover
/// them from configuration. Dependency declarations are pruned only when
/// their source library is not reachable through the Dart import graph.
///
/// Sources owned by Jetleaf packages are an exception: `jetleaf`,
/// `jetleaf_*`, `jetson` and `jtl` are always roots regardless of imports.
/// The framework selects classes such as `ServerWebApplicationContext` and
/// auto-configuration pods dynamically, so they have no static import for the
/// graph to follow. Pruning them produces an AOT registry that cannot boot.
///
/// The analyzer is a pure function of [projectRoot] and [files]: it reads
/// sources but writes nothing. Use [writeReachabilityReport] to persist the
/// result.
/// {@endtemplate}
final class ReachabilityAnalyzer {
  /// Returns whether [packageName] belongs to the Jetleaf ecosystem.
  ///
  /// Matches the root `jetleaf` package, the `jetleaf_` family, and the
  /// `jetson` / `jtl` companion packages.
  ///
  /// These packages are seeded as roots because their infrastructure is
  /// selected dynamically at runtime and therefore has no static importer.
  ///
  /// ```dart
  /// ReachabilityAnalyzer.isJetleafPackage('jetleaf_web'); // true
  /// ReachabilityAnalyzer.isJetleafPackage('my_app');      // false
  /// ```
  static bool isJetleafPackage(String packageName) =>
      packageName == 'jetleaf' ||
      packageName.startsWith('jetleaf_') ||
      packageName == 'jetson' ||
      packageName == 'jtl';

  /// Project root used to classify files and resolve relative package roots.
  ///
  /// Paths in the result are made relative to this directory.
  final Directory projectRoot;

  /// Discovered project and dependency files plus their package metadata.
  ///
  /// The analyzer uses [DiscoveredFiles.getAnalyzableDartFiles] for the file
  /// set, [DiscoveredFiles.packageNames] to seed Jetleaf packages, and
  /// [DiscoveredFiles.packageUris] to resolve `package:` imports.
  final DiscoveredFiles files;

  /// {@macro jetleaf_tools_reachability_analyzer}
  const ReachabilityAnalyzer({required this.projectRoot, required this.files});

  /// Walks the import graph and returns the conservative reachability result.
  ///
  /// ### Parameters
  /// - [includeTests]: when `true`, files under `test/` are roots and are never
  ///   pruned. When `false`, they are excluded from root selection.
  ///
  /// ### Algorithm
  /// 1. Index every analyzable Dart file by normalized absolute path.
  /// 2. Select roots from project `lib/`, `bin/` (and `test/` when included).
  /// 3. Seed every source owned by a Jetleaf package as a root.
  /// 4. If there are no roots, return everything reachable: a library package
  ///    without entries keeps its dependencies intact.
  /// 5. Otherwise walk `import`, `export` and `part` directives depth-first,
  ///    resolving `package:` and relative URIs.
  /// 6. Everything indexed but not reached is pruned.
  ///
  /// A file is marked reachable before it is parsed, so an unparsable or
  /// unreadable source is never pruned. `dart:` libraries are skipped because
  /// SDK sources are not part of the project.
  ///
  /// ### Returns
  /// A [ReachabilityResult] with sorted roots and pruned paths.
  Future<ReachabilityResult> analyze({required bool includeTests}) async {
    // Generated data repository implementations are part of the declaration
    // set even though they live under `_jetleaf`; without them the import
    // graph would prune every generated repository as unreachable.
    final all = <File>{
      ...files.getAnalyzableDartFiles(),
      ...files.getGeneratedDataProxyFiles(),
    };
    final byPath = <String, File>{
      for (final file in all) p.normalize(file.absolute.path): file,
    };
    final roots = <File>[];

    for (final file in all) {
      final relative = p.relative(file.path, from: projectRoot.path);
      if (relative.startsWith('..')) {
        continue;
      }
      
      if (!includeTests && relative.startsWith('test${p.separator}')) {
        continue;
      }
      
      if (relative.startsWith('lib${p.separator}') || relative.startsWith('bin${p.separator}') || (includeTests && relative.startsWith('test${p.separator}'))) {
        roots.add(file);
      }
    }

    // Jetleaf's own packages contribute framework infrastructure that is
    // selected dynamically at runtime (contexts, auto-configuration pods,
    // filters). Nothing in user code necessarily imports them, so seed them
    // as roots by package name instead of relying on the import graph.
    final rootPaths = roots.map((file) => p.normalize(file.absolute.path)).toSet();
    for (final file in all) {
      final path = p.normalize(file.absolute.path);
      final packageName = files.packageNames[path];
      if (packageName != null && isJetleafPackage(packageName) && rootPaths.add(path)) {
        roots.add(file);
      }
    }

    // A library package often has no annotated executable. In that case its
    // public project sources remain roots and dependencies are left intact.
    if (roots.isEmpty) {
      return ReachabilityResult(
        reachablePaths: byPath.keys.toSet(),
        roots: const [],
        unresolvedImports: const [],
        prunedPaths: const [],
      );
    }

    final reachable = <String>{};
    final unresolved = <String>[];
    final pending = <File>[...roots];

    while (pending.isNotEmpty) {
      final file = pending.removeLast();
      final key = p.normalize(file.absolute.path);

      // Mark before parsing: an unreadable or unparsable root must stay
      // reachable rather than being pruned by accident.
      if (!reachable.add(key)) continue;

      CompilationUnit unit;
      try {
        unit = parseString(
          content: await file.readAsString(),
          throwIfDiagnostics: false,
        ).unit;
      } catch (_) {
        continue;
      }

      for (final directive in unit.directives) {
        if (directive is! UriBasedDirective) continue;
        
        final value = directive.uri.stringValue;
        if (value == null || value.startsWith(Constant.DART_URI_PREFIX)) {
          continue;
        }

        final resolved = _resolve(file, value);
        if (resolved != null && byPath.containsKey(p.normalize(resolved.absolute.path))) {
          pending.add(resolved);
        }
      }
    }

    final pruned = byPath.keys.where((path) => !reachable.contains(path)).toList()..sort();
    return ReachabilityResult(
      reachablePaths: reachable,
      roots: roots.map((e) => p.relative(e.path, from: projectRoot.path)).toList()..sort(),
      unresolvedImports: unresolved,
      prunedPaths: pruned,
    );
  }

  /// Resolves [uri] as referenced from [source] to a file, or `null`.
  ///
  /// - `package:` URIs are mapped through [DiscoveredFiles.packageUris]:
  ///   `<package>/<path>` becomes `<packageRoot>/lib/<path>`, where an absolute
  ///   package root is used directly and a relative one is resolved against
  ///   [projectRoot].
  /// - `dart:` URIs return `null`: SDK libraries are not project files.
  /// - Relative URIs are normalized against the directory of [source].
  ///
  /// Returns `null` when a package root is unknown or the URI has no package
  /// name. The caller decides whether an unresolved URI is fatal; the
  /// conservative walk skips it.
  File? _resolve(File source, String uri) {
    if (uri.startsWith(Constant.PACKAGE_URI_PREFIX)) {
      final parts = uri.substring(Constant.PACKAGE_URI_PREFIX.length).split('/');
      if (parts.isEmpty) return null;
      
      final root = files.packageUris[parts.first];
      if (root == null) return null;
      
      final rootPath = root.isAbsolute
        ? root.toFilePath()
        : p.join(projectRoot.path, root.path);
      var path = p.join(rootPath, 'lib');
      for (final part in parts.skip(1)) {
        path = p.join(path, part);
      }
      
      return File(path);
    }
    
    if (uri.startsWith(Constant.DART_URI_PREFIX)) return null;
    return File(p.normalize(p.join(source.parent.path, uri)));
  }
}

/// Writes [result] as JSON to `.jetleaf/build/reachability_report.json`.
///
/// The report sits next to the runtime manifest so diagnostics and CI can
/// inspect why a declaration was pruned. The parent directory is created when
/// missing, and the file is flushed before the future completes.
///
/// [projectRoot] is the directory that owns the `.jetleaf` workspace.
Future<void> writeReachabilityReport(Directory projectRoot, ReachabilityResult result) async {
  final file = File('${projectRoot.path}/.jetleaf/build/reachability_report.json');
  await file.parent.create(recursive: true);
  await file.writeAsString(JetleafJson.encode(result.toJson()), flush: true);
}