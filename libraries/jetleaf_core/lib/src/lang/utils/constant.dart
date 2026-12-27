import 'package:meta/meta.dart';

/// {@template constant}
/// Constant class containing predefined constants used across the application.
/// 
/// This class provides a centralized location for defining constants that are
/// used throughout the application. It includes:
/// - Default profile
/// - 
/// 
/// {@endtemplate}
class Constant {
  /// {@macro constant}
  Constant._();

  /// Canonical names for the Jetleaf project workspace.
  ///
  /// Every Jetleaf layer uses this vocabulary: the build engine constructs
  /// paths, the framework reads generated metadata, and the CLI coordinates
  /// the resulting files. Absolute paths are built by `JetleafPaths`; these
  /// values are the single source of truth for names and relative locations.
  /// The generated-source constants below remain part of the active runtime
  /// contract and must not be confused with the project workspace names.
  ///
  /// The workspace values are grouped here because they are consumed by
  /// multiple layers. They are not CLI-only settings and must remain stable
  /// for `jetleaf_build`, `jetleaf_lang`, `jetleaf_core`, `jetleaf`, and
  /// feature packages such as `jetleaf_web`.
  /// Extensionless project metadata file at the application root.
  static const String STATE_FILE_NAME = 'Jetleaf';

  /// Root directory for all generated Jetleaf state.
  static const String WORKSPACE_DIR_NAME = '.jetleaf';

  /// Context and discovery metadata directory.
  static const String PROJECT_DIR_NAME = 'project';

  /// Application runtime metadata directory.
  static const String MAIN_DIR_NAME = 'main';

  /// Shared scan and runtime cache directory.
  static const String CACHE_DIR_NAME = 'cache';

  /// Cache namespace containing test-specific discovery results.
  static const String TEST_DIR_NAME = 'test';

  /// Generated Dart source directory.
  static const String GENERATED_DIRECTORY_NAME = 'generated';

  /// Generated proxy source and proxy manifest directory.
  static const String PROXY_DIR_NAME = 'proxy';

  /// Final build artifacts directory.
  static const String BUILD_DIR_NAME = 'build';

  /// Resident VM state and entry snapshot directory.
  static const String VM_DIR_NAME = 'vm';

  /// Human and machine-readable diagnostics directory.
  static const String REPORTS_DIR_NAME = 'reports';

  /// Directory containing generated entry stubs and snapshots.
  static const String ENTRIES_DIR_NAME = 'entries';

  /// Application runtime manifest file name.
  static const String RUNTIME_MANIFEST_FILE_NAME = 'runtime.json';

  /// Generated runtime registry file name.
  static const String RUNTIME_REGISTRY_FILE_NAME = 'registry.dart';

  /// Human-readable resident VM state file name.
  static const String VM_STATE_FILE_NAME = 'state.json';

  /// Resident manager process metadata file name.
  static const String VM_MANAGER_FILE_NAME = 'manager.json';

  /// Dart kernel artifact produced by a production build.
  static const String BUILD_KERNEL_FILE_NAME = 'app.dill';

  /// Generated launcher used to execute a built application.
  static const String BUILD_LAUNCHER_FILE_NAME = 'launcher.dart';

  /// Legacy VM state file retained for migration.
  static const String LEGACY_VM_STATE_FILE_NAME = 'Jetleaf.VM';

  /// Existing default output directory for generated runtime declarations.
  ///
  /// This value is retained because scanner configuration may be supplied by
  /// low-level Jetleaf packages that still consume `build/generated`.
  static const String GENERATED_OUTPUT_PATH = 'build/generated';

  // Dart's file for packages
  static const String PUBSPEC_YAML_FILE_NAME = 'pubspec.yaml';

  /// File extension of Dart source files.
  static const String DART_FILE_EXTENSION = '.dart';

  /// File extension of generated Dart source files.
  static const String GENERATED_FILE_EXTENSION = '.g.dart';

  /// File extension of generated Freezed source files.
  static const String FREEZED_FILE_EXTENSION = '.freezed.dart';

  /// URI prefix of package-relative library URIs, for example
  /// `package:my_app/main.dart`.
  static const String PACKAGE_URI_PREFIX = 'package:';

  /// URI prefix of Dart SDK library URIs, for example `dart:async`.
  static const String DART_URI_PREFIX = 'dart:';

  /// Canonical URI of the `dart:core` library.
  static const String DART_CORE_LIBRARY = 'dart:core';

  /// Canonical URI of the `dart:async` library.
  static const String DART_ASYNC_LIBRARY = 'dart:async';

