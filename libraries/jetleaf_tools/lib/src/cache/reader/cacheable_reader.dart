import 'package:jetleaf_core/lang.dart';

import '../scanner/cache_models.dart';
import '../scanner/cacheable_scanner.dart';

/// {@template jetleaf_tools_cacheable_reader}
/// Read-side facade of the cache scanner hierarchy.
///
/// Extends [RuntimeCacheableScanner], so it can load every JSON index written
/// by [CacheableWriter]: packages, assets, the subclass graph, annotated
/// methods and runtime hints.
///
/// The fingerprint file is used as the marker that a cache exists; the binary
/// component cache itself is loaded through `CacheManager`. A missing or
/// unreadable index is treated as empty, and [readAll] returns `null` only
/// when the cache as a whole cannot be read.
/// {@endtemplate}
final class CacheableReader extends RuntimeCacheableScanner {
  /// {@macro jetleaf_tools_cacheable_reader}
  const CacheableReader(super.projectRoot);

  /// Reads all cached data and returns a [CacheReadResult].
  ///
  /// Requires the fingerprint file for [forTests] or the production cache;
  /// without it, returns `null`. Otherwise loads packages, assets, subclass
  /// entries, annotated methods and runtime hints, and returns them together
  /// with the trimmed fingerprint.
  ///
  /// Each index loader is individually tolerant (missing or corrupt files
  /// produce empty lists), but any unexpected failure while reading the
  /// fingerprint or assembling the result returns `null`. The method never
  /// mutates the cache.
  Future<CacheReadResult?> readAll({bool forTests = false}) async {
    // Check if binary cache exists
    final fingerprintFile = JetleafPaths.fingerprintFile(
      projectRoot,
      forTests: forTests,
    );
    if (!fingerprintFile.existsSync()) return null;

    try {
      final fingerprint = await fingerprintFile.readAsString();

      // Load all cached data
      final packages = await loadPackages(forTests: forTests);
      final assets = await loadAssets(forTests: forTests);
      final subClassEntries = await loadSubClasses(forTests: forTests);
      final annotatedMethodEntries = await loadAnnotatedMethods(forTests: forTests);
      final runtimeHintEntries = await loadRuntimeHints(forTests: forTests);

      return CacheReadResult(
        fingerprint: fingerprint.trim(),
        packages: packages,
        assets: assets,
        subClassEntries: subClassEntries,
        annotatedMethodEntries: annotatedMethodEntries,
        runtimeHintEntries: runtimeHintEntries,
      );
    } catch (_) {
      return null;
    }
  }
}

/// {@template jetleaf_tools_cache_read_result}
/// Result of reading cached data.
///
/// Aggregates the fingerprint and every JSON index loaded by
/// [CacheableReader.readAll]. Component declarations are not part of this
/// result; they are read from the binary cache through `CacheManager`.
/// {@endtemplate}
final class CacheReadResult {
  /// Fingerprint stored with the cache, trimmed of trailing whitespace.
  final String fingerprint;

  /// Packages loaded from the package index.
  final List<Package> packages;

  /// Assets loaded from the asset index.
  final List<Asset> assets;

  /// Subclass graph loaded from the subclass index.
  final List<SubClassEntry> subClassEntries;

  /// Annotated methods loaded from the method index.
  final List<AnnotatedMethodEntry> annotatedMethodEntries;

  /// Runtime hints loaded from the hint index.
  final List<RuntimeHintEntry> runtimeHintEntries;

  /// {@macro jetleaf_tools_cache_read_result}
  const CacheReadResult({
    required this.fingerprint,
    required this.packages,
    required this.assets,
    required this.subClassEntries,
    required this.annotatedMethodEntries,
    required this.runtimeHintEntries,
  });
}