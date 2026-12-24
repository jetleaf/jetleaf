import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:jetleaf_core/lang.dart';
import './aot_annotation_registry_writer.dart';
import './aot_sdk_type_registry_writer.dart';
import './aot_constructor_registry_writer.dart';
import './aot_field_registry_writer.dart';
import './aot_method_registry_writer.dart';
import './aot_pod_registry_writer.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import './aot_type_registry_writer.dart';

/// {@template aot_registrar_writer}
/// 🏛️ **Master Ahead-Of-Time (AOT) Registry Code Generator**
///
/// Coordinates and orchestrates the generation of the complete modular Ahead-Of-Time (AOT)
/// reflection and pod registration infrastructure under `lib/_jetleaf/` (configured via
/// [Constant.GENERATED_DIR_NAME]).
///
/// When running compiled (such as a native executable produced by `dart compile exe`
/// or a Flutter production release), runtime reflection is entirely unavailable. Jetleaf resolves
/// all reflection, dependency injection, lifecycle hooks, and member dispatching through
/// statically generated closures compiled ahead-of-time.
///
/// ## 📐 Modular File Hierarchy
///
/// Rather than generating a single monolithic file that degrades compiler performance and
/// triggers IDE lag, [AotRegistrarWriter] partitions generated code cleanly by package
/// and responsibility:
///
/// ```text
/// lib/_jetleaf/
/// ├── registry.g.dart                    <-- Master library file (orchestrator & SPI)
/// ├── registry_annotations.g.dart       <-- Annotation instance deserializer & factory
/// ├── registry_sdk_types.g.dart         <-- Dart SDK throwable hierarchy metadata
/// ├── <current_package>/
/// │   ├── registry_pods.g.dart          <-- Direct IoC pod definitions & suppliers
/// │   ├── registry_types.g.dart         <-- Class type tokens & qualified name mapping
/// │   ├── registry_constructors.g.dart  <-- Constructor closures (default, named, enums)
/// │   ├── registry_fields.g.dart        <-- Direct field getters and setters
/// │   └── registry_methods.g.dart       <-- Method invokers with dynamic argument unpacking
/// └── <external_package>/
///     └── ... (matching sub-registries for scanned dependencies)
/// ```
///
/// ## 🔄 Bootstrap Lifecycle Pipeline
///
/// When an application boots in AOT mode:
///
/// ```text
/// Application Bootstrap
///        │
///        ▼
/// [registerGeneratedArtifacts(factory)]
///        │
///        ├─────────────────────────────────────────────────┐
///        ▼                                                 ▼
/// [_initAotRuntime()]                             [Register Pods]
///        │                                                 │
///        ├─► Register Types (Tokens & Names)               ├─► Register Pod Definitions
///        ├─► Register SDK Throwable Hierarchies           ├─► Bind Instance Suppliers
///        ├─► Register Constructors (Tear-offs & Closures)  ├─► Wire Init Hooks (@PostConstruct)
///        ├─► Register Field Getters/Setters                └─► Wire Destroy Hooks (@PreDestroy)
///        ├─► Register Method Invokers
///        └─► Register Annotation Factories
/// ```
///
/// ## 🎯 Usage Example
///
/// ```dart
/// final writer = AotRegistrarWriter(
///   projectRoot: Directory.current,
///   packageName: 'my_app',
/// );
///
/// final masterFile = await writer.writeAotRegistrar(
///   components: scannedClassDeclarations,
/// );
/// print('Generated master AOT registry: ${masterFile.path}');
/// ```
/// {@endtemplate}
final class AotRegistrarWriter extends AotSubRegistrarWriter {
  /// The root directory of the Dart project being compiled.
  final Directory projectRoot;

  /// The name of the root package being compiled (matches `pubspec.yaml`).
  final String packageName;

  /// Specialized sub-writer for generating IoC pod definitions.
  final AotPodRegistryWriter _podWriter;

  /// Specialized sub-writer for registering runtime class type tokens.
  final AotTypeRegistryWriter _typeWriter;

