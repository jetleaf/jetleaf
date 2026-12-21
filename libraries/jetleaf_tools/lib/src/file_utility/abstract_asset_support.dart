import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:jetleaf_core/lang.dart';
import './abstract_file_utility.dart';
import './abstract_part_file_utility.dart';

/// {@template jetleaf_tools_abstract_asset_support_filter}
/// Signature for file-level asset filtering during filesystem scans.
///
/// A [_Filter] is invoked for every file encountered while recursively
/// traversing directories during asset discovery. [_scanWithFilter] calls it
/// with the absolute file path and the lower-cased extension before reading
/// the file, so a filter decides cheaply whether the file is even opened.
///
/// Implementations should be **pure predicates**:
/// - They must not perform I/O
/// - They must not mutate external state
///
/// Returning `true` indicates that the file should be included
/// as an asset; returning `false` excludes it.
///
/// ### Parameters
/// - [filePath]: Absolute path to the file being evaluated
/// - [extension]: Lower-cased file extension (including the leading `.`),
///   derived from [filePath]
///
/// ### Returns
/// `true` to include the file as an asset, `false` to skip it.
///
/// ### Contract and invariants
/// - The predicate must be deterministic for the same arguments; the scan
///   may call it once per file.
/// - A filter that throws aborts the surrounding scan; it should therefore
///   handle its own edge cases.
///
/// ### Typical Use Cases
/// - Excluding Dart source files (`.dart`)
/// - Ignoring configured extensions (e.g. `.md`, `.lock`)
/// - Restricting discovery to user-specified asset types
/// - Preventing duplicate discovery from canonical directories
///
/// ### Example
/// ```dart
/// final _Filter filter = (String path, String ext) {
///   if (ext == '.dart') return false;
///   return ext == '.json' || ext == '.yaml';
/// };
/// ```
/// {@endtemplate}
typedef _Filter = bool Function(String filePath, String extension);

/// {@template jetleaf_tools_abstract_asset_support}
/// Base class providing **comprehensive asset discovery infrastructure**
/// for Jetleaf-based applications and frameworks.
///
/// This class encapsulates all logic required to locate, load, and
/// aggregate resource assets from multiple sources, including:
///
/// - The current application project
/// - All resolved package dependencies
///
/// It is the shared base for concrete asset loaders: subclasses inherit the
/// scanning pipeline and the filtering rules, and typically expose a
/// higher-level API that calls [discoverAllResources].
///
/// ### Responsibilities
///
/// `AbstractAssetSupport` is responsible for:
///
/// - Walking filesystem trees efficiently
/// - Applying configurable asset filters
/// - Preventing duplicate asset discovery
/// - Associating assets with their originating packages
/// - Handling I/O errors gracefully
///
/// ### Contract and invariants
/// - Assets are returned as [Asset] values; each carries its owning package
///   name, so two identical files from different packages remain distinct.
/// - Files under the canonical resource directories are discovered by
///   [_scanDefaultDirectories] only; [_scanRootForExtensions] excludes them
///   to avoid duplicates.
/// - Scanning is best effort: unreadable files are reported through the
///   warning callback and skipped instead of aborting the whole scan.
///
/// ### Design Notes
///
/// - This class is **abstract** and intended to be extended
///   by concrete build-time or runtime asset loaders
/// - Asset discovery is **eager**: file contents are read
///   fully into memory
/// - Discovery is **order-preserving** within each phase
///
/// ### Performance Considerations
///
/// - Directory traversal is recursive and I/O heavy
/// - Consumers are strongly encouraged to cache results
/// - Dependency scanning can be restricted via configuration
///
/// ### See Also
/// - [Asset]
/// - [AbstractPartFileUtility]
/// - `MaterialAsset`
/// - `GenerativeAsset`
/// {@endtemplate}
abstract class AbstractAssetSupport extends AbstractPartFileUtility {
  /// {@template jetleaf_tools_abstract_asset_support_constructor}
  /// Creates a new [AbstractAssetSupport] instance.
  ///
  /// This constructor wires together shared infrastructure required
  /// for asset discovery, including configuration access, logging,
  /// and isolate-safe execution utilities.
  ///
  /// All parameters are forwarded directly to the base
  /// [AbstractPartFileUtility] constructor.
  ///
  /// ### Parameters
  ///
  /// - [configuration]:
  ///   Global configuration controlling asset discovery behavior,
  ///   including extension filters and package inclusion rules.
  ///
  /// - [onError]:
  ///   Callback invoked for **fatal or unrecoverable errors**
  ///   during scanning or reflection.
  ///
  /// - [onInfo]:
  ///   Callback for informational progress messages.
  ///
  /// - [onWarning]:
  ///   Callback for non-fatal issues such as unreadable files.
  ///
  /// - [tryOutsideIsolate]:
  ///   Utility function used to execute blocking or unsafe operations
  ///   outside the current isolate when required.
  ///
  /// ### Notes
  ///
  /// - This constructor performs **no I/O**
  /// - Package configuration is loaded lazily
  /// - Asset discovery does not begin until explicitly requested
  /// {@endtemplate}
  AbstractAssetSupport(super.configuration, super.onError, super.onInfo, super.onWarning, super.tryOutsideIsolate);

