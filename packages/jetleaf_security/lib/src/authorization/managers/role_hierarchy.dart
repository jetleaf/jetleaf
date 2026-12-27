import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;

import '../../core/identity/granted_authority.dart';
import '../../core/identity/simple_granted_authority.dart';

/// {@template role_hierarchy}
/// Defines reachability relationships between roles so that holding a
/// higher-level role implies holding every subordinate role.
///
/// Rules are expressed with `>` and may be separated by newlines, semicolons,
/// commas, or chained on one line. Several roles on one side of `>` are
/// siblings: `ADMIN > MODERATOR USER` means `ADMIN` implies both. A chain such
/// as `ADMIN > MODERATOR > USER` records two direct edges and expansion
/// discovers the transitive closure.
///
/// ```
/// ROLE_ADMIN > ROLE_MODERATOR
/// ROLE_MODERATOR > ROLE_USER
/// ```
///
/// ### Contract and invariants
/// - Setting a hierarchy replaces all previously configured rules atomically:
///   a parse failure leaves the previous rules untouched.
/// - Blank lines are ignored and whitespace around role names is trimmed.
/// - Every rule needs at least two role names separated by `>`; a malformed
///   rule is rejected with an [IllegalArgumentException] instead of being
///   silently skipped.
/// - Expansion includes the original authorities plus every reachable role.
/// - Cycles are safe: already-visited role names are never queued twice.
/// - The returned authorities are fresh [SimpleGrantedAuthority] instances in a
///   non-growable list.
///
/// ### Notes
/// A `RoleHierarchy` registered as a pod is shared by every request.
/// [updateHierarchy] mutates the receiver, so configure it at startup and do not
/// call it while requests are being authorized.
///
/// ### Example
/// ```dart
/// final hierarchy = RoleHierarchy('''
///   ROLE_ADMIN > ROLE_MODERATOR
///   ROLE_MODERATOR > ROLE_USER
/// ''');
///
/// final effective = hierarchy.obtainReachableGrantedAuthorities({
///   const SimpleGrantedAuthority('ROLE_ADMIN'),
/// });
/// print(effective.map((a) => a.obtainAuthority())); // ROLE_ADMIN, ROLE_MODERATOR, ROLE_USER
/// ```
/// {@endtemplate}
class RoleHierarchy {
  /// {@template role_hierarchy._direct_children}
  /// Direct child roles keyed by their parent role name.
  ///
  /// Transitive relationships are derived from these edges at query time rather
  /// than precomputed, so changing the hierarchy takes effect immediately. The
  /// map and its value sets are unmodifiable; [updateHierarchy] swaps the whole map
  /// for a freshly parsed one so readers never observe a half-built hierarchy.
  /// {@endtemplate}
  Map<String, Set<String>> _directChildren = const {};

  /// {@macro role_hierarchy}
  ///
  /// Parses [hierarchySpecification] when it is supplied and not blank.
  ///
  /// ### Parameters
  /// - [hierarchySpecification]: optional rule text; see [updateHierarchy].
  ///
  /// ### Throws
  /// [IllegalArgumentException] when a rule is malformed.
  RoleHierarchy([String? hierarchySpecification]) {
    if (hierarchySpecification != null && hierarchySpecification.trim().isNotEmpty) {
      updateHierarchy(hierarchySpecification);
    }
  }

  /// Parses and replaces the hierarchy rules from [hierarchySpecification].
  ///
  /// Supports newline-, semicolon- or comma-separated rules as well as chained
  /// rules such as `ROLE_ADMIN > ROLE_MODERATOR > ROLE_USER`. Several roles on
  /// one side of `>` are siblings. Parsing completes before the receiver is
  /// changed, so a malformed specification leaves the previous hierarchy intact.
  ///
  /// ### Parameters
  /// - [hierarchySpecification] — the text containing `>` separated role names.
  ///
  /// ### Returns
  /// Nothing; the parsed edges replace the current hierarchy.
  ///
  /// ### Throws
  /// [IllegalArgumentException] when a rule has no `>` or an empty role name
  /// (for example `ROLE_ADMIN`, `ROLE_ADMIN >`, or `ROLE_ADMIN >> ROLE_USER`).
  void updateHierarchy(String hierarchySpecification) {
    _directChildren = _parse(hierarchySpecification);
  }

  /// {@template role_hierarchy._parse}
  /// Parses [hierarchySpecification] into unmodifiable parent-to-children sets.
  ///
  /// Rules are separated by newlines, semicolons or commas. Within a rule,
  /// `>` separates levels and whitespace separates sibling role names. A rule
  /// with fewer than two levels, or an empty level, is rejected rather than
  /// silently dropped or joined across the gap.
  ///
  /// ### Parameters
  /// - [hierarchySpecification]: the rule text.
  ///
  /// ### Returns
  /// An unmodifiable map from each parent role to its unmodifiable child set.
  ///
  /// ### Throws
  /// [IllegalArgumentException] for a malformed rule.
  /// {@endtemplate}
  static Map<String, Set<String>> _parse(String hierarchySpecification) {
    final parsed = <String, Set<String>>{};
    for (final rawLine in hierarchySpecification.split(RegExp(r'[\r\n;,]+'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final levels = <Set<String>>[];
      for (final rawLevel in line.split('>')) {
        final names = rawLevel
            .trim()
            .split(RegExp(r'\s+'))
            .where((name) => name.isNotEmpty)
            .toSet();
        if (names.isEmpty) {
          throw IllegalArgumentException(
            'hierarchySpecification: Empty role name around ">" (got "$line")',
          );
        }
        levels.add(names);
      }

      if (levels.length < 2) {
        throw IllegalArgumentException(
          'hierarchySpecification: Rule needs at least two roles separated by ">" (got "$line")',
        );
      }

      for (var i = 0; i < levels.length - 1; i++) {
        for (final parent in levels[i]) {
          parsed.putIfAbsent(parent, () => <String>{}).addAll(levels[i + 1]);
        }
      }
    }

    return Map<String, Set<String>>.unmodifiable({
      for (final entry in parsed.entries)
        entry.key: Set<String>.unmodifiable(entry.value),
    });
  }

  /// Expands [authorities] with every directly and transitively implied role.
  ///
  /// ### Parameters
  /// - [authorities] — the authorities actually granted to a principal.
  ///
  /// ### Returns
  /// A non-growable list of [SimpleGrantedAuthority] objects containing the
  /// original role names and all roles reachable from them. Duplicate names are
  /// collapsed.
  List<GrantedAuthority> obtainReachableGrantedAuthorities(Iterable<GrantedAuthority> authorities) {
    final visited = <String>{};
    final queue = <String>[];

    for (final auth in authorities) {
      if (visited.add(auth.obtainAuthority())) {
        queue.add(auth.obtainAuthority());
      }
    }

    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      final children = _directChildren[current];
      if (children == null) continue;
      for (final child in children) {
        if (visited.add(child)) {
          queue.add(child);
        }
      }
    }

    return visited.map(SimpleGrantedAuthority.new).toList(growable: false);
  }
}