  /// Fallback package name used when a package cannot be identified.
  static const String UNKNOWN_PACKAGE_NAME = 'unknown';

      // ignore: unused_field
    final String _asciiArt = r'''
// 
//  __  __           _ _  ______    ____             _   
// |  \/  | __ _  __| (_) \ \ \ \  |  _ \  __ _ _ __| |_ 
// | |\/| |/ _` |/ _` | |  \ \ \ \ | | | |/ _` | '__| __|
// | |  | | (_| | (_| | |  / / / / | |_| | (_| | |  | |_ 
// |_|  |_|\__,_|\__,_|_| /_/_/_/  |____/ \__,_|_|   \__|
// 
''';

  static final String BANNER_ART = r'''
//      _      _   _                __  ______  
//     | | ___| |_| |    ___  __ _ / _| \ \ \ \ 
//  _  | |/ _ \ __| |   / _ \/ _` | |_   \ \ \ \
// | |_| |  __/ |_| |__|  __/ (_| |  _|  / / / /
//  \___/ \___|\__|_____\___|\__,_|_|   /_/_/_/ 
//
''';

  static final String BANNER_ART_FOR_PANEL = r'''
            _      _   _             __   _____                                            _           
__/\__     | | ___| |_| | ___  __ _ / _| |  ___| __ __ _ _ __ ___   _____      _____  _ __| | __ __/\__
\    /  _  | |/ _ \ __| |/ _ \/ _` | |_  | |_ | '__/ _` | '_ ` _ \ / _ \ \ /\ / / _ \| '__| |/ / \    /
/_  _\ | |_| |  __/ |_| |  __/ (_| |  _| |  _|| | | (_| | | | | | |  __/\ V  V / (_) | |  |   <  /_  _\
  \/    \___/ \___|\__|_|\___|\__,_|_|   |_|  |_|  \__,_|_| |_| |_|\___| \_/\_/ \___/|_|  |_|\_\   \/  
''';

  /// Members on `Object` that should not be registered as custom field or method accessors.
  ///
  /// Prevents shadowing or generating redundant reflective dispatchers for universal
  /// Dart root members: `toString`, `hashCode`, `noSuchMethod`, `runtimeType`, and `==`.
  static const Set<String> OBJECT_MEMBERS = {
    'toString',
    'hashCode',
    'noSuchMethod',
    'runtimeType',
    '==',
  };

  /// Builds the standard header block for generated Dart files.
  ///
  /// The returned text contains, in order:
  /// - the Jetleaf [BANNER_ART];
  /// - an `AUTO-GENERATED` marker carrying [description];
  /// - a do-not-edit warning;
  /// - the license and copyright block for [year].
  ///
  /// [description] defaults to
  /// ``Generated by `jl build`; consumed by production launchers.`` and
  /// [year] defaults to the current calendar year.
  ///
  /// Example:
  /// ```dart
  /// final header = Constant.getHeader(
  ///   description: 'Generated by my tool',
  /// );
  /// ```
  static String getHeader({String? description, String? year}) {
    final possibleYear = year ?? DateTime.now().year;
    final possibleDescription = description ?? "Generated by `jl build`; consumed by production launchers.";

    return '''
${BANNER_ART.trim()}
//
// AUTO-GENERATED: $possibleDescription
// Do not edit manually.
//
// ---------------------------------------------------------------------------
// Jetleaf Framework
//
// Copyright (c) $possibleYear Hapnium & Jetleaf Contributors
//
// Licensed under the MIT License. See LICENSE file in the root of the jetleaf project
//
// This file is part of the Jetleaf Framework, a modern, modular backend
// framework for Dart.
//
// For documentation and usage, visit:
// https://jetleaf.hapnium.com/docs
// ---------------------------------------------------------------------------
''';
  }

  /// {@template html_constant_favicon}
  /// A base64-encoded [SVG] favicon string that renders an emoji icon directly in HTML.
  ///
  /// This is especially useful for lightweight server-rendered apps or development environments
  /// where no external favicon file is hosted.
  ///
  /// The icon defaults to the leaf emoji, but you can replace `${ICON}` with any valid character or emoji.
  ///
  /// Example:
  /// ```dart
  /// final faviconMarkup = HtmlConstant.FAVICON.replaceAll('${HtmlConstant.ICON}', '🔥');
  /// ```
  ///
  /// The `viewBox` ensures proper scaling, and the `font-size` controls how large the emoji renders.
  /// {@endtemplate}
  static const String FAVICON = "data:image/svg+xml,<svg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 100 100%22><text y=%22.9em%22 font-size=%2290%22>$ICON</text></svg>";