  /// Specialized sub-writer for registering Dart SDK throwable hierarchies.
  final AotSdkTypeRegistryWriter _sdkTypeWriter;

  /// Specialized sub-writer for registering constructor factories.
  final AotConstructorRegistryWriter _constructorWriter;

  /// Specialized sub-writer for registering field getter/setter accessors.
  final AotFieldRegistryWriter _fieldWriter;

  /// Specialized sub-writer for registering method invocation dispatchers.
  final AotMethodRegistryWriter _methodWriter;

  /// Specialized sub-writer for registering annotation instance deserializers.
  final AotAnnotationRegistryWriter _annotationWriter;

  /// {@macro aot_registrar_writer}
  const AotRegistrarWriter({
    required this.projectRoot,
    required this.packageName,
    this._podWriter = const AotPodRegistryWriter(),
    this._typeWriter = const AotTypeRegistryWriter(),
    this._sdkTypeWriter = const AotSdkTypeRegistryWriter(),
    this._constructorWriter = const AotConstructorRegistryWriter(),
    this._fieldWriter = const AotFieldRegistryWriter(),
    this._methodWriter = const AotMethodRegistryWriter(),
    this._annotationWriter = const AotAnnotationRegistryWriter(),
  });

  /// Whether [libraryUri] belongs to generated registry output that must not
  /// be registered as an application component.
  ///
  /// Everything under `lib/_jetleaf/` is excluded except generated proxies:
  /// data repository implementations are ordinary pods that must be registered
  /// so they can be injected by their contract type, and interception proxies
  /// must be registered so the method-interceptor post-processor can find them
  /// as subclasses of the pod they wrap.
  bool _isExcludedGeneratedRegistry(String libraryUri) {
    if (!libraryUri.contains('/${Constant.JETLEAF_GENERATED_DIR_NAME}/')) {
      return false;
    }
    return !libraryUri.contains(
      '/${Constant.JETLEAF_GENERATED_DIR_NAME}/'
      '${Constant.PROXIES_JETLEAF_GENERATED_DIR_NAME}/',
    );
  }

