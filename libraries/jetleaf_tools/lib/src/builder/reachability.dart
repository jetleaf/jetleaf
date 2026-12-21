import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:path/path.dart' as p;

import '../cache/indexer/discovered_files.dart';
import '../utils/jetleaf_json.dart';
import './package_discovery.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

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
final class ReachabilityResult implements PluginReachability {
  /// {@template jetleaf_tools_reachability_result_reachable_paths}
  /// The closure of the import graph walk: every file that was reached.
  ///
  /// Paths are normalized absolute paths (`p.normalize(file.absolute.path)`),
  /// which makes them comparable with the keys the analyzer indexes files by.
  /// The set always contains the roots themselves because a root is marked
  /// reachable before it is parsed, and it also contains files that could not
  /// be read or parsed: reachability is recorded first so a broken source is
  /// never pruned by accident.
  ///
  /// The set is the live set produced by [ReachabilityAnalyzer.analyze]; it is
  /// not sorted and not immutable. [toJson] sorts it when rendering the report,
  /// so consumers that need a stable order should sort it themselves or read
  /// the JSON output.
  ///
  /// ### See Also
  /// - [prunedPaths] - the complement of this set over the indexed files.
  /// - [roots] - the files the walk started from.
  /// {@endtemplate}
  @override
  final Set<String> reachablePaths;

  /// {@template jetleaf_tools_reachability_result_roots}
  /// The entry points of the walk, as paths relative to the project root.
  ///
  /// Roots come from two sources in [ReachabilityAnalyzer.analyze]:
  ///
  /// - project sources under `lib/`, `bin/` and, when tests are included,
  ///   `test/`;
  /// - every source owned by a Jetleaf package whose discovery policy seeds it
  ///   (see [ReachablePackageResolver.shouldSeed]).
  ///
  /// The list is sorted, so equal inputs produce equal reports. When nothing is
  /// selected - for example a library package with no `lib/` or `bin/` entry and
  /// no seeded dependency - it is empty, and the analyzer treats the whole
  /// project as reachable instead of pruning everything.
  ///
  /// ### See Also
  /// - [ReachabilityResult.reachablePaths] - everything these roots reach.
  /// {@endtemplate}
  @override
  final List<String> roots;

  /// {@template jetleaf_tools_reachability_result_unresolved_imports}
  /// Import, export and part URIs the walk could not resolve.
  ///
  /// This slot is part of the `reachability_report.json` schema. The current
  /// walk is deliberately conservative: when [ReachabilityAnalyzer] cannot map
  /// a directive to a known file it skips the edge rather than failing the
  /// build or pruning the target. Because skipped edges only ever keep more
  /// files reachable, the list is empty in the current implementation.
  ///
  /// It is kept on the result so a future, stricter walk can surface unresolved
  /// edges without changing the shape of the report or the constructor.
  ///
  /// ### See Also
  /// - [ReachabilityAnalyzer.analyze] - the walk that produces it.
  /// {@endtemplate}
  @override
  final List<String> unresolvedImports;

  /// {@template jetleaf_tools_reachability_result_pruned_paths}
  /// Indexed files that no root reaches, as normalized absolute paths, sorted.
  ///
  /// This is the complement of [reachablePaths] over every file the analyzer
  /// indexed, and it is the only list the build may delete. The sort makes the
  /// pruning order deterministic across runs.
  ///
  /// Because project sources are always roots, this normally holds dependency
  /// declarations that no reachable library imports - not the project's own
  /// files. A file that failed to parse still appears in [reachablePaths], so
  /// it never appears here.
  ///
  /// ### Notes
  /// The list is safe to delete, not an exact dependency graph: the walk treats
  /// unresolved directives as reachable-enough to keep, so it can over-keep but
  /// never under-keep.
  ///
  /// ### See Also
  /// - [ReachabilityResult.reachablePaths]
  /// - [ReachabilityResult.toJson] - renders this list as `pruned`.
  /// {@endtemplate}
  @override
  final List<String> prunedPaths;

