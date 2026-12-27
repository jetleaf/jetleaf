import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import '../../file_utility/file_utility.dart';
import './cache_models.dart';
import 'package:jetleaf_core/lang.dart';

part '_cacheable_scanner.dart';

/// {@template jetleaf_tools_cache_summary}
/// Summary of what the cache writer discovered and wrote to disk.
///
/// Produced by [CacheableScanner.write] and
/// [CacheableScanner.writeWithComponents] and threaded into the runtime
/// manifest. It carries the declarations that were persisted together with
/// every side index written next to the binary cache.
///
/// The lists are already in their persisted form: components in scan order,
/// packages and assets as discovered, and the subclass / annotated-method /
/// runtime-hint entries derived from the declarations.
/// {@endtemplate}
final class CacheSummary {
  /// The components (class declarations) written to cache.
  final List<ClassDeclaration> components;

  /// The packages discovered.
  final List<Package> packages;

  /// The assets discovered.
  final List<Asset> assets;

  /// The fingerprint used for this cache.
  final String fingerprint;

  /// The subclass graph.
  final List<SubClassEntry> subClassEntries;

  /// The annotated method entries.
  final List<AnnotatedMethodEntry> annotatedMethodEntries;

  /// The runtime hint entries.
  final List<RuntimeHintEntry> runtimeHintEntries;

  /// The library metadata entries.
  final List<IndexedLibraryMeta> libraryMetas;

  /// {@macro jetleaf_tools_cache_summary}
  const CacheSummary({
    required this.components,
    required this.packages,
    required this.assets,
    required this.fingerprint,
    this.subClassEntries = const [],
    this.annotatedMethodEntries = const [],
    this.runtimeHintEntries = const [],
    this.libraryMetas = const [],
  });
}

/// {@template jetleaf_tools_cacheable_scanner}
/// Shared contract of the cache scanner hierarchy.
///
/// A scanner has two responsibilities:
/// 1. Prepare data for caching (write path).
/// 2. Load cached data into a usable form (read path).
///
/// The hierarchy is layered: each scanner adds one index (assets, packages,
/// subclass graph, annotated methods, runtime hints) and the final writer
/// implements [write] and [writeWithComponents]. [RuntimeCacheableScanner] is
/// the public entry point to the read helpers; [CacheableWriter] and
/// [CacheableReader] are the write and read facades.
///
/// Every scanner is rooted at [projectRoot]; all cache paths are derived from
/// it by `JetleafPaths`.
/// {@endtemplate}
abstract interface class CacheableScanner {
  /// The project root directory.
  ///
  /// Every cache path (binary cache, fingerprint file and JSON indexes) is
  /// resolved relative to this directory.
  final Directory projectRoot;

  /// {@macro jetleaf_tools_cacheable_scanner}
  const CacheableScanner(this.projectRoot);

  /// Writes all cache data to disk and returns a summary.
  ///
  /// Used when only the side indexes are being refreshed: the scanner chain
  /// prepares packages and assets, writes the JSON indexes, and returns a
  /// summary whose [CacheSummary.components] is empty. The final writer in the
  /// hierarchy implements this; intermediate scanners throw
  /// [UnsupportedError].
  ///
  /// [fingerprint] identifies the cache generation, and [forTests] selects
  /// the test cache directory.
  Future<CacheSummary> write({
    required String fingerprint,
    bool forTests = false,
  });

  /// Writes components to binary cache and returns the full summary.
  ///
  /// [fileEntries] maps project-relative source paths to their modification
  /// timestamps. Callers that analyzed the project should snapshot this
  /// *before* analysis and pass it in, so a save that lands mid-scan cannot
  /// be recorded as current against older declarations. When omitted, the
  /// entries are collected at write time.
  ///
  /// Implementations write the binary component cache, the fingerprint file
  /// and every JSON side index, then return a summary containing
  /// [components]. Intermediate scanners throw [UnsupportedOperationException].
  Future<CacheSummary> writeWithComponents({
    required List<ClassDeclaration> components,
    required String fingerprint,
    bool forTests = false,
    Map<String, int>? fileEntries,
  });
}

// ==================================================== RUNTIME HINT SCANNER ================================================

/// {@template jetleaf_tools_runtime_hint_scanner}
/// Detects and caches `RuntimeHint` implementations from class declarations.
///
/// Extends [_AnnotatedMethodScanner]. A declaration whose direct superclass is
/// `RuntimeHint` is recorded as `direct`; one extending `RuntimeHintProvider`
/// is recorded as `provider`.
///
/// This is the public read entry point: [CacheableReader] extends it to load
/// every index.
/// {@endtemplate}
class RuntimeCacheableScanner extends _AnnotatedMethodScanner {
  /// {@macro jetleaf_tools_runtime_hint_scanner}
  const RuntimeCacheableScanner(super.projectRoot);

  /// Prepares runtime hint entries by scanning declarations.
  ///
  /// Only the direct superclass simple name is considered, matching the two
  /// supported hint contracts. [components] is scanned without further
  /// filtering.
  List<RuntimeHintEntry> prepareRuntimeHints(List<ClassDeclaration> components) {
    final hints = <RuntimeHintEntry>[];

    for (final decl in components) {
      final superName = decl.getSuperClass()?.getName();
      if (superName == 'RuntimeHint' || superName == 'RuntimeHintProvider') {
        hints.add(
          RuntimeHintEntry(
            qualifiedName: decl.getQualifiedName(),
            name: decl.getName(),
            type: superName == 'RuntimeHintProvider' ? 'provider' : 'direct',
          ),
        );
      }
    }

    return hints;
  }

  /// Loads cached runtime hint entries from the JSON file.
  ///
  /// Each list element is decoded through [RuntimeHintEntry.fromJson]. Returns
  /// an empty list when the file is missing or cannot be parsed.
  Future<List<RuntimeHintEntry>> loadRuntimeHints({bool forTests = false}) async {
    final file = JetleafPaths.hintRegistryJson(projectRoot, forTests: forTests);
    if (!file.existsSync()) return [];

    try {
      final content = await file.readAsString();
      final List<dynamic> data = jsonDecode(content);
      return data
        .map((e) => RuntimeHintEntry.fromJson(e as Map<String, dynamic>))
        .toList();
    } catch (_) {
      return [];
    }
  }
}