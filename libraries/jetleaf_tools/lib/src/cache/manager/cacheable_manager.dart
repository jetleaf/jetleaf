import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import '../source_manifest.dart';

part '_cacheable_manager.dart';

/// {@template scan_cache_manager}
/// Manages the scan cache files inside `.jetleaf/`.
///
/// Two separate caches are maintained:
/// - `.jetleaf/cache_<fingerprint>.bin` — production cache (skipTests: true)
/// - `.jetleaf/test/cache_<fingerprint>.bin` — test cache (skipTests: false)
///
/// This separation ensures that `runScan()` and `runTestScan()` each get
/// their own cache without cross-contamination.
///
/// The fingerprint selects the file: it is derived from the scanner
/// configuration by [generateFingerprint], so changing the configuration
/// naturally targets a different file instead of overwriting a valid one.
///
/// A cache is considered valid only when the file exists, deserializes, and
/// its recorded source manifest matches the current source tree (same files
/// and modification times). A corrupt or unreadable cache is never an error:
/// readers return `false`/`null` and the next scan rebuilds it.
///
/// This class is an abstract contract; the singleton [CacheManager] is the
/// only instance.
/// {@endtemplate}
abstract final class CacheableManager with EqualsAndHashCode {
  /// {@macro scan_cache_manager}
  ///
  /// Private so the contract cannot be instantiated or extended; the
  /// implementation lives in `_CacheableManager`.
  const CacheableManager._();

  /// Checks if a valid cache exists for [directory] with the given fingerprint.
  ///
  /// [directory] is the project root. [configFingerprint] selects the cache
  /// file name (default `default`). When [forTests] is true the test cache
  /// under `.jetleaf/test/` is checked, otherwise the production cache under
  /// `.jetleaf/`.
  ///
  /// Returns `true` only when the file exists, deserializes successfully, and
  /// its stored file manifest exactly matches the current source tree. An
  /// empty manifest is valid only when the project has no sources. I/O and
  /// format failures return `false` rather than throwing.
  bool isValid(Directory directory, { String configFingerprint = 'default', bool forTests = false});

  /// Loads the cache from disk. Returns null if cache doesn't exist or is invalid.
  ///
  /// Performs the same existence and manifest validation as [isValid] and
  /// returns the deserialized [CacheDeserializationResult] (components,
  /// libraries, packages, assets, subclasses, annotated methods and file
  /// entries) only when it is valid. Corrupt data returns `null`.
  CacheDeserializationResult? load(Directory directory, { String configFingerprint = 'default', bool forTests = false});

  /// Saves the cache to disk.
  ///
  /// Creates the cache directory when needed, snapshots the current source
  /// file entries, serializes [components] together with the optional
  /// metadata, and writes `cache_<configFingerprint>.bin` under the production
  /// or test cache directory of [projectRoot]. The write is flushed.
  ///
  /// [assets], [packages], [libraries], [subclasses] and [annotatedMethods]
  /// are persisted alongside the declarations so the AOT registry can be
  /// rebuilt from the cache alone.
  ///
  /// Saving does not validate the cache; callers decide when a scan result is
  /// complete enough to persist.
  Future<void> save(
    List<ClassDeclaration> components,
    Directory projectRoot, {
    String configFingerprint = 'default',
    bool forTests = false,
    List<Asset> assets = const [],
    List<Package> packages = const [],
    List<IndexedLibraryMeta> libraries = const [],
    Map<String, List<String>> subclasses = const {},
    Map<String, List<Map<String, String>>> annotatedMethods = const {},
  });

  /// Attempts to load any valid cache from the cache directory, regardless of fingerprint.
  ///
  /// Scans the production or test cache directory for `cache_*.bin` files,
  /// tries the largest first (most likely to be complete), and returns the
  /// first result that deserializes and passes manifest validation. Returns
  /// `null` when the directory is missing or no candidate is valid.
  CacheDeserializationResult? loadAny(Directory directory, {bool forTests = false});

  /// Deletes the cache file if it exists.
  ///
  /// Removes exactly the file for [configFingerprint] in the production or
  /// test cache directory. It is a no-op when the file is absent.
  Future<void> invalidate(Directory projectRoot, { String configFingerprint = 'default', bool forTests = false});

  /// Compares cached file entries against current filesystem state.
  ///
  /// Reads the first deserializable cache file in the production or test
  /// cache directory and compares its manifest with the current source tree,
  /// producing [CacheDiff] buckets:
  /// - `unchanged`: path exists and its modification time differs by at most
  ///   one second (filesystem timestamp tolerance);
  /// - `modified`: path exists but the modification time differs by more;
  /// - `removed`: cached path no longer exists;
  /// - `added`: current path was not in the cache.
  ///
  /// Returns `CacheDiff.empty()` when there is no cache directory or no
  /// readable entries.
  CacheDiff diff(Directory directory, {bool forTests = false});

  /// Generates a configuration fingerprint from scanner configuration properties.
  ///
  /// Hashes `skipTests`, the sorted [packagesToExclude] and [packagesToScan],
  /// and [enableTreeShaking] into an eight-character hexadecimal string.
  /// Sorting makes the fingerprint independent of list order. The result is
  /// used as the cache file suffix and to detect configuration changes.
  String generateFingerprint({
    required bool skipTests,
    List<String> packagesToExclude = const [],
    List<String> packagesToScan = const [],
    bool enableTreeShaking = false,
  });

  /// The manager is stateless, so every instance is equal.
  ///
  /// Returning an empty property list keeps [EqualsAndHashCode] consistent
  /// without inventing identity that the contract does not have.
  @override
  List<Object?> equalizedProperties() => [];
}

/// Singleton instance of [CacheableManager].
///
/// Stateless and constant; use this instead of constructing a manager. All
/// cache operations for the production and test caches go through it.
/// 
/// {@macro scan_cache_manager}
final CacheableManager CacheManager = _CacheableManager._();