  /// Generates the complete modular AOT registry files under `lib/_jetleaf/` from [components].
  ///
  /// ### Orchestration Workflow:
  /// 1. **Component Discovery & Aliasing**: Scans [components] to identify unique library URIs
  ///    and assigns deterministic prefixes (`p0`, `p1`, ...) to prevent naming collisions.
  /// 2. **External Import Extraction**: Scans existing user `lib/*.dart` files for package dependencies.
  /// 3. **Package Partitioning**: Segregates components by their originating package name.
  /// 4. **Sub-Registry Generation**: Invokes [_podWriter], [_typeWriter], [_constructorWriter],
  ///    [_fieldWriter], [_methodWriter], and [_annotationWriter] to output package-scoped `part` files.
  ///    Also invokes [_sdkTypeWriter] to emit the shared SDK throwable hierarchy part and its
  ///    required SDK library imports.
  /// 5. **Master File Assembly**: Emits the master registry under
  ///    `lib/_jetleaf/main/registry.g.dart` (or `lib/_jetleaf/test/registry.g.dart`
  ///    for `[forTests]`), exposing the runtime registration entry point and
  ///    [GeneratedAotApplicationModule].
  /// 6. **Manifest Redirection**: Emits `.jetleaf/generated/jetleaf_aot.g.dart` re-exporting the master file.
  ///
  /// Returns the master registry [File].
  Future<File> writeAotRegistrar({
    required List<ClassDeclaration> components,
    bool forTests = false,
  }) async {
    final baseImports = <String>{
      "import 'package:jetleaf_core/design.dart' show IllegalStateException;",
      "import 'package:jetleaf_core/pod.dart';",
      "import 'package:jetleaf_core/lang.dart';",
      "import 'package:jetleaf_core/core.dart';",
      "import 'package:jetleaf_core/context.dart';",
      "import 'package:jetleaf_core/annotation.dart';",
      "import 'package:jetleaf_tools/jetleaf_tools.dart';",
    };

    final libraryAliases = <String, String>{};
    final classToPrefix = <String, String>{};
    final componentsByPackage = <String, List<ClassDeclaration>>{};
    final testFileUsesRegistryCache = <String, bool>{};

    // 1. Discover all libraries, class mappings, and group components by package
    for (final component in components) {
      final rawName = component.getName();
      if (rawName.startsWith('_') || !component.getIsPublic()) continue;
      final libraryUri = component.getLibrary().getUri();
      if (forTests && libraryUri.startsWith('file:') && libraryUri.endsWith('_test.dart') && !_testFileUsesAotRegistry(libraryUri, testFileUsesRegistryCache)) {
        continue;
      }
      if (libraryUri.isNotEmpty && !libraryUri.startsWith(Constant.DART_URI_PREFIX) && !libraryUri.startsWith(Constant.SYNTHETIC_PACKAGE) && !libraryUri.endsWith(Constant.GENERATED_FILE_EXTENSION) && !_isExcludedGeneratedRegistry(libraryUri)) {
        if (!libraryAliases.containsKey(libraryUri)) {
          libraryAliases[libraryUri] = 'p${libraryAliases.length}';
        }

        final prefix = '${libraryAliases[libraryUri]}.';
        final cleanName = rawName.split('<').first;
        if (!classToPrefix.containsKey(cleanName) || libraryUri.startsWith('package:$packageName/')) {
          classToPrefix[cleanName] = prefix;
        }

        classToPrefix[component.getQualifiedName()] = prefix;

        final pkg = _extractPackageName(libraryUri, packageName);
        componentsByPackage.putIfAbsent(pkg, () => <ClassDeclaration>[]).add(component);
      }
    }

    // 2. Discover any direct external package imports used in user lib/ files
    final libDir = Directory('${projectRoot.path}/lib');
    if (libDir.existsSync()) {
      try {
        final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith(Constant.DART_FILE_EXTENSION) && !f.path.endsWith(Constant.GENERATED_FILE_EXTENSION) && !f.path.contains('/${Constant.JETLEAF_GENERATED_DIR_NAME}/'));
        for (final file in dartFiles) {
          try {
            final content = file.readAsStringSync();
            final importMatches = RegExp(r"""^\s*import\s+['"](package:[^'"]+)['"]""", multiLine: true).allMatches(content);
            for (final m in importMatches) {
              final uri = m.group(1);
              if (uri != null && !uri.endsWith(Constant.GENERATED_FILE_EXTENSION) && !uri.contains('/src/') && !uri.contains('/${Constant.JETLEAF_GENERATED_DIR_NAME}/') && !libraryAliases.containsKey(uri)) {
                libraryAliases[uri] = 'p${libraryAliases.length}';
              }
            }
          } catch (_) {}
        }
      } catch (_) {}
    }

    final generatedRootName = forTests ? Constant.TEST_GENERATED_DIR_NAME : Constant.GENERATED_DIR_NAME;
    final generatedRootDir = Directory('${projectRoot.path}/$generatedRootName');
    if (generatedRootDir.existsSync()) {
      generatedRootDir.deleteSync(recursive: true);
    }
    generatedRootDir.createSync(recursive: true);

    if (forTests) {
      final dartToolTestDir = Directory('${projectRoot.path}/.dart_tool/test');
      if (dartToolTestDir.existsSync()) {
        try {
          dartToolTestDir.deleteSync(recursive: true);
        } catch (_) {}
      }
    }

    final partPaths = <String>[];
    final podFns = <String>[];
    final typeFns = <String>[];
    final constructorFns = <String>[];
    final fieldFns = <String>[];
    final methodFns = <String>[];

    final usedPodNames = <String>{};
    final registeredTypes = <String>{};
    final registeredConstructors = <String>{};
    final registeredMembers = <String>{};