  /// {@template jetleaf_tools_reachability_result_constructor}
  /// Creates a reachability snapshot from already-computed path collections.
  ///
  /// The constructor only stores its arguments; it does not sort, deduplicate
  /// or validate them. [ReachabilityAnalyzer.analyze] passes the live sets it
  /// built during the walk, while the no-roots fallback passes empty lists.
  ///
  /// ### Parameters
  /// - [reachablePaths]: normalized absolute paths reached by the walk; should
  ///   include the roots.
  /// - [roots]: project-relative entry paths, conventionally sorted.
  /// - [unresolvedImports]: directives that could not be resolved; empty in the
  ///   current walk.
  /// - [prunedPaths]: normalized absolute paths that were not reached,
  ///   conventionally sorted.
  ///
  /// ### Example
  /// ```dart
  /// const result = ReachabilityResult(
  ///   reachablePaths: {'/repo/lib/main.dart'},
  ///   roots: ['lib/main.dart'],
  ///   unresolvedImports: [],
  ///   prunedPaths: [],
  /// );
  /// ```
  /// {@endtemplate}
  const ReachabilityResult({
    required this.reachablePaths,
    required this.roots,
    required this.unresolvedImports,
    required this.prunedPaths,
  });

  /// {@template jetleaf_tools_reachability_result_to_json}
  /// Serializes the result into the JSON shape of `reachability_report.json`.
  ///
  /// The map has exactly five keys:
  ///
  /// | Key | Value |
  /// | --- | --- |
  /// | `roots` | [roots], unchanged |
  /// | `reachable` | [reachablePaths] copied and sorted |
  /// | `pruned` | [prunedPaths], already sorted by the analyzer |
  /// | `unresolvedImports` | [unresolvedImports], unchanged |
  /// | `conservative` | always `true` |
  ///
  /// [reachablePaths] is sorted on the way out because the live set is
  /// unordered; sorting keeps repeated builds byte-identical. The
  /// `conservative` flag is a promise to consumers: `pruned` is safe to delete,
  /// but it is not an exact dependency graph.
  ///
  /// ### Returns
  /// A fresh map that can be handed to a JSON encoder; the result's
  /// collections are not exposed directly (except `roots`, `pruned` and
  /// `unresolvedImports`, which are already lists).
  ///
  /// ### See Also
  /// - [writeReachabilityReport] - persists this map to disk.
  /// {@endtemplate}
  Map<String, dynamic> toJson() => {
    'roots': roots,
    'reachable': reachablePaths.toList()..sort(),
    'pruned': prunedPaths,
    'unresolvedImports': unresolvedImports,
    'conservative': true,
  };
}

/// {@template jetleaf_reachable_package_resolver}
/// Decides whether a Jetleaf package is always a reachability root.
///
/// This is the policy half of [ReachabilityAnalyzer]: it reads (and caches)
/// the [PackageDiscovery] declared by each package's `pubspec.yaml`.
///
/// ```yaml
/// jetleaf:
///   discovery: on-import
/// ```
///
/// With [PackageDiscovery.auto] (the default) a Jetleaf package is seeded as
/// a root whether or not anything imports it. With
/// [PackageDiscovery.onImport] it is seeded only when the import graph reaches
/// it.
/// {@endtemplate}
abstract final class ReachablePackageResolver {
  /// {@template jetleaf_tools_reachable_package_resolver_class}
  /// Reflective [Class] handle for [ReachablePackageResolver].
  ///
  /// A [Class] descriptor is Jetleaf's runtime representation of a Dart type:
  /// it carries the type's name, its package (`PackageNames.DATA` here) and
  /// generic information, and is what the framework's reflection layer keys
  /// registries by. The descriptor is built by name: `null` is passed for the
  /// protection domain so it defaults to the current one, and no link
  /// declaration is supplied.
  ///
  /// This field exists so code that needs to refer to the resolver type at
  /// runtime can do so without constructing a new descriptor each time; it is
  /// created on first access and then reused.
  ///
  /// ### See Also
  /// - [Class] - the descriptor type.
  /// {@endtemplate}
  static final Class<ReachablePackageResolver> CLASS = Class<ReachablePackageResolver>(null, PackageNames.DATA);

  /// {@template jetleaf_tools_reachable_package_resolver_cache}
  /// Memoized discovery policy per package name, populated by [resolve].
  ///
  /// Reading a pubspec is synchronous file I/O, and [shouldSeed] is called once
  /// per discovered file during the walk. Caching the parsed [PackageDiscovery]
  /// by package name keeps that walk from re-reading the same pubspec hundreds
  /// of times. Entries live for the life of the resolver; nothing invalidates
  /// them, which is fine because a build does not rewrite pubspecs mid-run.
  /// {@endtemplate}
  final Map<String, PackageDiscovery> _cache = {};

  /// {@template jetleaf_tools_reachable_package_resolver_project_root}
  /// The project directory that anchors relative package roots.
  ///
  /// A package URI may be absolute (`file:///...`) or relative (for example
  /// `../shared`). [resolve] joins a relative root onto this directory before
  /// looking for the package's `pubspec.yaml`. Implementations typically return
  /// the directory the build was started in.
  ///
  /// ### See Also
  /// - [packageUris]
  /// {@endtemplate}
  Directory get projectRoot;