  /// {@template jetleaf_tools_abstract_asset_support_discover_all_resources}
  /// Discovers **all resource assets** available to the current application,
  /// including:
  /// - Project-local resources
  /// - Dependency resources
  ///
  /// This method serves as the **primary asset discovery pipeline** in Jetleaf.
  /// It aggregates assets from multiple sources into a single, unified list.
  ///
  /// ### Discovery Phases
  ///
  /// The discovery process runs in the following order:
  ///
  /// #### 1. User Project Scan
  /// Scans the current project root for resources:
  /// - **Default directories** (`resources/`, `assets/`, and `lib/` variants)
  /// - **Root-level extension-based assets** (based on configuration)
  ///
  /// #### 2. Dependency Scan
  /// Iterates over all resolved package dependencies and performs the same
  /// scanning strategy as the user project, subject to package filters.
  ///
  /// Packages are skipped if:
  /// - They appear in `configuration.packagesToExclude`, or
  /// - They are not listed in `configuration.packagesToScan` (when non-empty)
  ///
  /// ### Parameters
  /// - [currentPackageName]: Name of the root application package
  /// - [projectRoot]: Optional root directory of the project (defaults to the current directory)
  ///
  /// ### Returns
  /// A flat list of all discovered [Asset] instances, including duplicates
  /// if they originate from different packages or sources. The list preserves
  /// discovery order: project default directories, project root extensions,
  /// then each dependency in package-config order.
  ///
  /// ### Behavior
  /// - If the package configuration has not been loaded yet, it is loaded
  ///   first for [projectRoot].
  /// - Progress is reported through the informational callback; unreadable
  ///   files are reported as warnings and skipped rather than failing the
  ///   whole discovery.
  /// - When `configuration.searchAssetExtensionsInProjectOnly` is `true`,
  ///   dependency roots are not scanned for extension-based assets, though
  ///   their default directories are still scanned.
  ///
  /// ### Notes
  /// - Asset discovery is **I/O intensive** and should not be run repeatedly
  ///   without caching.
  /// - This method assumes package configuration has been loaded; if not,
  ///   it will load it automatically.
  ///
  /// ### Example
  /// ```dart
  /// final assets = await discoverAllResources('my_app');
  /// for (final asset in assets) {
  ///   print('${asset.packageName}: ${asset.fileName}');
  /// }
  /// ```
  /// {@endtemplate}
  Future<List<Asset>> discoverAllResources(String currentPackageName, [Directory? projectRoot]) async {
    if (packageConfigCache == null) {
      await loadPackageConfig(projectRoot);
    }

    final List<Asset> allResources = [];
    final currentProjectRoot = (projectRoot ?? Directory.current).path;

    // 1. Scan user's project
    onInfo('🔍 Scanning user project for resources...', true);
    
    // 1a. Scan default directories (all non-Dart files)
    allResources.addAll(await _scanDefaultDirectories(currentProjectRoot, currentPackageName));
    
    // 1b. Scan project root for specific extensions
    allResources.addAll(await _scanRootForExtensions(currentProjectRoot, currentPackageName));

    // 2. Scan dependencies
    onInfo('🔍 Scanning all dependencies for resources...', true);
    for (final dep in (packageConfigCache ?? <PackageConfigEntry>[])) {
      final depPackagePath = dep.absoluteRootPath;
      final packageName = dep.name;

      // Check if package should be scanned
      if (!_shouldScanPackage(packageName)) continue;
      
      final depRoot = Directory(depPackagePath);
      if (!depRoot.existsSync()) continue;

      // 2a. Scan default directories in dependency
      allResources.addAll(await _scanDefaultDirectories(depPackagePath, packageName));
      
      // 2b. Scan dependency root for specific extensions
      if (configuration.searchAssetExtensionsInProjectOnly) {
        continue;
      } else {
        allResources.addAll(await _scanRootForExtensions(depPackagePath, packageName));
      }
    }

    return allResources;
  }