    final classByName = <String, ClassDeclaration>{};
    for (final component in components) {
      final name = component.getName();
      if (!classByName.containsKey(name) || component.getLibrary().getUri().startsWith('package:$packageName/')) {
        classByName[name] = component;
      }
    }

    final podMethodByReturnType = <String, String>{};
    for (final component in components) {
      for (final method in component.getMethods()) {
        final isPodMethod = method.getAnnotations().any((a) => _podWriter.matchesOrExtendsAnnotation(a.getName(), const {'Pod'}, classByName));

        if (!isPodMethod) continue;
        // `@Pod` methods returning `Future<X>` are exposed to the container
        // under the completeness type `X` (matching `isAsync ? componentType() :
        // getReturnClass()` in `AnnotatedPodMethodBuilder`), so gather the
        // mapping under the same name the container will see.
        final returnType = method.getReturnType();
        final effectiveReturnType = method.isAsynchronous() && returnType.getTypeArguments().length == 1
          ? returnType.getTypeArguments().first
          : returnType;
        final returnTypeName = effectiveReturnType.getName();
        if (returnTypeName.isEmpty || returnTypeName == 'void' || returnTypeName == 'dynamic') {
          continue;
        }
        var podMethodName = method.getName();
        for (final ann in method.getAnnotations()) {
          final values = ann.getUserProvidedValues();
          if (ann.getName() == 'Pod') {
            final v = values['value'];
            if (v is String && v.isNotEmpty) podMethodName = v;
          } else if (ann.getName() == 'Named') {
            final v = values['name'] ?? values['value'];
            if (v is String && v.isNotEmpty) podMethodName = v;
          }
        }
        podMethodByReturnType.putIfAbsent(returnTypeName, () => podMethodName);
      }
    }

    final sortedPackages = componentsByPackage.keys.toList()
      ..sort((a, b) {
        if (a == packageName && b != packageName) return 1;
        if (b == packageName && a != packageName) return -1;
        return a.compareTo(b);
      });

    for (final pkg in sortedPackages) {
      final pkgComponents = componentsByPackage[pkg]!;
      final pkgDir = Directory('${generatedRootDir.path}/$pkg');

      final podFn = await _podWriter.write(
        packageDir: pkgDir,
        packageName: pkg,
        components: pkgComponents,
        libraryAliases: libraryAliases,
        classToPrefix: classToPrefix,
        usedPodNames: usedPodNames,
        classByName: classByName,
        podMethodByReturnType: podMethodByReturnType,
      );
      if (podFn != null) {
        partPaths.add('$pkg/${Constant.REGISTRY_PODS_FILE_NAME}');
        podFns.add(podFn);
      }

      final typeFn = await _typeWriter.write(
        packageDir: pkgDir,
        packageName: pkg,
        components: pkgComponents,
        libraryAliases: libraryAliases,
        registeredTypes: registeredTypes,
      );
      if (typeFn != null) {
        partPaths.add('$pkg/${Constant.REGISTRY_TYPES_FILE_NAME}');
        typeFns.add(typeFn);
      }

      final ctorFn = await _constructorWriter.write(
        packageDir: pkgDir,
        packageName: pkg,
        components: pkgComponents,
        libraryAliases: libraryAliases,
        registeredConstructors: registeredConstructors,
      );
      if (ctorFn != null) {
        partPaths.add('$pkg/${Constant.REGISTRY_CONSTRUCTORS_FILE_NAME}');
        constructorFns.add(ctorFn);
      }

      final fieldFn = await _fieldWriter.write(
        packageDir: pkgDir,
        packageName: pkg,
        components: pkgComponents,
        libraryAliases: libraryAliases,
        registeredMembers: registeredMembers,
      );
      if (fieldFn != null) {
        partPaths.add('$pkg/${Constant.REGISTRY_FIELDS_FILE_NAME}');
        fieldFns.add(fieldFn);
      }

      final methodFn = await _methodWriter.write(
        packageDir: pkgDir,
        packageName: pkg,
        components: pkgComponents,
        libraryAliases: libraryAliases,
        registeredMembers: registeredMembers,
      );
      if (methodFn != null) {
        partPaths.add('$pkg/${Constant.REGISTRY_METHODS_FILE_NAME}');
        methodFns.add(methodFn);
      }
    }

