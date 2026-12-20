part of 'cacheable_writer.dart';

/// {@template jetleaf_tools_cacheable_writer}
/// Writes all cache data to disk.
///
/// This is the final writer in the scanner hierarchy. It orchestrates
/// writing all metadata files (binary cache, JSON indexes) using the
/// data prepared by the scanner chain.
///
/// Two write paths exist:
/// - [write] refreshes only the side indexes and returns empty components;
/// - [writeWithComponents] persists declarations plus every index.
///
/// The matching read path is [CacheableReader].
/// {@endtemplate}
final class _CacheableWriter extends RuntimeCacheableScanner implements CacheableWriter {
  /// {@macro jetleaf_tools_cacheable_writer}
  const _CacheableWriter(super.projectRoot);

  /// Resolves the package name recorded on assets and packages.
  ///
  /// Prefers the root `pubspec.yaml` name, then the root package from
  /// [packages], then the first package, and finally
  /// [Constant.UNKNOWN_PACKAGE_NAME].
  String _resolveProjectPackageName(List<Package> packages) {
    final pubspec = File('${projectRoot.path}/${Constant.PUBSPEC_YAML_FILE_NAME}');
    if (pubspec.existsSync()) {
      try {
        for (final line in pubspec.readAsLinesSync()) {
          final trimmed = line.trim();
          if (trimmed.startsWith('name:')) {
            final name = trimmed.substring(5).trim();
            if (name.isNotEmpty) return name;
          }
        }
      } catch (_) {}
    }
    final rootPkg = packages.where((p) => p.getIsRootPackage()).firstOrNull;
    if (rootPkg != null && rootPkg.getName().isNotEmpty) {
      return rootPkg.getName();
    }
    return packages.firstOrNull?.getName() ?? Constant.UNKNOWN_PACKAGE_NAME;
  }

  /// Writes the side indexes without components.
  ///
  /// Creates the cache directory, prepares packages and assets, and writes the
  /// subclass, annotated-method, runtime-hint, package and asset JSON files.
  /// The returned [CacheSummary] has empty components because none were
  /// supplied; callers that have declarations must use
  /// [writeWithComponents].
  @override
  Future<CacheSummary> write({
    required String fingerprint,
    bool forTests = false,
  }) async {
    // Ensure cache directory exists
    final cacheDir = JetleafPaths.cacheDir(projectRoot, forTests: forTests);
    if (!cacheDir.existsSync()) {
      await cacheDir.create(recursive: true);
    }

    // Prepare all data
    final packages = await preparePackages();
    final assets = await prepareAssets(
      packageName: _resolveProjectPackageName(packages),
    );
    final subClassEntries = prepareSubClasses(
      [],
    ); // Components will be passed in
    final annotatedMethodEntries = prepareAnnotatedMethods(
      [],
    ); // Components will be passed in
    final runtimeHintEntries = prepareRuntimeHints(
      [],
    ); // Components will be passed in

    // Write JSON indexes
    await _writeSubClassesJson(subClassEntries, forTests);
    await _writeAnnotatedMethodsJson(annotatedMethodEntries, forTests);
    await _writeRuntimeHintsJson(runtimeHintEntries, forTests);
    await _writePackagesJson(packages, forTests);
    await _writeAssetsJson(assets, forTests);

    // Return summary (components will be added by the caller)
    return CacheSummary(
      components: [], // Will be populated by the caller
      packages: packages,
      assets: assets,
      fingerprint: fingerprint,
      subClassEntries: subClassEntries,
      annotatedMethodEntries: annotatedMethodEntries,
      runtimeHintEntries: runtimeHintEntries,
    );
  }

  /// Writes declarations and every side index.
  ///
  /// Creates the cache directory, prepares packages, assets and the three
  /// declaration-derived indexes, writes the binary component cache (with the
  /// fingerprint file) and then all JSON indexes. Returns a [CacheSummary]
  /// containing [components] and the prepared data.
  @override
  Future<CacheSummary> writeWithComponents({
    required List<ClassDeclaration> components,
    required String fingerprint,
    bool forTests = false,
    Map<String, int>? fileEntries,
  }) async {
    // Ensure cache directory exists
    final cacheDir = JetleafPaths.cacheDir(projectRoot, forTests: forTests);
    if (!cacheDir.existsSync()) {
      await cacheDir.create(recursive: true);
    }

    // Prepare all data
    final packages = await preparePackages();
    final assets = await prepareAssets(
      packageName: _resolveProjectPackageName(packages),
    );
    final subClassEntries = prepareSubClasses(components);
    final annotatedMethodEntries = prepareAnnotatedMethods(components);
    final runtimeHintEntries = prepareRuntimeHints(components);

    // Write binary cache
    await _writeBinaryCache(
      components,
      packages,
      assets,
      fingerprint,
      forTests,
      fileEntries: fileEntries,
    );
    await JetleafPaths.fingerprintFile(
      projectRoot,
      forTests: forTests,
    ).writeAsString('$fingerprint\n', flush: true);

    // Write JSON indexes
    await _writeSubClassesJson(subClassEntries, forTests);
    await _writeAnnotatedMethodsJson(annotatedMethodEntries, forTests);
    await _writeRuntimeHintsJson(runtimeHintEntries, forTests);
    await _writePackagesJson(packages, forTests);
    await _writeAssetsJson(assets, forTests);

    return CacheSummary(
      components: components,
      packages: packages,
      assets: assets,
      fingerprint: fingerprint,
      subClassEntries: subClassEntries,
      annotatedMethodEntries: annotatedMethodEntries,
      runtimeHintEntries: runtimeHintEntries,
    );
  }