  /// {@template jetleaf_tools_abstract_asset_support_scan_default_directories}
  /// Scans the **default resource directories** within a package root
  /// and returns all matching non-Dart assets.
  ///
  /// Default directories include:
  /// - `<root>/resources`
  /// - `<root>/lib/resources`
  /// - `<root>/assets`
  /// - `<root>/lib/assets`
  ///
  /// These locations are treated as **canonical asset roots**, and all
  /// non-Dart files within them are included unless explicitly ignored
  /// by configuration. Each existing directory is scanned recursively; a
  /// missing directory is skipped silently.
  ///
  /// ### Filtering Rules
  /// - `.dart` files are always excluded
  /// - Extensions listed in
  ///   `configuration.assetExtensionsToIgnoreSearch` are excluded
  ///   (compared case-insensitively against the lower-cased extension)
  /// - All remaining files are included
  ///
  /// ### Parameters
  /// - [rootPath]: Absolute path to the package root
  /// - [packageName]: Name of the package owning the resources
  ///
  /// ### Returns
  /// A list of [Asset] instances discovered in default directories, in
  /// directory order and then traversal order.
  ///
  /// ### See Also
  /// - [_getSearchDirectories]
  /// - [_scanRootForExtensions]
  /// {@endtemplate}
  Future<List<Asset>> _scanDefaultDirectories(String rootPath, String packageName) async {
    final List<Asset> resources = [];
    
    final defaultDirs = _getSearchDirectories(rootPath);
    
    for (final dir in defaultDirs) {
      if (!dir.existsSync()) continue;
      
      final dirResources = await _scanWithFilter(
        dir,
        packageName,
        (filePath, extension) {
          // Skip Dart files
          if (extension == Constant.DART_FILE_EXTENSION) return false;
          
          // Skip ignored extensions
          final extensionsToIgnore = configuration.assetExtensionsToIgnoreSearch;
          if (extensionsToIgnore.any((ext) => extension == ext.toLowerCase())) {
            return false;
          }
          
          // Include all non-Dart files in default directories
          return true;
        },
      );
      
      resources.addAll(dirResources);
    }
    
    return resources;
  }

  /// {@template jetleaf_tools_abstract_asset_support_get_search_directories}
  /// Returns the **default directories** that should be searched for
  /// package resources and assets under the given [root] path.
  ///
  /// Jetleaf supports both top-level and `lib/`-scoped resource layouts
  /// to accommodate different package structures and build systems.
  ///
  /// The following directories are considered (whether or not they exist):
  /// - `<root>/<resources>`
  /// - `<root>/lib/<resources>`
  /// - `<root>/<assets>`
  /// - `<root>/lib/<assets>`
  ///
  /// where:
  /// - `<resources>` is [Constant.RESOURCES_DIR_NAME]
  /// - `<assets>` is [Constant.PACKAGE_ASSET_DIR]
  ///
  /// These directories are treated as **canonical locations** for
  /// resource discovery and are excluded from secondary scans to
  /// prevent duplicate asset detection.
  ///
  /// ### Parameters
  /// - [root]: the package root path to resolve the directories against.
  ///
  /// ### Returns
  /// Four [Directory] handles in the order above. Existence is not checked
  /// here; callers such as [_scanDefaultDirectories] skip missing ones.
  /// {@endtemplate}
  List<Directory> _getSearchDirectories(String root) => [
    Directory(p.join(root, Constant.RESOURCES_DIR_NAME)),
    Directory(p.join(root, 'lib', Constant.RESOURCES_DIR_NAME)),
    Directory(p.join(root, Constant.PACKAGE_ASSET_DIR)),
    Directory(p.join(root, 'lib', Constant.PACKAGE_ASSET_DIR)),
  ];