    final annotationFn = await _annotationWriter.write(
      generatedRootDir: generatedRootDir,
      components: [for (final pkg in sortedPackages) ...componentsByPackage[pkg]!],
    );
    partPaths.add(Constant.REGISTRY_ANNOTATIONS_FILE_NAME);

    final sdkResult = await _sdkTypeWriter.write(generatedRootDir: generatedRootDir);
    if (sdkResult != null) {
      partPaths.add(sdkResult.partPath);
    }

    // 3. Write master library file `lib/_jetleaf/<main|test>/registry.g.dart`
    final buffer = StringBuffer();
    writeGeneratedHeader(buffer, 'AOT Master Registry for [$packageName]');
    for (final imp in baseImports) {
      buffer.writeln(imp);
    }
    if (sdkResult != null) {
      for (final imp in sdkResult.importLines) {
        buffer.writeln(imp);
      }
    }
    for (final entry in libraryAliases.entries) {
      buffer.writeln("import '${entry.key}' as ${entry.value};");
    }
    buffer.writeln();
    for (final partPath in partPaths) {
      buffer.writeln("part '$partPath';");
    }
    buffer.writeln();
    buffer.writeln(_valueResolver);
    buffer.writeln(_optionalHelper);
    final registrarName = forTests
      ? Constant.REGISTER_TEST_GENERATED_ARTIFACTS_FN_NAME
      : Constant.REGISTER_GENERATED_ARTIFACTS_FN_NAME;
    final reloadName = forTests
      ? Constant.RELOAD_TEST_GENERATED_ARTIFACTS_FN_NAME
      : Constant.RELOAD_GENERATED_ARTIFACTS_FN_NAME;
    buffer.writeln('bool _runtimeInitialized = false;');
    buffer.writeln();
    buffer.writeln('/// Whether [profiles] is satisfied by [activeProfiles].');
    buffer.writeln('///');
    buffer.writeln('/// An empty profile list always matches. Otherwise at least one profile');
    buffer.writeln('/// must be active; [negate] inverts the result (`@Profile(negate: true)`).');
    buffer.writeln('bool _matchesProfile(Set<String> activeProfiles, List<String> profiles, bool negate) {');
    buffer.writeln('  if (profiles.isEmpty) return true;');
    buffer.writeln('  final matches = profiles.any(activeProfiles.contains);');
    buffer.writeln('  return negate ? !matches : matches;');
    buffer.writeln('}');
    buffer.writeln();
    buffer.writeln('/// Registers generated declarations, members, and pods into [factory].');
    buffer.writeln('/// Pure Dart closures — zero runtime reflection.');
    buffer.writeln('Future<void> $registrarName([DefaultListablePodFactory? factory, bool? force = false, Set<String>? activeProfiles]) async {');
    buffer.writeln('  _initRuntime(force ?? false);');
    buffer.writeln('  if (factory == null) return;');
    buffer.writeln('  final profiles = activeProfiles ?? const <String>{};');
    for (final fn in podFns) {
      buffer.writeln('  await $fn(factory, profiles);');
    }
    buffer.writeln('}');
    buffer.writeln();
    buffer.writeln('/// Re-binds [MaterializedLibrary] dispatch tables and pod definitions after a Hot Reload.');
    buffer.writeln('Future<void> $reloadName([DefaultListablePodFactory? factory, Set<String> activeProfiles = const {}]) =>');
    buffer.writeln('    $registrarName(factory, true, activeProfiles);');
    buffer.writeln();
    buffer.writeln('/// Registers runtime hints and constructors.');
    buffer.writeln('void _initRuntime([bool force = false]) {');
    buffer.writeln('  if (_runtimeInitialized && !force) return;');
    buffer.writeln('  _runtimeInitialized = true;');
    if (sdkResult != null) {
      buffer.writeln('  ${sdkResult.functionName}();');
    }
    for (final fn in typeFns) {
      buffer.writeln('  $fn();');
    }
    for (final fn in constructorFns) {
      buffer.writeln('  $fn();');
    }
    for (final fn in fieldFns) {
      buffer.writeln('  $fn();');
    }
    for (final fn in methodFns) {
      buffer.writeln('  $fn();');
    }
    buffer.writeln('  $annotationFn();');
    buffer.writeln('}');
    buffer.writeln();
    buffer.writeln('/// Auto-discovered [ApplicationModule] SPI that installs generated pods.');
    buffer.writeln('final class GeneratedAotApplicationModule implements ApplicationModule {');
    buffer.writeln('  @override');
    buffer.writeln('  Future<void> configure(ApplicationContext context) async {');
    buffer.writeln('    final podFactory = context.getPodFactory();');
    buffer.writeln('    if (podFactory is DefaultListablePodFactory) {');
    buffer.writeln('      await $registrarName(podFactory, false, context.getEnvironment().getActiveProfiles().toSet());');
    buffer.writeln('    }');
    buffer.writeln('  }');
    buffer.writeln();
    buffer.writeln('  @override');
    buffer.writeln('  List<Object?> equalizedProperties() => [];');
    buffer.writeln('}');