  /// Serializes [components] and metadata into the binary cache file.
  ///
  /// [fileEntries] defaults to a snapshot taken at write time; callers that
  /// analyzed the project should pass the pre-analysis snapshot instead (see
  /// [CacheableWriter.writeWithComponents]). The manifest is required because
  /// a cache without it can never be proven stale.
  Future<void> _writeBinaryCache(
    List<ClassDeclaration> components,
    List<Package> packages,
    List<Asset> assets,
    String fingerprint,
    bool forTests, {
    Map<String, int>? fileEntries,
  }) async {
    final cacheFile = JetleafPaths.cacheFile(
      projectRoot,
      fingerprint,
      forTests: forTests,
    );
    // Without this manifest the cache can never be proven stale, so it is
    // validated (and invalidated) against the project's current sources.
    final entries = fileEntries ?? collectSourceFileEntries(projectRoot, forTests: forTests);
    final data = CacheSerializer.serialize(
      components,
      entries,
      packages: packages,
      assets: assets,
    );
    await cacheFile.writeAsBytes(data);
  }

  /// Writes the subclass graph as a parent-to-children JSON map.
  Future<void> _writeSubClassesJson(List<SubClassEntry> entries, bool forTests) async {
    final file = JetleafPaths.subclassesJson(projectRoot, forTests: forTests);
    final map = <String, List<String>>{};
    for (final entry in entries) {
      map[entry.parentQualifiedName] = entry.childQualifiedNames;
    }
    await file.writeAsString(JetleafJson.encode(map));
  }

  /// Writes annotated methods grouped by annotation name.
  ///
  /// Each method is stored as `{class, method, uri}` under its annotation.
  Future<void> _writeAnnotatedMethodsJson(List<AnnotatedMethodEntry> entries, bool forTests) async {
    final file = JetleafPaths.annotatedMethodsJson(
      projectRoot,
      forTests: forTests,
    );
    final map = <String, List<Map<String, String>>>{};
    for (final entry in entries) {
      map.putIfAbsent(entry.annotationName, () => []);
      map[entry.annotationName]!.add({
        'class': entry.className,
        'method': entry.methodName,
        'uri': entry.uri,
      });
    }
    await file.writeAsString(JetleafJson.encode(map));
  }

  /// Writes the runtime hint entries as a JSON list.
  Future<void> _writeRuntimeHintsJson(List<RuntimeHintEntry> entries, bool forTests) async {
    final file = JetleafPaths.hintRegistryJson(projectRoot, forTests: forTests);
    await file.writeAsString(JetleafJson.encode(entries.map((e) => e.toJson()).toList()));
  }

  /// Writes packages with their identity, root URI, and dependency lists.
  Future<void> _writePackagesJson(List<Package> packages, bool forTests) async {
    final file = JetleafPaths.packagesJson(projectRoot, forTests: forTests);
    await file.writeAsString(
      JetleafJson.encode(
        packages.map((p) => {
          'name': p.getName(),
          'version': p.getVersion(),
          'isRootPackage': p.getIsRootPackage(),
          'filePath': p.getFilePath(),
          'rootUri': p.getRootUri(),
          'dependencies': p.getDependencies().toList(),
          'devDependencies': p.getDevDependencies().toList(),
          'jetleafDependencies': p.getJetleafDependencies().toList(),
        }).toList(),
      ),
    );
  }

  /// Writes asset metadata (path, file name and owning package).
  Future<void> _writeAssetsJson(List<Asset> assets, bool forTests) async {
    final file = JetleafPaths.assetsJson(projectRoot, forTests: forTests);
    await file.writeAsString(
      JetleafJson.encode(
        assets.map((a) => {
          'filePath': a.getFilePath(),
          'fileName': a.getFileName(),
          'packageName': a.getPackageName(),
        }).toList(),
      ),
    );
  }
}