  /// {@template jetleaf_tools_abstract_asset_support_scan_root_for_extensions}
  /// Scans the given package [rootPath] for **non-Dart asset files**
  /// that match user-configured extensions and are **not located in
  /// default resource directories**.
  ///
  /// This method is intended to find **custom or extension-based assets**
  /// that live outside the conventional `resources/` or `assets/`
  /// directories.
  ///
  /// ### Filtering Rules
  ///
  /// A file is included only if:
  /// - It is **not** a `.dart` file
  /// - Its extension is **not** listed in
  ///   `configuration.assetExtensionsToIgnoreSearch`
  /// - It is **not** located in one of the default search directories
  /// - Its extension matches one of
  ///   `configuration.assetExtensionsToSearch`
  ///
  /// An explicitly requested extension is matched first: if it is configured
  /// in `assetExtensionsToSearch`, the ignore list is still honoured but the
  /// default-directory exclusion is the only other check. Everything else
  /// falls through to [_passesNormalFilters]. If `assetExtensionsToSearch` is
  /// empty, no files are included unless the `.env` development exception in
  /// [_passesNormalFilters] applies.
  ///
  /// ### Parameters
  /// - [rootPath]: Absolute path to the package root directory
  /// - [packageName]: Name of the package the assets belong to
  ///
  /// ### Returns
  /// A list of [Asset] instances representing the discovered resources.
  /// Returns an empty list if the root directory does not exist.
  ///
  /// ### See Also
  /// - [_passesNormalFilters]
  /// - [_scanDefaultDirectories]
  /// {@endtemplate}
  Future<List<Asset>> _scanRootForExtensions(String rootPath, String packageName) async {
    final rootDir = Directory(rootPath);
    if (!rootDir.existsSync()) return [];
    
    return await _scanWithFilter(
      rootDir,
      packageName,
      (filePath, extension) {
        final fileName = p.basename(filePath);
        final extensionsToIgnore = configuration.assetExtensionsToIgnoreSearch;
        final extensionsToSearch = configuration.assetExtensionsToSearch;
        
        // Helper to check if file matches any in a list
        bool matchesAny(List<String> extensions) => extensions.any((ext) => _matchesExtension(ext, filePath, fileName, extension));
        
        // Check if explicitly requested
        final isExplicitlyRequested = matchesAny(extensionsToSearch);
        
        // If user explicitly requested this extension, skip normal filters
        if (isExplicitlyRequested) {
          // Still respect ignore list
          if (matchesAny(extensionsToIgnore)) return false;
          
          // Skip duplicate check for explicitly requested extensions
          return !_isInDefaultDirectory(filePath, rootPath);
        }
        
        // Normal filtering flow
        return _passesNormalFilters(filePath, extension, rootPath);
      }
    );
  }

  /// {@template jetleaf_tools_abstract_asset_support_passes_normal_filters}
  /// Applies the **standard, non-default-directory asset filtering rules**
  /// to a candidate file during root-level or dependency scans.
  ///
  /// This method centralizes the logic used to decide whether a file
  /// should be included as an asset when scanning directories **outside**
  /// of the canonical `resources/` and `assets/` locations.
  ///
  /// ### High-Level Behavior
  ///
  /// A file is included **only if all of the following are true**:
  ///
  /// 1. It is **not** a Dart source file
  /// 2. It does **not** match any ignored extensions
  /// 3. It is **not located** in a default resource directory
  /// 4. It matches at least one configured search extension
  ///
  /// With one exception:
  /// - An environment file is included when `.env` is not already listed in
  ///   `assetExtensionsToSearch`, even if it matches no configured extension.
  ///   The check does not depend on a build mode; it applies in every run.
  ///
  /// ### Parameters
  ///
  /// - [filePath]:
  ///   Absolute path to the file being evaluated.
  ///
  /// - [extension]:
  ///   Lower-cased file extension derived from [filePath].
  ///
  /// - [rootPath]:
  ///   Absolute path to the package root currently being scanned.
  ///   Used to detect whether a file resides in default asset directories.
  ///
  /// ### Special Cases
  ///
  /// #### Environment Files
  /// - Files ending in `.env`
  /// - Or files whose names start with `.env`
  ///
  /// are included automatically when `.env` is not an explicitly configured
  /// search extension. This supports local environment configuration without
  /// requiring users to list it. See [_isEnvFile].
  ///
  /// ### Returns
  /// `true` if the file should be included as an asset,
  /// otherwise `false`.
  ///
  /// ### See Also
  /// - [_matchesExtension]
  /// - [_isInDefaultDirectory]
  /// {@endtemplate}
  bool _passesNormalFilters(String filePath, String extension, String rootPath) {
    final fileName = p.basename(filePath);
    final extensionsToIgnore = configuration.assetExtensionsToIgnoreSearch;
    final extensionsToSearch = configuration.assetExtensionsToSearch;
    
    // Skip Dart files
    if (extension == Constant.DART_FILE_EXTENSION) return false;
    
    // Skip ignored extensions
    if (extensionsToIgnore.any((ext) => _matchesExtension(ext, filePath, fileName, extension))) {
      return false;
    }
    
    // Skip if file is in default directories
    if (_isInDefaultDirectory(filePath, rootPath)) {
      return false;
    }
    
    // Auto-add .env files if not explicitly present in extensionsToSearch
    if (!extensionsToSearch.contains(".env") && _isEnvFile(filePath, fileName)) {
      return true;
    }
    
    if (extensionsToSearch.isEmpty) return false;
    
    return extensionsToSearch.any((ext) => _matchesExtension(ext, filePath, fileName, extension));
  }