    final masterContent = buffer.toString();
    final masterFile = File('${generatedRootDir.path}/${Constant.REGISTRY_FILE_NAME}');
    await masterFile.writeAsString(masterContent);

    // Also write the facade `lib/_jetleaf/<main|test>.dart` that re-exports the
    // master registry so consumers can `import 'package:<pkg>/_jetleaf/<main|test>.dart'`.
    final facadeDir = Directory(p.join(projectRoot.path, 'lib', Constant.JETLEAF_GENERATED_DIR_NAME));
    if (!facadeDir.existsSync()) {
      facadeDir.createSync(recursive: true);
    }
    final facadeName = forTests ? 'test.dart' : 'main.dart';
    final facadeFile = File('${facadeDir.path}/$facadeName');
    await facadeFile.writeAsString('''
${Constant.getHeader()}

/// Jetleaf ${forTests ? 'test' : 'production'} artifact registry exports.
///
/// Re-exports [registry.g.dart] so applications can import this file instead of
/// deep-importing the generated registry.
library;

export '${forTests ? 'test' : 'main'}/${Constant.REGISTRY_FILE_NAME}';
''');

    // Also write summary manifest in .jetleaf/generated
    final outDir = JetleafPaths.generatedDir(projectRoot);
    if (!outDir.existsSync()) {
      outDir.createSync(recursive: true);
    }
    final targetFile = File('${outDir.path}/jetleaf_aot.g.dart');
    await targetFile.writeAsString(
      "// Generated AOT Registry located at ${Constant.GENERATED_DIR_NAME}/${Constant.REGISTRY_FILE_NAME}\n"
      "export '../../${Constant.GENERATED_DIR_NAME}/${Constant.REGISTRY_FILE_NAME}';\n",
    );