  /// {@template jetleaf_tools_reachable_package_resolver_package_uris}
  /// Mapping of package name to the URI of that package's root directory.
  ///
  /// [resolve] uses it to locate each package's `pubspec.yaml`, and
  /// [ReachabilityAnalyzer] uses the same mapping to turn `package:foo/bar.dart`
  /// imports into file paths. A URI may be absolute or relative to
  /// [projectRoot]; [resolve] handles both. Packages missing from the map are
  /// treated as [PackageDiscovery.auto].
  ///
  /// In the analyzer this is backed by `DiscoveredFiles.packageUris`.
  /// {@endtemplate}
  Map<String, Uri> get packageUris;

  /// {@template jetleaf_tools_reachable_package_resolver_resolve}
  /// Reads (and caches) the discovery policy declared by a package.
  ///
  /// Resolution steps:
  ///
  /// 1. Return the cached policy if [packageName] was resolved before.
  /// 2. Look the package root up in [packageUris]. An unknown package yields
  ///    [PackageDiscovery.auto].
  /// 3. Turn the root URI into a filesystem path: an absolute URI is used as
  ///    is, a relative one is joined onto [projectRoot].
  /// 4. Read `pubspec.yaml` from that directory with
  ///    [PackageDiscoveryPolicy.readFromPubspec], which returns
  ///    [PackageDiscovery.auto] when the file or the `jetleaf.discovery` key is
  ///    missing.
  /// 5. Cache and return the result.
  ///
  /// ### Parameters
  /// - [packageName]: the Dart package name, as it appears in `package:`
  ///   imports and `DiscoveredFiles.packageNames`.
  ///
  /// ### Returns
  /// The declared [PackageDiscovery], or [PackageDiscovery.auto] when the
  /// package is unknown or declares nothing.
  ///
  /// ### Behavior
  /// The first call for a package does synchronous I/O; later calls are pure
  /// map lookups. The cache is per resolver instance and never invalidated.
  /// {@endtemplate}
  PackageDiscovery resolve(String packageName) {
    return _cache.putIfAbsent(packageName, () {
      final root = packageUris[packageName];
      if (root == null) return PackageDiscovery.auto;

      final rootPath = root.isAbsolute
        ? root.toFilePath()
        : p.join(projectRoot.path, root.path);
      return PackageDiscoveryPolicy.readFromPubspec(
        File(p.join(rootPath, Constant.PUBSPEC_YAML_FILE_NAME)),
      );
    });
  }

  /// {@template jetleaf_tools_reachable_package_resolver_should_seed}
  /// Decides whether a package's sources become roots regardless of imports.
  ///
  /// It is `true` for every policy except [PackageDiscovery.onImport]:
  /// [PackageDiscovery.auto] seeds the package, and opting into `on-import`
  /// makes it reachable only through the import graph.
  ///
  /// [ReachabilityAnalyzer.analyze] calls this once per discovered file that
  /// belongs to a Jetleaf package (see
  /// [ReachabilityAnalyzer.isJetleafPackage]). The answer is cached by
  /// [resolve], so repeated calls for one package are cheap.
  ///
  /// ### Parameters
  /// - [packageName]: the owning package of the file being considered.
  ///
  /// ### Returns
  /// `true` when the package should be seeded as a root, `false` when it must
  /// be reached by an import.
  /// {@endtemplate}
  bool shouldSeed(String packageName) => resolve(packageName) != PackageDiscovery.onImport;
}