  /// {@template html_constant_icon}
  /// The default icon used in [FAVICON] — a leaf emoji.
  ///
  /// You can override this to inject other emojis or characters into the SVG-based favicon.
  ///
  /// Example:
  /// ```dart
  /// const customIcon = HtmlConstant.FAVICON.replaceAll('${HtmlConstant.ICON}', '💡');
  /// ```
  /// {@endtemplate}
  static const String ICON = "";

  /// Unique marker used to identify generated proxy classes.
  ///
  /// All proxy class names are prefixed with this identifier to distinguish
  /// them from user-defined types and to ensure uniqueness across generated
  /// code. For example, a class named `UserService` will produce a proxy named
  /// `$$JLInterfaced$$UserService`.
  ///
  /// This identifier also serves as a reliable tag for tooling or reflection
  /// to detect Jetleaf-generated proxies at runtime or during analysis.
  static const String PROXY_IDENTIFIER = '\$\$JLInterfaced\$\$';

  /// Unique marker used to identify generated **data repository** classes.
  ///
  /// Data repositories are generated for abstract repository contracts, and
  /// their class names are prefixed with this identifier. For example, a
  /// contract named `UserRepository` produces `$$JLData$$UserRepository`.
  ///
  /// The marker is deliberately distinct from [PROXY_IDENTIFIER]: a data
  /// repository is a complete implementation, not an interceptor wrapper
  /// around a delegate, so the interception pipeline must not treat it as a
  /// `$$JLInterfaced$$` proxy.
  static const String DATA_PROXY_IDENTIFIER = '\$\$JLData\$\$';

  /// File extension of generated proxy source files.
  ///
  /// A proxy file is named after its origin, for example
  /// `user_repository.proxy.dart`; the leading dot makes the value safe to
  /// append directly to a file base name.
  static const String PROXY_FILE_EXTENSION = '.proxy.dart';

  /// Subdirectory of the generated proxies tree that holds data repository
  /// implementations.
  ///
  /// Example: `lib/_jetleaf/proxies/data/`.
  static const String DATA_PROXY_DIR_NAME = 'data';

  /// File name of the data repository generation manifest.
  ///
  /// The manifest is the generator's ownership record and lists every
  /// generated artifact.
  static const String REPOSITORY_MANIFEST_FILE_NAME = 'repository_manifest.json';

  /// Generator identifier recorded in the data repository manifest.
  static const String DATA_PROXY_GENERATOR_NAME = 'jetleaf_data_proxy';

  /// The standardized static method name used across all generated proxy classes
  /// to retrieve the Jetleaf runtime metadata representation of the underlying class.
  ///
  /// Each generated proxy class defines a static method named `getRealClass()`
  /// that returns a [`Class<T>`] instance representing the proxied type within
  /// the Jetleaf reflection system.
  ///
  /// This constant ensures consistency across generators and allows Jetleaf
  /// utilities to locate the method programmatically (e.g., via reflection)
  /// without hardcoding the string name.
  ///
  /// Example:
  /// ```dart
  /// final realClassMethod = proxyType.getMethod(ReflectionConstants.STATIC_REAL_CLASS_METHOD_NAME);
  /// ```
  static const String STATIC_REAL_CLASS_METHOD_NAME = "getRealClass";

  /// Name of the default asset directory within a package.
  ///
  /// This directory typically contains static or runtime assets (such as
  /// configuration files, templates, or data) that are bundled as part of a
  /// Dart or Flutter package.
  static const String PACKAGE_ASSET_DIR = 'assets';

  /// Name of the default global resources directory.
  ///
  /// This directory holds resources that are not tied to a specific package.
  /// It is often used for shared application-wide resources like configuration,
  /// templates, or localization files.
  static const String RESOURCES_DIR_NAME = 'resources';

  /// Root directory for all generated Jetleaf source files under the package
  /// library directory. Example: `_jetleaf/`.
  static const String JETLEAF_GENERATED_DIR_NAME = '_jetleaf';

  /// Generated-source directory name holding the **main** (production)
  /// registries. Example: `lib/_jetleaf/main/`.
  static const String MAIN_JETLEAF_GENERATED_DIR_NAME = 'main';

  /// Generated-source directory name holding the **test** AOT registries.
  ///
  /// Mirrors [MAIN_JETLEAF_GENERATED_DIR_NAME] but holds the registration
  /// tables for the **test** AST (production sources plus `test/` classes)
  /// so that `jl test` / plain `dart test` can load annotation, constructor,
  /// type and member registrations for classes declared in test files.
  /// Example: `lib/_jetleaf/test/`.
  static const String TEST_JETLEAF_GENERATED_DIR_NAME = 'test';

