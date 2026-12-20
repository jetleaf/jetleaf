import 'core/build_extension.dart';
import 'core/build_phase.dart';
import 'build_extension_exception.dart';

/// {@template build_extension_order_resolver_class}
/// Turns a flat extension list into a deterministic per-phase execution order.
///
/// The resolver validates ids and dependencies and rejects cycles. It performs
/// no execution and no I/O, so ordering can be tested in isolation and the
/// host can rely on it being side-effect free.
///
/// ### Contract and invariants
/// - The same input always produces the same order.
/// - Every [BuildPhase] appears as a key in the result.
/// - Invalid input is rejected with a [BuildExtensionException] subtype rather
///   than partially ordered.
///
/// ### See Also
/// - [DefaultBuildExtensionOrderResolver]
/// - [BuildExtension]
/// {@endtemplate}
abstract interface class BuildExtensionOrderResolver {
  /// {@template build_extension_order_resolver_resolve}
  /// Returns extensions grouped by phase, each list ordered.
  ///
  /// Every [BuildPhase] is present, possibly with an empty list. An extension
  /// that joins several phases appears in each of them.
  ///
  /// ### Parameters
  /// - [extensions]: the flat list to order, typically from the registry.
  ///
  /// ### Returns
  /// A map from phase to the ordered extensions for that phase.
  ///
  /// ### Throws
  /// - [BuildExtensionDuplicateIdException] for repeated ids;
  /// - [BuildExtensionUnknownDependencyException] for a `runsAfter` id that
  ///   is not configured;
  /// - [BuildExtensionCycleException] when dependencies form a cycle.
  /// {@endtemplate}
  Map<BuildPhase, List<BuildExtension>> resolve(List<BuildExtension> extensions);
}

/// {@template default_build_extension_order_resolver_class}
/// Deterministic [BuildExtensionOrderResolver] used by the default host.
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
/// - [BuildExtensionOrderResolver]
/// - [BuildExtension.resolvePriority]
/// - [BuildExtension.resolveRunsAfter]
/// {@endtemplate}
final class DefaultBuildExtensionOrderResolver implements BuildExtensionOrderResolver {
  /// {@template default_build_extension_order_resolver_constructor}
  /// Creates a stateless resolver.
  ///
  /// It takes no arguments and holds no configuration: the ordering rules are
  /// fixed by the class, and no state survives between [resolve] calls. A
  /// single instance can therefore be shared by the host and by tests, and it
  /// is `const` so a caller can create one at compile time.
  /// {@endtemplate}
  const DefaultBuildExtensionOrderResolver();

  @override
  Map<BuildPhase, List<BuildExtension>> resolve(List<BuildExtension> extensions) {
    final byId = <String, BuildExtension>{};
    for (final extension in extensions) {
      final id = extension.obtainId();
      if (byId.containsKey(id)) {
        throw BuildExtensionDuplicateIdException(id);
      }
      byId[id] = extension;
    }

    final knownIds = byId.keys.toList()..sort();
    for (final extension in extensions) {
      for (final dependency in extension.resolveRunsAfter()) {
        if (!byId.containsKey(dependency)) {
          throw BuildExtensionUnknownDependencyException(
            extensionId: extension.obtainId(),
            dependencyId: dependency,
            knownIds: knownIds,
          );
        }
      }
    }

    final result = <BuildPhase, List<BuildExtension>>{
      for (final phase in BuildPhase.values) phase: <BuildExtension>[],
    };

    for (final phase in BuildPhase.values) {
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
  /// [BuildExtensionCycleException] when no node is ready while some remain.
  /// {@endtemplate}
  List<BuildExtension> _orderPhase(List<BuildExtension> members) {
    if (members.isEmpty) return const [];

    final byId = {for (final member in members) member.obtainId(): member};
    final pending = <String, Set<String>>{
      for (final member in members)
        member.obtainId(): {
          for (final dependency in member.resolveRunsAfter())
            if (byId.containsKey(dependency)) dependency,
        },
    };

    final ordered = <BuildExtension>[];
    while (pending.isNotEmpty) {
      final ready = pending.entries
        .where((entry) => entry.value.isEmpty)
        .map((entry) => entry.key)
        .toList();

      if (ready.isEmpty) {
        throw BuildExtensionCycleException(_findCycle(pending));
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