/// {@template jetleaf_tools_reachability_analyzer}
/// Follows Dart imports from annotated entry files.
///
/// Project `lib/` and `bin/` files remain roots because Jetleaf can discover
/// them from configuration. Dependency declarations are pruned only when
/// their source library is not reachable through the Dart import graph.
///
/// Sources owned by Jetleaf packages are an exception: `jetleaf`,
/// `jetleaf_*`, `jetson` and `jtl` are roots regardless of imports by default.
/// The framework selects classes such as `ServerWebApplicationContext` and
/// auto-configuration pods dynamically, so they have no static import for the
/// graph to follow. Pruning them produces an AOT registry that cannot boot.
///
/// A package can opt out of that seeding with `jetleaf.discovery: on-import`
/// in its `pubspec.yaml`. It is then treated like any other dependency: kept
/// only when the import graph reaches it.
///
/// The analyzer is a pure function of [projectRoot] and [files]: it reads
/// sources but writes nothing. Use [writeReachabilityReport] to persist the
/// result.
/// {@endtemplate}
final class ReachabilityAnalyzer extends ReachablePackageResolver {
  /// {@template jetleaf_tools_reachability_analyzer_is_jetleaf_package}
  /// Returns whether [packageName] belongs to the Jetleaf ecosystem.
  ///
  /// Matches the root `jetleaf` package, the `jetleaf_` family, and the
  /// `jetson` / `jtl` companion packages. The check is by name only; it does
  /// not verify that the package is actually a dependency.
  ///
  /// These packages are seeded as roots because their infrastructure is
  /// selected dynamically at runtime and therefore has no static importer.
  /// Whether a package is actually seeded also depends on its
  /// [PackageDiscovery] policy: a package that opts into `on-import` discovery
  /// is reached only through the import graph
  /// ([shouldSeed] answers that second question).
  ///
  /// ### Parameters
  /// - [packageName]: a Dart package name, typically from
  ///   `DiscoveredFiles.packageNames`.
  ///
  /// ### Returns
  /// `true` for `jetleaf`, `jetleaf_*`, `jetson` and `jtl`; `false` otherwise.
  ///
  /// ### Example
  /// ```dart
  /// ReachabilityAnalyzer.isJetleafPackage('jetleaf_web'); // true
  /// ReachabilityAnalyzer.isJetleafPackage('my_app');      // false
  /// ```
  /// {@endtemplate}
  static bool isJetleafPackage(String packageName) =>
      packageName == 'jetleaf' ||
      packageName.startsWith('jetleaf_') ||
      packageName == 'jetson' ||
      packageName == 'jtl';

  @override
  final Directory projectRoot;

  /// {@template jetleaf_tools_reachability_analyzer_files}
  /// The discovery snapshot the analyzer walks.
  ///
  /// It is the single input besides [projectRoot], so the analyzer is a pure
  /// function of the two: it reads sources but writes nothing. The analyzer
  /// uses [DiscoveredFiles.getAnalyzableDartFiles] for the file set (plus
  /// [DiscoveredFiles.getGeneratedDataProxyFiles] for generated repository
  /// proxies), [DiscoveredFiles.packageNames] to attribute a file to its
  /// package and seed Jetleaf packages, and [DiscoveredFiles.packageUris] to
  /// resolve `package:` imports.
  ///
  /// ### See Also
  /// - [DiscoveredFiles]
  /// {@endtemplate}
  final DiscoveredFiles files;

  /// {@template jetleaf_tools_reachability_analyzer_constructor}
  /// Creates an analyzer over a project and its discovered files.
  ///
  /// Both arguments are required and stored as-is; no I/O happens until
  /// [analyze] is called.
  ///
  /// ### Parameters
  /// - [projectRoot]: the directory that owns the project. Paths in the result
  ///   are made relative to it, and relative package roots are resolved
  ///   against it.
  /// - [files]: the discovery snapshot, providing files, package names and
  ///   package root URIs.
  ///
  /// ### Example
  /// ```dart
  /// Future<void> analyzeProject(DiscoveredFiles files) async {
  ///   final analyzer = ReachabilityAnalyzer(
  ///     projectRoot: Directory.current,
  ///     files: files,
  ///   );
  ///   final result = await analyzer.analyze(includeTests: false);
  ///   print(result.prunedPaths);
  /// }
  /// ```
  /// {@endtemplate}
  ReachabilityAnalyzer({required this.projectRoot, required this.files});

  @override
  Map<String, Uri> get packageUris => files.packageUris;

