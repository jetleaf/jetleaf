import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// {@template build_extension_order_resolver_class}
/// Turns a flat extension list into a deterministic per-phase execution order.
///
/// The resolver validates ids and dependencies and rejects cycles. It performs
/// no execution and no I/O, so ordering can be tested in isolation and the
/// host can rely on it being side-effect free.
///
/// ### Contract and invariants
/// - The same input always produces the same order.
/// - Every [PluginPhase] appears as a key in the result.
/// - Invalid input is rejected with a [PluginException] subtype rather
///   than partially ordered.
///
/// ### See Also
/// - [DefaultBuildExtensionOrderResolver]
/// - [PluginExtension]
/// {@endtemplate}
abstract interface class PluginExtensionOrderResolver {
  /// {@template build_extension_order_resolver_resolve}
  /// Returns extensions grouped by phase, each list ordered.
  ///
  /// Every [PluginPhase] is present, possibly with an empty list. An extension
  /// that joins several phases appears in each of them.
  ///
  /// ### Parameters
  /// - [extensions]: the flat list to order, typically from the registry.
  ///
  /// ### Returns
  /// A map from phase to the ordered extensions for that phase.
  ///
  /// ### Throws
  /// - [PluginDuplicateIdException] for repeated ids;
  /// - [PluginUnknownDependencyException] for a `runsAfter` id that
  ///   is not configured;
  /// - [PluginCycleException] when dependencies form a cycle.
  /// {@endtemplate}
  Map<PluginPhase, List<PluginExtension>> resolve(List<PluginExtension> extensions);
}

/// {@template default_build_extension_order_resolver_class}
/// Deterministic [PluginExtensionOrderResolver] used by the default host.
///
/// ### Rules
/// - Ids must be unique across all extensions.
/// - `runsAfter` may only reference configured ids.
/// - Dependencies are honored when both extensions share a phase; a dependency
///   in an earlier phase is already satisfied by phase order.
/// - Within a phase: topological order, then higher priority, then ascending id.
///
/// Cycles are detected with Kahn's algorithm and reported as
/// `a -> b -> c -> a`. The resolver keeps no state between calls, so one
/// instance can be reused.
///
/// ### See Also
/// - [PluginExtensionOrderResolver]
/// - [PluginExtension.resolvePriority]
/// - [PluginExtension.resolveRunsAfter]
/// {@endtemplate}
final class DefaultBuildExtensionOrderResolver implements PluginExtensionOrderResolver {
  /// {@macro default_build_extension_order_resolver_class}
  const DefaultBuildExtensionOrderResolver();

  @override
  Map<PluginPhase, List<PluginExtension>> resolve(List<PluginExtension> extensions) {
    final byId = <String, PluginExtension>{};
    for (final extension in extensions) {
      final id = extension.obtainId();
      if (byId.containsKey(id)) {
        throw PluginDuplicateIdException(id);
      }
      byId[id] = extension;
    }

    final knownIds = byId.keys.toList()..sort();
    for (final extension in extensions) {
      for (final dependency in extension.resolveRunsAfter()) {
        if (!byId.containsKey(dependency)) {
          throw PluginUnknownDependencyException(
            extensionId: extension.obtainId(),
            dependencyId: dependency,
            knownIds: knownIds,
          );
        }
      }
    }

    final result = <PluginPhase, List<PluginExtension>>{
      for (final phase in PluginPhase.values) phase: <PluginExtension>[],
    };

    for (final phase in PluginPhase.values) {
      final members = extensions
        .where((extension) => extension.resolvePhases().contains(phase))
        .toList();
      result[phase] = _orderPhase(members);
    }

    return result;
  }

  /// {@template default_build_extension_order_resolver_order_phase}
  /// Topologically orders one phase with deterministic tie-breaking.
  ///
  /// Dependencies that point outside [members] are ignored: they belong to
  /// another phase, and phase order already satisfies them. The graph is
  /// processed with Kahn's algorithm; whenever several nodes are ready they are
  /// emitted by descending priority and, for equal priority, ascending id.
  ///
  /// ### Parameters
  /// - [members]: the extensions that join this phase, in input order.
  ///
  /// ### Returns
  /// The members in execution order, or a const empty list when [members] is
  /// empty.
  ///
  /// ### Throws
  /// [PluginCycleException] when no node is ready while some remain.
  /// {@endtemplate}
  List<PluginExtension> _orderPhase(List<PluginExtension> members) {
    if (members.isEmpty) return const [];

    final byId = {for (final member in members) member.obtainId(): member};
    final pending = <String, Set<String>>{
      for (final member in members)
        member.obtainId(): {
          for (final dependency in member.resolveRunsAfter())
            if (byId.containsKey(dependency)) dependency,
        },
    };

    final ordered = <PluginExtension>[];
    while (pending.isNotEmpty) {
      final ready = pending.entries
        .where((entry) => entry.value.isEmpty)
        .map((entry) => entry.key)
        .toList();

      if (ready.isEmpty) {
        throw PluginCycleException(_findCycle(pending));
      }

      ready.sort((left, right) {
        final byPriority = byId[right]!.resolvePriority().compareTo(
          byId[left]!.resolvePriority(),
        );
        return byPriority != 0 ? byPriority : left.compareTo(right);
      });

      for (final id in ready) {
        ordered.add(byId[id]!);
        pending.remove(id);
        for (final dependencies in pending.values) {
          dependencies.remove(id);
        }
      }
    }

    return ordered;
  }

  /// {@template default_build_extension_order_resolver_find_cycle}
  /// Extracts one cycle path from a graph that has no ready node.
  ///
  /// It starts at the smallest remaining id and follows the smallest remaining
  /// dependency of each node, remembering where each id was first seen. When an
  /// id repeats, the slice from its first position to the repeat is returned,
  /// so the result starts and ends with the same id.
  ///
  /// ### Parameters
  /// - [pending]: the unresolved edges, mapping each id to the ids it still
  ///   depends on.
  ///
  /// ### Returns
  /// A closed path such as `['a', 'b', 'c', 'a']`.
  ///
  /// ### Notes
  /// It is only called when Kahn's algorithm finds no ready node, which
  /// guarantees a cycle exists. If a node unexpectedly has no dependencies, the
  /// walk falls back to the collected path plus the start id instead of
  /// looping.
  /// {@endtemplate}
  List<String> _findCycle(Map<String, Set<String>> pending) {
    final start = (pending.keys.toList()..sort()).first;
    final path = <String>[];
    final position = <String, int>{};
    var current = start;

    while (true) {
      final seenAt = position[current];
      if (seenAt != null) {
        return [...path.sublist(seenAt), current];
      }
      position[current] = path.length;
      path.add(current);

      final dependencies = pending[current];
      if (dependencies == null || dependencies.isEmpty) {
        // Defensive: Kahn's algorithm only calls this with no ready node, so a
        // cycle must exist. Fall back to the collected path.
        return [...path, start];
      }
      current = (dependencies.toList()..sort()).first;
    }
  }
}