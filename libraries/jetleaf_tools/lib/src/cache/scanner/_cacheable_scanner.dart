part of 'cacheable_scanner.dart';

// ==================================================== ASSET SCANNER =======================================================

/// {@template jetleaf_tools_asset_scanner}
/// Scans and caches asset metadata.
///
/// First link of the scanner hierarchy. It has no read/write cache contract of
/// its own; it contributes asset preparation to the final writer and asset
/// loading to [CacheableReader].
/// {@endtemplate}
class _AssetScanner extends CacheableScanner {
  /// {@macro jetleaf_tools_asset_scanner}
  const _AssetScanner(super.projectRoot);

  /// Prepares assets for caching by scanning the filesystem.
  ///
  /// Uses the canonical runtime resource discovery
  /// ([FileUtility.discoverAllResources]) first. When it throws or finds
  /// nothing, falls back to walking `lib/`, `bin/` and (unless [skipTests])
  /// `test/`, keeping non-Dart files with a known asset extension.
  ///
  /// [packageName] is recorded on every [MaterialAsset]. Content bytes are
  /// intentionally empty: the cache stores metadata only.
  Future<List<Asset>> prepareAssets({
    required String packageName,
    bool skipTests = false,
  }) async {
    try {
      final fileUtil = FileUtility.withDefaults();
      final discovered = await fileUtil.discoverAllResources(packageName, projectRoot);
      if (discovered.isNotEmpty) {
        return discovered;
      }
    } catch (_) {}

    final assets = <Asset>[];
    final dirs = [
      Directory('${projectRoot.path}/lib'),
      Directory('${projectRoot.path}/bin'),
    ];

    if (!skipTests) {
      dirs.add(Directory('${projectRoot.path}/test'));
    }

    for (final dir in dirs) {
      if (!dir.existsSync()) continue;

      await for (final entity in dir.list(recursive: true)) {
        if (entity is! File) continue;
        if (_isDartFile(entity.path)) continue;
        if (!_isAssetFile(entity.path)) continue;

        assets.add(
          MaterialAsset(
            filePath: entity.path,
            fileName: entity.uri.pathSegments.last,
            packageName: packageName,
            contentBytes: Uint8List(0), // Content not needed for cache metadata
          ),
        );
      }
    }

    return assets;
  }