  /// {@template jetleaf_tools_abstract_asset_support_matches_extension}
  /// Determines whether a file matches a configured extension rule.
  ///
  /// This method supports **flexible matching semantics** beyond
  /// simple suffix-based extension checks, allowing configuration
  /// entries to match:
  ///
  /// - Standard extensions (e.g. `.json`)
  /// - Full filename suffixes (e.g. `.config.json`)
  /// - Filename prefixes (e.g. `.env`)
  ///
  /// ### Matching Rules
  ///
  /// A match occurs if **any** of the following are true:
  ///
  /// 1. The file extension exactly equals the configured value
  /// 2. The full file path ends with the configured value
  /// 3. The file name starts with the configured value
  ///
  /// All comparisons are performed case-insensitively: [ext] is lower-cased
  /// before it is compared with the already lower-cased [extension] and with
  /// the raw path and name.
  ///
  /// ### Parameters
  ///
  /// - [ext]:
  ///   Configured extension or pattern from user configuration.
  ///
  /// - [filePath]:
  ///   Absolute path to the file being evaluated.
  ///
  /// - [fileName]:
  ///   Basename of the file (derived from [filePath]).
  ///
  /// - [extension]:
  ///   Lower-cased file extension derived from [filePath].
  ///
  /// ### Returns
  /// `true` if the file matches the extension rule,
  /// otherwise `false`.
  /// {@endtemplate}
  bool _matchesExtension(String ext, String filePath, String fileName, String extension) {
    final extLower = ext.toLowerCase();
    return extension == extLower || filePath.endsWith(extLower) || fileName.startsWith(extLower);
  }

  /// {@template jetleaf_tools_abstract_asset_support_is_env_file}
  /// Determines whether a file should be treated as an environment file.
  ///
  /// A file is considered an environment file if:
  /// - Its path ends with `.env`, or
  /// - Its filename begins with `.env`
  ///
  /// This includes common patterns such as:
  /// - `.env`
  /// - `.env.local`
  /// - `.env.development`
  ///
  /// ### Parameters
  ///
  /// - [filePath]:
  ///   Absolute path to the file.
  ///
  /// - [fileName]:
  ///   Basename of the file.
  ///
  /// ### Returns
  /// `true` if the file is recognized as an environment file,
  /// otherwise `false`.
  ///
  /// ### See Also
  /// - [_passesNormalFilters]
  /// {@endtemplate}
  bool _isEnvFile(String filePath, String fileName) => filePath.endsWith(".env") || fileName.startsWith(".env");