    return masterFile;
  }

  /// Runtime support shared by generated pod suppliers for nullable injectable parameters.
  ///
  /// Resolves an optional dependency to `null` instead of throwing when the pod is absent.
  static const String _optionalHelper = '''
/// Resolves an optional dependency to `null` instead of throwing when the pod is absent.
/// Used for nullable injectable parameters (e.g. `SomeService? service`).
Future<T?> _optional<T>(PodFactory factory, Future<T> Function() supplier) async {
  try {
    return await supplier();
  } catch (_) {
    return null;
  }
}''';
  /// Runtime support shared by generated pod suppliers that bind `@Value`-annotated
  /// parameters (e.g. `@Pod() Foo foo(@Value('#{app.name:default}') String name)`).
  ///
  /// Resolves the placeholder expression against the application environment and
  /// converts the result to [targetType] through the pod factory conversion service.
  static const String _valueResolver = '''
/// Resolves an `@Value` placeholder expression against the application environment,
/// then converts the result to [targetType] via the pod factory conversion service.
/// Used by `@Pod` factory suppliers that bind `@Value`-annotated parameters.
Future<Object?> _resolveConfigValue<T>(PodFactory factory, String expression, Class<T> targetType) async {
  final Object? contextObject = await factory.get(Class<ApplicationContext>());
  final dynamic context = contextObject;
  final dynamic env = context.getEnvironment();
  String resolved = env.resolvePlaceholders(expression) as String;
  if (resolved == expression && expression.contains('#{')) {
    resolved = env.resolvePlaceholders(expression.replaceAll('#{', r'\${')) as String;
  }
  if (resolved == expression && (expression.contains('#{') || expression.contains(r'\${'))) {
    throw IllegalStateException(
      'Failed to resolve @Value placeholder "\$expression". '
      'Ensure it is defined in your configuration (e.g. resources/application.yaml) '
      'or provide a default, e.g. "#{key:default}".',
    );
  }
  final Object? configurable = factory is ConfigurablePodFactory ? factory : null;
  final Object? converted = configurable != null
    ? (configurable as ConfigurablePodFactory).getConversionService().convert<T>(resolved, targetType)
    : null;
  return converted ?? resolved;
}''';
  /// Extracts the root package name segment from a `package:...` URI string.
  ///
  /// Examples:
  /// - `'package:jetleaf_core/core.dart'` -> `'jetleaf_core'`
  /// - `'file:///some/path/file.dart'` -> [fallbackPackageName]
  String _extractPackageName(String libraryUri, String fallbackPackageName) {
    if (libraryUri.startsWith(Constant.PACKAGE_URI_PREFIX)) {
      final withoutScheme = libraryUri.substring(Constant.PACKAGE_URI_PREFIX.length);
      final slashIndex = withoutScheme.indexOf('/');
      if (slashIndex > 0) {
        return withoutScheme.substring(0, slashIndex);
      }
    }
    return fallbackPackageName;
  }

  /// Checks whether a `file://.../*_test.dart` suite imports the generated test
  /// AOT registry directly or transitively through local test helper files.
  ///
  /// `dart test`'s incremental `FrontendServer` compiles each `*_test.dart`
  /// file as a standalone root. If `lib/_jetleaf/test/registry.g.dart` imports
  /// a `*_test.dart` file that does not itself import `registry.g.dart`, then
  /// compiling that `*_test.dart` file prunes `registry.g.dart` from the
  /// incremental compiler's active graph and leaves dangling kernel references
  /// for subsequent suites.
  bool _testFileUsesAotRegistry(
    String fileUri,
    Map<String, bool> cache, [
    Set<String>? visiting,
  ]) {
    if (cache.containsKey(fileUri)) return cache[fileUri]!;
    final visited = visiting ?? <String>{};
    if (!visited.add(fileUri)) return false;
    try {
      final file = File.fromUri(Uri.parse(fileUri));
      if (!file.existsSync()) return cache[fileUri] = false;
      final content = file.readAsStringSync();
      if (content.contains('_jetleaf/test') || content.contains('registerTestGeneratedArtifacts')) {
        return cache[fileUri] = true;
      }
      final importPattern = RegExp(
        r"""^\s*(?:import|export)\s+['"]([^'"]+)['"]""",
        multiLine: true,
      );
      for (final match in importPattern.allMatches(content)) {
        final rawImport = match.group(1);
        if (rawImport == null || rawImport.startsWith(Constant.DART_URI_PREFIX) || rawImport.startsWith(Constant.PACKAGE_URI_PREFIX)) {
          continue;
        }
        final resolvedUri = Uri.parse(fileUri).resolve(rawImport).toString();
        if (_testFileUsesAotRegistry(resolvedUri, cache, visited)) {
          return cache[fileUri] = true;
        }
      }
    } catch (_) {}
    return cache[fileUri] = false;
  }
}