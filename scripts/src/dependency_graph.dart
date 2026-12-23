import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:meta/meta.dart';

import 'models.dart';

/// The publish dependency graph of a workspace.
///
/// A node is a publishable package name. An edge runs from a dependency to its
/// dependent, so a topological order lists every dependency before the package
/// that needs it. Only runtime `dependencies` create edges: dev dependencies do
/// not ship with the package and must not constrain publish order.
///
/// ### Notes
/// - Node order follows workspace declaration order (root first, then the
///   `workspace:` list), which makes [topologicalOrder] deterministic.
/// - Non-publishable workspace members are not nodes. A publishable package
///   that depends on one is a configuration error, because the dependency can
///   never be published.
@internal
class DependencyGraph {
  /// Node names in workspace declaration order.
  final List<String> nodes;

  /// For each node, the workspace packages it depends on.
  final Map<String, Set<String>> _dependencies;

  DependencyGraph._(this.nodes, this._dependencies);

  /// Builds the graph from [workspace].
  ///
  /// ### Throws
  /// - [IllegalStateException] when a publishable package depends on a
  ///   workspace package marked `publish_to: none`.
  factory DependencyGraph.fromWorkspace(Workspace workspace) {
    final publishable = workspace.publishablePackages;
    final nodes = [for (final package in publishable) package.name];
    final byName = {
      for (final package in workspace.packages) package.name: package,
    };

    final dependencies = <String, Set<String>>{
      for (final name in nodes) name: <String>{},
    };

    for (final package in publishable) {
      for (final dependency in package.dependencies.keys) {
        final target = byName[dependency];
        if (target == null) continue;
        if (!target.isPublishable) {
          throw IllegalStateException(
            'Publishable package "${package.name}" depends on workspace package '
            '"$dependency", which is marked publish_to: none and can never be published.',
          );
        }
        dependencies[package.name]!.add(dependency);
      }
    }

    return DependencyGraph._(List.unmodifiable(nodes), dependencies);
  }

  /// The workspace packages [node] depends on directly.
  Set<String> dependenciesOf(String node) =>
      Set.unmodifiable(_dependencies[node] ?? const <String>{});

  /// Returns the nodes ordered so every dependency precedes its dependents.
  ///
  /// Ties are broken by workspace declaration order. The algorithm is Kahn's,
  /// selecting the first ready node in [nodes] on each round.
  ///
  /// ### Throws
  /// - [IllegalStateException] when the graph contains a cycle.
  List<String> topologicalOrder() {
    final remaining = <String, Set<String>>{
      for (final node in nodes) node: Set.of(_dependencies[node]!),
    };
    final ordered = <String>[];
    final published = <String>{};

    while (ordered.length < nodes.length) {
      String? next;
      for (final node in nodes) {
        if (published.contains(node)) continue;
        if (remaining[node]!.every(published.contains)) {
          next = node;
          break;
        }
      }

      if (next == null) {
        final cycle = _findCycle(remaining, published);
        throw IllegalStateException(
          'Cyclic Jetleaf workspace dependency detected: ${cycle.join(' -> ')}',
        );
      }

      ordered.add(next);
      published.add(next);
    }

    return List.unmodifiable(ordered);
  }

  List<String> _findCycle(
    Map<String, Set<String>> remaining,
    Set<String> published,
  ) {
    final path = <String>[];
    final finished = <String>{};

    List<String>? visit(String node) {
      final start = path.indexOf(node);
      if (start >= 0) return [...path.sublist(start), node];
      if (finished.contains(node)) return null;

      path.add(node);
      for (final dependency in _dependencies[node]!) {
        if (published.contains(dependency)) continue;
        final cycle = visit(dependency);
        if (cycle != null) return cycle;
      }
      path.removeLast();
      finished.add(node);
      return null;
    }

    for (final node in nodes) {
      if (published.contains(node)) continue;
      final cycle = visit(node);
      if (cycle != null) return cycle;
    }

    // Kahn's algorithm only stalls on a cycle, so this is unreachable for a
    // well-formed graph. Keep a deterministic fallback instead of throwing.
    return [...published];
  }
}