  /// {@template jetleaf_tools_abstract_asset_support_is_in_default_directory}
  /// Returns `true` if the given [filePath] resides inside one of the
  /// **default resource directories** for the specified [rootPath].
  ///
  /// This helper is used to prevent duplicate asset discovery when
  /// performing broader filesystem scans: a file already found under
  /// `resources/` or `assets/` must not be collected again by the root-level
  /// extension scan.
  ///
  /// ### Parameters
  /// - [filePath]: absolute path of the candidate file.
  /// - [rootPath]: package root the default directories are resolved from.
  ///
  /// ### Returns
  /// `true` when the path starts with any default directory path, even if
  /// that directory does not exist on disk. `false` otherwise.
  ///
  /// ### See Also
  /// - [_getSearchDirectories]
  /// {@endtemplate}
  bool _isInDefaultDirectory(String filePath, String rootPath) {
    final defaultDirs = _getSearchDirectories(rootPath);
    return defaultDirs.any((dir) => filePath.startsWith(dir.path));
  }

  /// {@template jetleaf_tools_abstract_asset_support_scan_with_filter}
  /// Recursively scans the directory [dir] and returns all assets
  /// that satisfy the provided [filter].
  ///
  /// This method performs the core filesystem traversal and is shared
  /// by multiple scanning strategies. For every file it derives the
  /// lower-cased extension, asks [filter] whether to include it, and only
  /// then reads the bytes into a `MaterialAsset`.
  ///
  /// ### Behavior
  /// - Traverses directories recursively
  /// - Follows symbolic links
  /// - Applies the [filter] to each file before loading it
  /// - Reads file contents eagerly into memory
  ///
  /// ### Error Handling
  /// - Individual file read failures are logged as warnings and skipped;
  ///   the file is remembered and a summary is emitted after the scan
  /// - Directory traversal failures are logged as errors, and the assets
  ///   collected so far are still returned
  /// - At most three failed files are listed in the summary, the rest are
  ///   only counted
  ///
  /// ### Parameters
  /// - [dir]: Root directory to scan
  /// - [packageName]: Package name to associate with discovered assets
  /// - [filter]: Predicate that determines whether a file should be included
  ///
  /// ### Returns
  /// A list of [Asset] objects created from the files that passed the filter.
  /// {@endtemplate}
  Future<List<Asset>> _scanWithFilter(Directory dir, String packageName, _Filter filter) async {
    final List<Asset> resources = [];
    final List<String> failedFiles = [];
    
    try {
      await for (final entity in dir.list(recursive: true, followLinks: true)) {
        if (entity is! File) continue;
        
        final filePath = entity.path;
        final extension = p.extension(filePath).toLowerCase();
        
        // Apply filter
        if (!filter(filePath, extension)) continue;
        
        try {
          final asset = MaterialAsset(
            filePath: filePath,
            fileName: p.basename(filePath),
            packageName: packageName,
            contentBytes: await entity.readAsBytes(),
          );
          
          resources.add(asset);
        } catch (e) {
          failedFiles.add('$filePath: $e');
          onWarning('Could not read resource file $filePath: $e', false);
        }
      }
    } catch (e) {
      onError('Error scanning directory ${dir.path}: $e', true);
    }
    
    // Log summary
    if (failedFiles.isNotEmpty) {
      onWarning('Failed to read ${failedFiles.length} file(s) in ${dir.path}', true);
      for (final failure in failedFiles.take(3)) {
        onInfo('  - $failure', false);
      }
    }
    
    return resources;
  }

  /// {@template jetleaf_tools_abstract_asset_support_should_scan_package}
  /// Determines whether a package with the given [packageName]
  /// should be scanned for assets and resources.
  ///
  /// The decision is driven by user configuration:
  /// - A package is **excluded** if it appears in
  ///   `configuration.packagesToExclude`
  /// - A package is **included** if:
  ///   - `packagesToScan` is empty (scan all by default), or
  ///   - it explicitly appears in `packagesToScan`
  ///
  /// A package is scanned only if it is included **and not excluded**, so an
  /// exclusion always wins over an explicit inclusion.
  ///
  /// ### Parameters
  /// - [packageName]: the name of the dependency package being considered.
  ///
  /// ### Returns
  /// `true` if the package should be scanned, otherwise `false`.
  /// {@endtemplate}
  bool _shouldScanPackage(String packageName) {
    final bool excludePackage = configuration.packagesToExclude.contains(packageName);
    final bool includePackage = configuration.packagesToScan.isEmpty || configuration.packagesToScan.contains(packageName);
    return includePackage && !excludePackage;
  }

}