  /// Generated-source directory name holding the AOT interceptable proxies
  /// for stereotype-annotated components. Example: `lib/_jetleaf/proxies/`.
  static const String PROXIES_JETLEAF_GENERATED_DIR_NAME = 'proxies';

  /// Active generated-source path under the package library directory.
  ///
  /// This is intentionally distinct from [GENERATED_DIRECTORY_NAME], which is
  /// the project-level `.jetleaf/generated` workspace directory. Example:
  /// `lib/_jetleaf/main/`.
  static const String GENERATED_DIR_NAME = "$LIB$JETLEAF_GENERATED_DIR_NAME/$MAIN_JETLEAF_GENERATED_DIR_NAME";

  /// Generated test-source path under the package library directory.
  ///
  /// Example: `lib/_jetleaf/test/`.
  static const String TEST_GENERATED_DIR_NAME = "$LIB$JETLEAF_GENERATED_DIR_NAME/$TEST_JETLEAF_GENERATED_DIR_NAME";

  /// Generated proxies path under the package library directory.
  ///
  /// Example: `lib/_jetleaf/proxies/`.
  static const String PROXIES_GENERATED_DIR_NAME = "$LIB$JETLEAF_GENERATED_DIR_NAME/$PROXIES_JETLEAF_GENERATED_DIR_NAME";

  /// File name of the master generated registry library under [GENERATED_DIR_NAME]
  /// and [TEST_GENERATED_DIR_NAME].
  static const String REGISTRY_FILE_NAME = 'registry.g.dart';

  /// File name of the per-package pod definitions registry part file.
  static const String REGISTRY_PODS_FILE_NAME = 'registry_pods.g.dart';

  /// File name of the per-package runtime types registry part file.
  static const String REGISTRY_TYPES_FILE_NAME = 'registry_types.g.dart';

  /// File name of the per-package constructors registry part file.
  static const String REGISTRY_CONSTRUCTORS_FILE_NAME = 'registry_constructors.g.dart';

  /// File name of the per-package methods registry part file.
  static const String REGISTRY_METHODS_FILE_NAME = 'registry_methods.g.dart';

  /// File name of the per-package fields registry part file.
  static const String REGISTRY_FIELDS_FILE_NAME = 'registry_fields.g.dart';

  /// File name of the annotations registry part file.
  static const String REGISTRY_ANNOTATIONS_FILE_NAME = 'registry_annotations.g.dart';

  /// File name of the Dart SDK throwable hierarchy registry part file.
  ///
  /// Generated alongside the master [REGISTRY_FILE_NAME] by the AOT tooling
  /// and declares the SDK `Error` / `Exception` hierarchy metadata used when
  /// runtime synthesis needs to reconstruct SDK declarations.
  static const String REGISTRY_SDK_TYPES_FILE_NAME = 'registry_sdk_types.g.dart';

  /// Generated top-level registrar function name for main (production) builds.
  static const String REGISTER_GENERATED_ARTIFACTS_FN_NAME = 'registerGeneratedArtifacts';

  /// Generated top-level registrar function name for test builds.
  static const String REGISTER_TEST_GENERATED_ARTIFACTS_FN_NAME = 'registerTestGeneratedArtifacts';

  /// Generated top-level hot-reload registrar function name for main builds.
  static const String RELOAD_GENERATED_ARTIFACTS_FN_NAME = 'reloadGeneratedArtifacts';

  /// Generated top-level hot-reload registrar function name for test builds.
  static const String RELOAD_TEST_GENERATED_ARTIFACTS_FN_NAME = 'reloadTestGeneratedArtifacts';

  /// Base library directory for Dart source files.
  ///
  /// Typically used as a prefix for generated paths or relative imports.
  static const String LIB = 'lib/';

  /// Canonical name used to represent the Dart SDK package.
  ///
  /// This is used internally by the generator to identify elements originating
  /// from the Dart SDK and to exclude or treat them differently from user or
  /// third-party packages.
  static const String DART_PACKAGE_NAME = "dart-sdk";

  /// Package URI prefix used for runtime-synthesized declarations.
  ///
  /// When a declaration cannot be resolved from scanned sources (for example
  /// an external interface referenced through erased AOT metadata, or an
  /// unknown simple class name), runtime reflection synthesizes a placeholder
  /// whose library URI is rooted under this package namespace, such as
  /// `package:synthetic/User.dart`. Generators use the same prefix to recognize
  /// synthetic declarations and exclude them from further code generation.
  static const String SYNTHETIC_PACKAGE = 'package:synthetic';
}