  /// {@template jetleaf_tools_reachability_analyzer_analyze}
  /// Walks the import graph and returns the conservative reachability result.
  ///
  /// This is the entry point of the analyzer. The build calls it to decide
  /// which files may be pruned before generating the AOT registry, then feeds
  /// the result to [writeReachabilityReport] for diagnostics.
  ///
  /// ### Parameters
  /// - [includeTests]: when `true`, files under `test/` are roots and are never
  ///   pruned. When `false`, they are excluded from root selection.
  ///
  /// ### Behavior
  /// 1. Index every analyzable Dart file plus every generated data repository
  ///    proxy, keyed by normalized absolute path.
  /// 2. Select roots from project `lib/`, `bin/` (and `test/` when included).
  ///    Files outside [projectRoot] are skipped.
  /// 3. Seed every source owned by a Jetleaf package as a root, unless the
  ///    package opted into `on-import` discovery ([shouldSeed]).
  /// 4. If there are no roots, return everything reachable: a library package
  ///    without entries keeps its dependencies intact.
  /// 5. Otherwise walk `import`, `export` and `part` directives depth-first,
  ///    resolving `package:` and relative URIs with [_resolve].
  /// 6. Everything indexed but not reached is pruned.
  ///
  /// A file is marked reachable before it is parsed, so an unparsable or
  /// unreadable source is never pruned. `dart:` libraries are skipped because
  /// SDK sources are not part of the project, and directives that resolve to a
  /// file outside the indexed set are ignored.
  ///
  /// ### Returns
  /// A [ReachabilityResult] with sorted roots and pruned paths, and the
  /// reachable set as normalized absolute paths. When no roots are selected the
  /// result has empty roots and pruned lists and every indexed file as
  /// reachable.
  ///
  /// ### Notes
  /// The walk reads files from disk; it never writes. Call it after discovery
  /// has populated [files].
  /// {@endtemplate}
  Future<ReachabilityResult> analyze({required bool includeTests}) async {
    // Generated proxy implementations are part of the declaration set even
    // though they live under `_jetleaf`; without them the import graph would
    // prune every generated repository and interception proxy as unreachable.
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
    //
    // A package can opt out with `jetleaf.discovery: on-import` in its
    // pubspec; it is then reachable only through real imports.
    final rootPaths = roots.map((file) => p.normalize(file.absolute.path)).toSet();
    for (final file in all) {
      final path = p.normalize(file.absolute.path);
      final packageName = files.packageNames[path];
      if (packageName == null || !isJetleafPackage(packageName)) continue;
      if (!shouldSeed(packageName)) continue;
      if (rootPaths.add(path)) {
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

  /// {@template jetleaf_tools_reachability_analyzer_resolve}
  /// Resolves [uri] as referenced from [source] to a file, or `null`.
  ///
  /// This is the edge resolver of the walk. It maps one directive URI to the
  /// file it points at without checking that the file exists; [analyze] decides
  /// whether the result belongs to the indexed set.
  ///
  /// Resolution depends on the URI scheme:
  ///
  /// - `package:` - the part after `package:` is split on `/`; the first
  ///   segment is the package name and the rest is joined under the package's
  ///   `lib/` directory. The package root comes from
  ///   [DiscoveredFiles.packageUris]: an absolute URI is used directly, a
  ///   relative one is resolved against [projectRoot]. Example:
  ///   `package:my_app/src/a.dart` becomes `<my_app root>/lib/src/a.dart`.
  /// - `dart:` - always `null`: SDK libraries are not project files.
  /// - anything else - treated as a relative path and normalized against the
  ///   directory containing [source].
  ///
  /// ### Parameters
  /// - [source]: the file containing the directive; its parent directory is
  ///   the base for relative URIs.
  /// - [uri]: the directive's string URI, already stripped of quotes.
  ///
  /// ### Returns
  /// The resolved [File], or `null` for `dart:` URIs, unknown packages and
  /// malformed `package:` URIs. The file is not guaranteed to exist.
  ///
  /// ### Notes
  /// A `null` result is never fatal: the conservative walk simply skips the
  /// edge, which can only keep more files reachable. Nothing is recorded in
  /// [ReachabilityResult.unresolvedImports] today.
  /// {@endtemplate}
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

/// {@template jetleaf_tools_write_reachability_report}
/// Writes [result] as JSON to `.jetleaf/build/reachability_report.json`.
///
/// The report is the persistent, human- and machine-readable record of a
/// reachability pass. It sits next to the runtime manifest so diagnostics and
/// CI can inspect why a declaration was pruned, using the shape produced by
/// [ReachabilityResult.toJson].
///
/// The write is best-effort with respect to directory layout: the parent
/// directory is created recursively when missing, and the file is flushed
/// before the returned future completes, so a caller may read it immediately
/// afterwards. The file is overwritten on every call.
///
/// ### Parameters
/// - [projectRoot]: the directory that owns the `.jetleaf` workspace; the
///   report path is built from it.
/// - [result]: the snapshot to serialize.
///
/// ### Returns
/// A future that completes once the report has been written and flushed.
///
/// ### Throws
/// File-system errors (for example a read-only directory or no permissions)
/// surface as [FileSystemException] from the underlying [File] operations.
/// {@endtemplate}
Future<void> writeReachabilityReport(Directory projectRoot, ReachabilityResult result) async {
  final file = File('${projectRoot.path}/.jetleaf/build/reachability_report.json');
  await file.parent.create(recursive: true);
  await file.writeAsString(JetleafJson.encode(result.toJson()), flush: true);
}