  /// Loads cached assets from the JSON file.
  ///
  /// Reads `assetsJson` for [forTests] or the production cache and rebuilds
  /// [MaterialAsset] entries with empty content bytes. Returns an empty list
  /// when the file is missing or cannot be parsed.
  Future<List<Asset>> loadAssets({bool forTests = false}) async {
    final file = JetleafPaths.assetsJson(projectRoot, forTests: forTests);
    if (!file.existsSync()) return [];

    try {
      final content = await file.readAsString();
      final List<dynamic> data = jsonDecode(content);
      return data
          .map(
            (e) => MaterialAsset(
              filePath: e['filePath'] as String,
              fileName: e['fileName'] as String,
              packageName: e['packageName'] as String,
              contentBytes: Uint8List(
                0,
              ), // Content not needed for cache metadata
            ),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Whether [path] is a Dart source file and therefore not an asset.
  bool _isDartFile(String path) => path.endsWith(Constant.DART_FILE_EXTENSION);

  /// Whether [path] has one of the asset extensions the cache indexes.
  ///
  /// The whitelist covers configuration and text formats plus common web,
  /// image and font files; unknown extensions are ignored.
  bool _isAssetFile(String path) {
    const extensions = [
      'json',
      'yaml',
      'yml',
      'properties',
      'env',
      'png',
      'jpg',
      'jpeg',
      'gif',
      'svg',
      'ico',
      'woff',
      'woff2',
      'ttf',
      'eot',
      'xml',
      'txt',
      'csv',
    ];
    return extensions.any((ext) => path.endsWith('.$ext'));
  }

  /// Asset scanning is not a complete cache writer.
  ///
  /// Only `_CacheableWriter` implements the write contract; this override
  /// exists because [CacheableScanner] declares it.
  @override
  Future<CacheSummary> write({
    required String fingerprint,
    bool forTests = false,
  }) {
    throw UnsupportedOperationException('Use _CacheableWriter.write() instead');
  }

  /// Asset scanning is not a complete cache writer.
  ///
  /// See [write] for why this throws.
  @override
  Future<CacheSummary> writeWithComponents({
    required List<ClassDeclaration> components,
    required String fingerprint,
    bool forTests = false,
    Map<String, int>? fileEntries,
  }) {
    throw UnsupportedOperationException('Use _CacheableWriter.writeWithComponents() instead');
  }
}

// ==================================================== PACKAGE SCANNER =====================================================

/// {@template jetleaf_tools_package_scanner}
/// Scans and caches package metadata.
///
/// Extends [_AssetScanner] with package discovery, so the writer chain can
/// record the dependency graph next to the assets and the declaration cache.
/// {@endtemplate}
class _PackageScanner extends _AssetScanner {
  /// {@macro jetleaf_tools_package_scanner}
  const _PackageScanner(super.projectRoot);

  /// Prepares packages for caching by reading pubspec.yaml and package_config.json.
  ///
  /// Prefers the canonical package graph from
  /// [FileUtility.readPackageGraphDependencies]. When that throws or is empty,
  /// falls back to reading the root `pubspec.yaml` for the name and version and
  /// `.dart_tool/package_config.json` for dependency names, excluding the root
  /// package and SDK packages.
  ///
  /// Only the root package is returned. `devDependencies` stays empty because
  /// package_config does not distinguish it, and `jetleafDependencies` is the
  /// subset of dependencies whose name starts with `jetleaf`.
  Future<List<Package>> preparePackages() async {
    try {
      final fileUtil = FileUtility.withDefaults();
      final deps = await fileUtil.readPackageGraphDependencies(projectRoot);
      if (deps.isNotEmpty) {
        return deps;
      }
    } catch (_) {}

    final packages = <Package>[];

    // Read root package
    final pubspecFile = File('${projectRoot.path}/${Constant.PUBSPEC_YAML_FILE_NAME}');
    if (pubspecFile.existsSync()) {
      final content = pubspecFile.readAsStringSync();
      final name = _extractPackageName(content);
      final version = _extractPackageVersion(content);

      // Read package_config.json for dependency info
      final packageConfigFile = File('${projectRoot.path}/.dart_tool/package_config.json');
      final dependencies = <String>[];
      final devDependencies = <String>[];

      if (packageConfigFile.existsSync()) {
        try {
          final configContent = packageConfigFile.readAsStringSync();
          final config = jsonDecode(configContent) as Map<String, dynamic>;
          final packagesList = config['packages'] as List<dynamic>? ?? [];

          for (final pkg in packagesList) {
            final pkgMap = pkg as Map<String, dynamic>;
            final pkgName = pkgMap['name'] as String;
            if (pkgName != name && !pkgName.startsWith(Constant.DART_URI_PREFIX)) {
              dependencies.add(pkgName);
            }
          }
        } catch (_) {}
      }

      packages.add(
        MaterialPackage(
          name: name,
          version: version,
          isRootPackage: true,
          filePath: pubspecFile.path,
          rootUri: Uri.parse('package:$name/').toString(),
          dependencies: dependencies,
          devDependencies: devDependencies,
          jetleafDependencies: dependencies.where((d) => d.startsWith('jetleaf')).toList(),
        ),
      );
    }

    return packages;
  }

  /// Loads cached packages from the JSON file.
  ///
  /// Reads `packagesJson` for [forTests] or the production cache and rebuilds
  /// [MaterialPackage] entries. Optional fields fall back to their defaults
  /// (`false`, `null`, empty lists). Returns an empty list when the file is
  /// missing or cannot be parsed.
  Future<List<Package>> loadPackages({bool forTests = false}) async {
    final file = JetleafPaths.packagesJson(projectRoot, forTests: forTests);
    if (!file.existsSync()) return [];

    try {
      final content = await file.readAsString();
      final List<dynamic> data = jsonDecode(content);
      return data.map((e) => MaterialPackage(
        name: e['name'] as String,
        version: e['version'] as String,
        isRootPackage: e['isRootPackage'] as bool? ?? false,
        filePath: e['filePath'] as String?,
        rootUri: e['rootUri'] as String?,
        dependencies: (e['dependencies'] as List<dynamic>? ?? []).cast<String>(),
        devDependencies: (e['devDependencies'] as List<dynamic>? ?? []).cast<String>(),
        jetleafDependencies: (e['jetleafDependencies'] as List<dynamic>? ?? []).cast<String>(),
      )).toList();
    } catch (_) {
      return [];
    }
  }

  /// Reads the package `name:` entry from pubspec [content].
  ///
  /// Returns [Constant.UNKNOWN_PACKAGE_NAME] when no entry exists.
  String _extractPackageName(String content) {
    for (final line in content.split('\n')) {
      if (line.trimLeft().startsWith('name:')) {
        return line.split(':').last.trim();
      }
    }
    return Constant.UNKNOWN_PACKAGE_NAME;
  }

  /// Reads the package `version:` entry from pubspec [content].
  ///
  /// Returns `0.0.0` when no entry exists.
  String _extractPackageVersion(String content) {
    for (final line in content.split('\n')) {
      if (line.trimLeft().startsWith('version:')) {
        return line.split(':').last.trim();
      }
    }
    return '0.0.0';
  }
}

// ==================================================== SUBCLASS SCANNER ====================================================

/// {@template jetleaf_tools_subclass_scanner}
/// Computes and caches the subclass graph from class declarations.
///
/// Extends [_PackageScanner] with the parent-to-children index used by the
/// runtime type hierarchy.
/// {@endtemplate}
class _SubClassScanner extends _PackageScanner {
  /// {@macro jetleaf_tools_subclass_scanner}
  const _SubClassScanner(super.projectRoot);

  /// Prepares subclass entries by computing the graph from declarations.
  ///
  /// For every declaration, its superclass, interfaces and mixins become
  /// parent keys whose child is the declaration's qualified name. Entries are
  /// not deduplicated: a type reachable through several relations appears
  /// once per relation. Parents without declarations still get an entry.
  List<SubClassEntry> prepareSubClasses(List<ClassDeclaration> components) {
    final graph = <String, List<String>>{};

    for (final decl in components) {
      final superLink = decl.getSuperClass();
      if (superLink != null) {
        final superQn = superLink.getPointerQualifiedName();
        graph.putIfAbsent(superQn, () => []).add(decl.getQualifiedName());
      }

      for (final iface in decl.getInterfaces()) {
        graph
          .putIfAbsent(iface.getPointerQualifiedName(), () => [])
          .add(decl.getQualifiedName());
      }

      for (final mixin in decl.getMixins()) {
        graph
          .putIfAbsent(mixin.getPointerQualifiedName(), () => [])
          .add(decl.getQualifiedName());
      }
    }

    return graph.entries.map((e) => SubClassEntry(
      parentQualifiedName: e.key,
      childQualifiedNames: e.value,
    )).toList();
  }

  /// Loads cached subclass entries from the JSON file.
  ///
  /// Reads `subclassesJson` as a parent-to-children map. Returns an empty list
  /// when the file is missing or cannot be parsed.
  Future<List<SubClassEntry>> loadSubClasses({bool forTests = false}) async {
    final file = JetleafPaths.subclassesJson(projectRoot, forTests: forTests);
    if (!file.existsSync()) return [];

    try {
      final content = await file.readAsString();
      final Map<String, dynamic> data = jsonDecode(content);
      return data.entries.map((e) => SubClassEntry(
        parentQualifiedName: e.key,
        childQualifiedNames: (e.value as List<dynamic>).cast<String>(),
      )).toList();
    } catch (_) {
      return [];
    }
  }
}

// ================================================== ANNOTATED METHOD SCANNER ==============================================

/// {@template jetleaf_tools_annotated_method_scanner}
/// Computes and caches the annotated method index from class declarations.
///
/// For each method annotation, the index records the annotation and every
/// annotation it transitively extends, implements or is meta-annotated with.
/// The runtime can then find methods by annotation name without walking the
/// annotation hierarchy again.
/// {@endtemplate}
class _AnnotatedMethodScanner extends _SubClassScanner {
  /// {@macro jetleaf_tools_annotated_method_scanner}
  const _AnnotatedMethodScanner(super.projectRoot);

  /// Prepares annotated method entries by scanning declarations.
  ///
  /// For every method annotation of every declaration, adds the annotation
  /// itself and then walks its superclass, interfaces and meta-annotations
  /// recursively. `Object`, `ReflectableAnnotation` and `Target` are skipped,
  /// and a per-annotation-site visited set prevents cycles.
  ///
  /// [components] must contain the annotation declarations for the hierarchy
  /// to resolve; unknown names stop the walk for that branch. Entries are not
  /// deduplicated across methods, because each records a distinct method.
  List<AnnotatedMethodEntry> prepareAnnotatedMethods(List<ClassDeclaration> components) {
    final entries = <AnnotatedMethodEntry>[];
    final classByName = <String, ClassDeclaration>{
      for (final c in components) c.getName(): c,
    };

    for (final decl in components) {
      for (final method in decl.getMethods()) {
        for (final annotation in method.getAnnotations()) {
          final annName = annotation.getName();
          entries.add(
            AnnotatedMethodEntry(
              annotationName: annName,
              className: decl.getName(),
              methodName: method.getName(),
              uri: decl.getLibrary().getUri(),
            ),
          );

          // Recursively resolve extended/meta-annotated ancestors
          final visited = <String>{annName};
          void addAnnotationHierarchy(String currentName) {
            final annDecl = classByName[currentName];
            if (annDecl == null) return;

            final sc = annDecl.getSuperClass();
            if (sc != null) {
              final scName = sc.getName();
              if (scName.isNotEmpty && scName != 'Object' && scName != 'ReflectableAnnotation') {
                if (visited.add(scName)) {
                  entries.add(
                    AnnotatedMethodEntry(
                      annotationName: scName,
                      className: decl.getName(),
                      methodName: method.getName(),
                      uri: decl.getLibrary().getUri(),
                    ),
                  );
                  addAnnotationHierarchy(scName);
                }
              }
            }

            for (final iface in annDecl.getInterfaces()) {
              final ifaceName = iface.getName();
              if (ifaceName.isNotEmpty && ifaceName != 'ReflectableAnnotation') {
                if (visited.add(ifaceName)) {
                  entries.add(
                    AnnotatedMethodEntry(
                      annotationName: ifaceName,
                      className: decl.getName(),
                      methodName: method.getName(),
                      uri: decl.getLibrary().getUri(),
                    ),
                  );
                  addAnnotationHierarchy(ifaceName);
                }
              }
            }

            for (final metaAnn in annDecl.getAnnotations()) {
              final metaName = metaAnn.getName();
              if (metaName.isNotEmpty && metaName != 'Target') {
                if (visited.add(metaName)) {
                  entries.add(
                    AnnotatedMethodEntry(
                      annotationName: metaName,
                      className: decl.getName(),
                      methodName: method.getName(),
                      uri: decl.getLibrary().getUri(),
                    ),
                  );
                  addAnnotationHierarchy(metaName);
                }
              }
            }
          }

          addAnnotationHierarchy(annName);
        }
      }
    }

    return entries;
  }

  /// Loads cached annotated method entries from the JSON file.
  ///
  /// Reads `annotatedMethodsJson` as an annotation-to-methods map and flattens
  /// it back into entries. Missing per-method keys default to empty strings.
  /// Returns an empty list when the file is missing or cannot be parsed.
  Future<List<AnnotatedMethodEntry>> loadAnnotatedMethods({bool forTests = false}) async {
    final file = JetleafPaths.annotatedMethodsJson(
      projectRoot,
      forTests: forTests,
    );
    if (!file.existsSync()) return [];

    try {
      final content = await file.readAsString();
      final Map<String, dynamic> data = jsonDecode(content);
      final entries = <AnnotatedMethodEntry>[];

      for (final annotationEntry in data.entries) {
        final annotationName = annotationEntry.key;
        final methods = annotationEntry.value as List<dynamic>;

        for (final method in methods) {
          final methodMap = method as Map<String, dynamic>;
          entries.add(
            AnnotatedMethodEntry(
              annotationName: annotationName,
              className: methodMap['class'] as String? ?? '',
              methodName: methodMap['method'] as String? ?? '',
              uri: methodMap['uri'] as String? ?? '',
            ),
          );
        }
      }

      return entries;
    } catch (_) {
      return [];
    }
  }
}