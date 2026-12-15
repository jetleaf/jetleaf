import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:path/path.dart' as p;

import '../cache/indexer/discovered_files.dart';
import '../utils/jetleaf_json.dart';

/// Result of conservative build-time library reachability analysis.
final class ReachabilityResult {
  final Set<String> reachablePaths;
  final List<String> roots;
  final List<String> unresolvedImports;
  final List<String> prunedPaths;

  const ReachabilityResult({
    required this.reachablePaths,
    required this.roots,
    required this.unresolvedImports,
    required this.prunedPaths,
  });

  Map<String, dynamic> toJson() => {
    'roots': roots,
    'reachable': reachablePaths.toList()..sort(),
    'pruned': prunedPaths,
    'unresolvedImports': unresolvedImports,
    'conservative': true,
  };
}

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
final class ReachabilityAnalyzer {
  /// Returns whether [packageName] belongs to the Jetleaf ecosystem.
  ///
  /// Matches the root `jetleaf` package, the `jetleaf_` family, and the
  /// `jetson` / `jtl` companion packages.
  static bool isJetleafPackage(String packageName) => packageName == 'jetleaf' ||
    packageName.startsWith('jetleaf_') ||
    packageName == 'jetson' ||
    packageName == 'jtl';

  final Directory projectRoot;
  final DiscoveredFiles files;

  const ReachabilityAnalyzer({required this.projectRoot, required this.files});

  Future<ReachabilityResult> analyze({required bool includeTests}) async {
    final all = files.getAnalyzableDartFiles();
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
      if (relative.startsWith('lib${p.separator}') ||
          relative.startsWith('bin${p.separator}') ||
          (includeTests && relative.startsWith('test${p.separator}'))) {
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
      if (!reachable.add(key)) continue;

      CompilationUnit unit;
      try {
        unit = parseString(content: await file.readAsString(), throwIfDiagnostics: false).unit;
      } catch (_) {
        continue;
      }

      for (final directive in unit.directives) {
        if (directive is! UriBasedDirective) continue;
        final value = directive.uri.stringValue;
        if (value == null || value.startsWith('dart:')) continue;
        final resolved = _resolve(file, value);
        if (resolved != null && byPath.containsKey(p.normalize(resolved.absolute.path))) {
          pending.add(resolved);
        }
      }
    }

    final pruned =
        byPath.keys.where((path) => !reachable.contains(path)).toList()..sort();
    return ReachabilityResult(
      reachablePaths: reachable,
      roots:
          roots.map((e) => p.relative(e.path, from: projectRoot.path)).toList()
            ..sort(),
      unresolvedImports: unresolved,
      prunedPaths: pruned,
    );
  }

  File? _resolve(File source, String uri) {
    if (uri.startsWith('package:')) {
      final parts = uri.substring('package:'.length).split('/');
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
    if (uri.startsWith('dart:')) return null;
    return File(p.normalize(p.join(source.parent.path, uri)));
  }
}

/// Writes the reachability report next to the runtime manifest.
Future<void> writeReachabilityReport(
  Directory projectRoot,
  ReachabilityResult result,
) async {
  final file = File(
    '${projectRoot.path}/.jetleaf/build/reachability_report.json',
  );
  await file.parent.create(recursive: true);
  await file.writeAsString(JetleafJson.encode(result.toJson()), flush: true);
}