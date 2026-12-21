// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_plugin_reachability}
/// Read-only reachability view exposed to extensions.
///
/// The analyzer walks `import`, `export`, and `part` directives from the roots
/// and every file it reaches is kept; the rest may be pruned. The view is
/// available from the pruning phase onward through
/// `PluginContext.readReachability()`, which returns `null` before the walk.
///
/// ### Contract and invariants
/// - [reachablePaths] and [prunedPaths] are disjoint over the indexed files.
/// - [prunedPaths] is the only collection a build may delete from disk.
/// - Paths in [reachablePaths] and [prunedPaths] are normalized absolute paths;
///   [roots] are project-relative.
///
/// ### See Also
/// - `PluginContext.readReachability`
/// - `ReachabilityResult`
/// {@endtemplate}
abstract interface class PluginReachability {
  /// {@template jetleaf_plugin_reachability_class}
  /// Reflective [Class] handle for [PluginReachability].
  ///
  /// A [Class] descriptor is the runtime representation of a Dart type: its
  /// name, the package that declares it ([PackageNames.PLUGIN]) and its generic
  /// information. The framework's reflection layer keys type registries by
  /// these descriptors, so a stable handle lets code refer to the interface
  /// without building a new descriptor each time.
  ///
  /// The handle is created lazily on first access and reused afterwards. It
  /// carries no link declaration and uses the current protection domain.
  ///
  /// ### See Also
  /// - [Class]
  /// {@endtemplate}
  static final Class<PluginReachability> CLASS = Class<PluginReachability>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_reachability_reachable}
  /// Normalized absolute paths reached from the roots.
  ///
  /// The set is the closure of the import graph walk and always contains the
  /// roots themselves. Files that could not be read or parsed are still
  /// included because reachability is recorded before parsing, so a broken
  /// source is never pruned by accident.
  ///
  /// The set is not sorted and, in the host implementation, not immutable; sort
  /// it when you need a stable order.
  ///
  /// ### Returns
  /// The reached paths as normalized absolute path strings.
  ///
  /// ### See Also
  /// - [prunedPaths]
  /// - [roots]
  /// {@endtemplate}
  Set<String> get reachablePaths;

  /// {@template jetleaf_plugin_reachability_roots}
  /// Project-relative root paths, sorted.
  ///
  /// Roots are the entry points of the walk: project `lib/`, `bin/` (and
  /// `test/` when tests are included) sources, plus sources of Jetleaf packages
  /// seeded by their discovery policy. The list is sorted so equal inputs give
  /// equal reports.
  ///
  /// When it is empty the analyzer treats the whole project as reachable
  /// instead of pruning everything, which keeps a library package without
  /// entry points intact.
  ///
  /// ### Returns
  /// Sorted paths relative to the project root; possibly empty.
  /// {@endtemplate}
  List<String> get roots;

  /// {@template jetleaf_plugin_reachability_unresolved}
  /// Imports that could not be resolved during the walk.
  ///
  /// This is the report slot for directive URIs the resolver could not map to a
  /// file. The current walk is conservative: it skips an unresolvable edge
  /// rather than failing, which can only keep more files reachable, and it does
  /// not record the skipped URI. The list is therefore empty in the current
  /// implementation; it is kept so a stricter walk can populate it without
  /// changing the report shape.
  ///
  /// ### Returns
  /// The unresolved directive strings; empty today.
  /// {@endtemplate}
  List<String> get unresolvedImports;

  /// {@template jetleaf_plugin_reachability_pruned}
  /// Indexed files that were never reached, sorted.
  ///
  /// This is the complement of [reachablePaths] over every file the analyzer
  /// indexed, as normalized absolute paths, sorted for deterministic pruning.
  /// It is the only collection a build may prune.
  ///
  /// Because project sources are always roots, it normally holds dependency
  /// declarations that no reachable library imports, not the project's own
  /// files. A file that failed to parse is still in [reachablePaths], so it
  /// never appears here.
  ///
  /// ### Returns
  /// Sorted normalized absolute paths that are safe to delete; empty when
  /// everything was reached.
  ///
  /// ### Notes
  /// It is conservative, not an exact dependency graph: unresolved directives
  /// are skipped, so the walk can over-keep but never under-keep.
  ///
  /// ### See Also
  /// - [reachablePaths]
  /// {@endtemplate}
  List<String> get prunedPaths;
}
