import 'package:path/path.dart' as p;

import '../../cache/indexer/discovered_files.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// {@template jetleaf_default_package_graph_service}
/// [PackageGraphService] backed by package roots and file ownership maps.
///
/// In the build pipeline it is created from [DiscoveredFiles], which already
/// carries the package configuration used by discovery.
///
/// Path resolution normalizes both the query and each root before comparing
/// them, accepts only `file:` roots, and keeps the longest matching root. Roots
/// with another scheme are skipped rather than treated as errors.
///
/// ### See Also
/// - [PackageGraphService]
/// - [DiscoveredFiles]
/// {@endtemplate}
final class DefaultPackageGraphService implements PackageGraphService {
  /// {@template jetleaf_tools_default_package_graph_service_package_roots}
  /// Package name to root URI, stored unmodifiable.
  ///
  /// Copied from the constructor argument so later changes to the caller's map
  /// cannot alter the graph.
  /// {@endtemplate}
  final Map<String, Uri> _packageRoots;

  /// {@template jetleaf_tools_default_package_graph_service_constructor}
  /// Creates a graph from [packageRoots] (package name to root URI).
  ///
  /// The map is wrapped with `Map.unmodifiable`, so the graph is a snapshot of
  /// the argument at construction time.
  ///
  /// ### Parameters
  /// - [packageRoots]: package name to root URI.
  /// {@endtemplate}
  DefaultPackageGraphService({required Map<String, Uri> packageRoots})
      : _packageRoots = Map.unmodifiable(packageRoots);

  /// {@template jetleaf_tools_default_package_graph_service_from_discovered_files}
  /// Creates a graph from discovery results.
  ///
  /// Uses [DiscoveredFiles.packageUris] as the package roots, so the graph
  /// matches exactly what discovery saw without re-reading the package
  /// configuration.
  ///
  /// ### Parameters
  /// - [files]: discovery result carrying package URIs.
  ///
  /// ### Returns
  /// A graph over the discovered package roots.
  /// {@endtemplate}
  factory DefaultPackageGraphService.fromDiscoveredFiles(DiscoveredFiles files)
    => DefaultPackageGraphService(packageRoots: files.packageUris);

  @override
  Uri? resolvePackageRoot(String packageName) => _packageRoots[packageName];

  @override
  String? resolvePackageName(String path) {
    final normalized = p.normalize(path);
    String? best;
    var bestLength = -1;

    for (final entry in _packageRoots.entries) {
      final root = entry.value;
      if (!root.isScheme('file')) continue;
      final rootPath = p.normalize(root.toFilePath());

      if ((normalized == rootPath || p.isWithin(rootPath, normalized)) &&
          rootPath.length > bestLength) {
        best = entry.key;
        bestLength = rootPath.length;
      }
    }

    return best;
  }

  @override
  List<String> readPackageNames() => _packageRoots.keys.toList()..sort();
}