/// {@template package_names}
/// A central collection of constant package name identifiers used
/// throughout the **Jetleaf framework**.
///
/// These names are used for namespacing, module organization,
/// and avoiding hard-coded strings in the codebase. By centralizing
/// them here, it ensures consistency and reduces the likelihood
/// of typos.
///
/// ### Example
/// ```dart
/// void main() {
///   print(PackageNames.MAIN);   // "jetleaf"
///   print(PackageNames.POD);   // "jetleaf_core"
///   print(PackageNames.LANG);   // "jetleaf_lang"
/// }
/// ```
/// {@endtemplate}
class PackageNames {
  /// {@macro package_names}
  ///
  /// The root name of the framework: `"jetleaf"`.
  static const String MAIN = "jetleaf";

  /// The package name for the **core** module.
  ///
  /// Value: `"jetleaf_core"`.
  static const String CORE = "${MAIN}_core";

  /// The package name for the **build** module.
  ///
  /// Value: `"jetleaf_build"`.
  static const String BUILD = "${MAIN}_build";

  /// The package name for the **type conversion** module.
  ///
  /// Value: `"jetleaf_convert"`.
  static const String CONVERT = "${MAIN}_convert";

  /// The package name for the **AOP** module.
  /// 
  /// Value: `"jetleaf_aop"`.
  static const String AOP = "${MAIN}_aop";

  /// The package name for the **language support** module.
  ///
  /// Value: `"jetleaf_lang"`.
  static const String LANG = "${MAIN}_lang";

  /// The package name for the **meta-programming** module.
  ///
  /// Value: `"jetleaf_meta"`.
  static const String META = "${MAIN}_meta";

  /// The package name for the **utility** module.
  ///
  /// Value: `"jetleaf_utils"`.
  static const String UTILS = "${MAIN}_utils";

  /// The package name for the **Dart SDK**.
  ///
  /// Value: `"dart_sdk"`.
  static const String DART = "dart_sdk";

  /// The package name for the **logging support** module
  /// 
  /// Value: `"jetleaf_logging"`
  static const String LOGGING = "${MAIN}_logging";

  /// The package name for the **web server** module
  /// 
  /// Value: `"jetleaf_web"`
  static const String WEB = "${MAIN}_web";

  /// The package name for the **pod** module
  /// 
  /// Value: `"jetleaf_pod"`
  static const String POD = "${MAIN}_pod";

  /// The Jetleaf plugin/extension SPI package.
  static const String PLUGIN = "${MAIN}_plugin";

  /// The Jetleaf build toolchain package.
  static const String TOOLS = "${MAIN}_tools";

  /// The package name for the **scheduler** module
  /// 
  /// Value: `"jetleaf_scheduler"`
  static const String SCHEDULER = "${MAIN}_scheduler";

  /// The package name for the **security** module
  /// 
  /// Value: `"jetleaf_security"`
  static const String SECURITY = "${MAIN}_security";

  /// The package name for the **testing** module
  /// 
  /// Value: `"jetleaf_test"`
  static const String TEST = "${MAIN}_test";

  /// The package name for the **data** module
  /// 
  /// Value: `"jetleaf_data"`
  static const String DATA = "${MAIN}_data";

  /// The package name for the **retry** module
  /// 
  /// Value: `"jetleaf_retry"`
  static const String RETRY = "${MAIN}_retry";

  /// The package name for the **cache** module
  /// 
  /// Value: `"jetleaf_cache"`
  static const String CACHE = "${MAIN}_cache";

  /// The package name for the **validation** module
  /// 
  /// Value: `"jetleaf_validation"`
  static const String VALIDATION = "${MAIN}_validation";

  /// The package name for the **jetson** module
  /// 
  /// Value: `"jetson"`
  static const String JETSON = "jetson";

  /// The package name for the **environment** module
  /// 
  /// Value: `"jetleaf_env"`
  static const String ENV = "${MAIN}_env";

  /// The package name for the **resource** module
  /// 
  /// Value: `"jetleaf_resource"`
  static const String RESOURCE = "${MAIN}_resource";
}

@internal
extension IterableExtension<T> on Iterable<T> {
  /// Flattens lists of items into a single iterable.
  ///
  /// This function allows you to extract an iterable of elements
  /// from each item in the original iterable, then flattens the result.
  ///
  /// Example:
  /// ```dart
  /// List<User> addons = [...];
  /// List<Card> cards = addons.flatMap((e) => e.card).toList();
  /// ```
  Iterable<E> flatMap<E>(Iterable<E> Function(T item) selector) sync* {
    for (final item in this) {
      yield* selector(item);
    }
  }
}