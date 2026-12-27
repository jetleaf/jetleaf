import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart' as ast;
import 'package:path/path.dart' as p;

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// A public Dart SDK throwable type discovered from the installed SDK sources.
///
/// Instances describe a single public `Error` or `Exception` subtype found by
/// [AotSdkTypeRegistryWriter.discoverSdkThrowableTypes]. Each entry records the
/// declaring SDK library URI, the direct superclass, and the direct throwable
/// interfaces so the generated AOT registry can reproduce the hierarchy at
/// runtime through [MaterializedLibrary.registerTypeHierarchy].
///
/// The declaration is represented as simple names plus owning library URIs
/// (rather than runtime [Type] tokens) so it can be emitted as Dart source code
/// into the generated registry part file.
final class SdkThrowableType {
  /// The simple class name of the throwable declaration, for example
  /// `StateError`.
  final String name;

  /// The Dart SDK library URI that declares this type, for example
  /// `dart:core` or `dart:io`.
  final String libraryUri;

  /// The simple name of the direct superclass, or `null` when the declaration
  /// has no explicit superclass clause.
  ///
  /// Only another throwable type or `Object` is retained; unrelated
  /// supertypes are omitted during discovery.
  final String? superClassName;

  /// The Dart SDK library URI that declares [superClassName].
  ///
  /// This is `null` when [superClassName] is `null`.
  final String? superClassLibraryUri;

  /// The simple names of the throwable interfaces implemented directly by this
  /// type, in declaration order.
  ///
  /// Non-throwable interfaces are omitted. Mixins listed in a `with` clause are
  /// folded into this list because they participate in the same assignability
  /// hierarchy.
  final List<String> interfaceNames;

  /// The Dart SDK library URIs that declare the entries in [interfaceNames],
  /// in matching order.
  ///
  /// Each index corresponds to the interface at the same index in
  /// [interfaceNames]. The list is empty when [interfaceNames] is empty.
  final List<String> interfaceLibraryUris;

  /// Creates a description of a discovered Dart SDK throwable type.
  ///
  /// [name] and [libraryUri] identify the declaration. [superClassName] and
  /// [superClassLibraryUri] describe the direct throwable superclass when one
  /// was resolved. [interfaceNames] and [interfaceLibraryUris] describe the
  /// direct throwable interfaces in matching order.
  const SdkThrowableType({
    required this.name,
    required this.libraryUri,
    this.superClassName,
    this.superClassLibraryUri,
    this.interfaceNames = const [],
    this.interfaceLibraryUris = const [],
  });

  /// The fully qualified declaration name in `dart:library.ClassName` form,
  /// for example `dart:core.StateError`.
  String get qualifiedName => '$libraryUri.$name';
}

/// The outcome of writing the SDK type hierarchy registry part file.
///
/// Returned by [AotSdkTypeRegistryWriter.write] when the SDK was located and at
/// least one public throwable type was discovered. The master AOT registry
/// writer uses these values to register the part directive, add the required
/// SDK library imports, and invoke the generated registration function during
/// runtime initialization.
final class SdkTypeRegistryResult {
  /// The name of the top-level registration function emitted into the part
  /// file.
  ///
  /// The master registry invokes this function once when initializing the AOT
  /// runtime so every discovered SDK throwable type is registered with
  /// [MaterializedLibrary].
  final String functionName;

  /// The generated part file name relative to the master `registry.g.dart`
  /// file (currently [Constant.REGISTRY_SDK_TYPES_FILE_NAME]).
  ///
  /// The master registry adds this value as a `part` directive.
  final String partPath;

  /// SDK `import` directives required by the generated part file.
  ///
  /// Each entry is a complete `import '<uri>' as <prefix>;` line for a non-core
  /// Dart SDK library referenced by the emitted type registrations (for example
  /// `dart:io`). The list is empty when all discovered types live in
  /// `dart:core`, which is in scope without an import. The master registry
  /// emits these lines at library scope before the part directives.
  final List<String> importLines;

  /// Creates a description of the generated SDK hierarchy registry.
  ///
  /// [functionName] is the generated registration function, [partPath] is the
  /// part file name relative to the master registry, and [importLines] are the
  /// complete SDK import directives required by the generated code.
  const SdkTypeRegistryResult({
    required this.functionName,
    required this.partPath,
    required this.importLines,
  });
}

/// {@template aot_sdk_type_registry_writer}
/// 🧬 **Ahead-Of-Time (AOT) Dart SDK Throwable Hierarchy Registry Code Generator**
///
/// Generates [Constant.REGISTRY_SDK_TYPES_FILE_NAME] (a part of the master
/// `registry.g.dart`) containing registrations for every public Dart SDK
/// `Error` and `Exception` subtype discovered from the installed SDK sources.
///
/// ## Why this exists
///
/// Dart SDK classes never appear in scanned application sources, so runtime
/// reflection has to synthesize their declarations on demand. A synthesized
/// declaration without hierarchy metadata cannot participate in reflective
/// assignability: `Class.isAssignableFrom` / `isAssignableToError` cannot see
/// that `StateError` extends `Error`, or that `FormatException` implements
/// `Exception`. Framework features such as `@ExceptionHandler(StateError)`
/// then fail to match the thrown SDK error even though the handler target is
/// declared correctly.
///
/// Rather than maintaining a hand-written list of SDK core error classes inside
/// the runtime, this writer parses the installed Dart SDK sources once at build
/// time and discovers every public throwable type together with its direct
/// superclass and interface links. New error classes added by future Dart SDK
/// releases are picked up automatically on the next build.
///
/// ## Generated output
///
/// The emitted file is a root part of `registry.g.dart` placed next to
/// [Constant.REGISTRY_FILE_NAME]. It registers each discovered type with
/// [MaterializedLibrary.registerType] and records its direct hierarchy with
/// [MaterializedLibrary.registerTypeHierarchy]:
///
/// ```dart
/// // Generated in lib/_jetleaf/main/registry_sdk_types.g.dart
/// part of 'registry.g.dart';
///
/// void _registerSdkTypeHierarchies() {
///   MaterializedLibrary.registerType(
///     'StateError', StateError, 'dart:core.StateError',
///   );
///   MaterializedLibrary.registerTypeHierarchy(
///     StateError, 'dart:core.StateError', superClass: Error,
///   );
///   MaterializedLibrary.registerType(
///     'FormatException', FormatException, 'dart:core.FormatException',
///   );
///   MaterializedLibrary.registerTypeHierarchy(
///     FormatException, 'dart:core.FormatException',
///     interfaces: const [Exception],
///   );
/// }
/// ```
///
/// Types declared outside `dart:core` (for example `dart:io.IOException`) are
/// referenced through deterministic library prefixes, and the master registry
/// receives the matching aliased imports from [SdkTypeRegistryResult.importLines].
///
/// ## Discovery rules
///
/// - Only public classes (names not starting with `_`) are emitted.
/// - SDK libraries inspected are `dart:core`, `dart:async`, `dart:collection`,
///   `dart:convert`, `dart:io`, `dart:isolate`, and `dart:typed_data`.
/// - A class is considered throwable when its superclass, interfaces, or mixins
///   transitively reach `dart:core.Error` or `dart:core.Exception`.
/// - The superclass link is retained only when it is `Object` or another
///   throwable type; interface links retain only throwable types.
/// - Results are sorted by qualified name so generated output is deterministic.
///
/// ## SDK lookup
///
/// The installed SDK is located by [locateSdkLibDirectory]: the `DART_SDK`
/// environment variable is preferred when it points at a valid SDK, otherwise
/// the SDK is derived from [Platform.resolvedExecutable]. When no SDK `lib`
/// directory can be found, [write] returns `null` and leaves the master
/// registry without this part.
/// {@endtemplate}
final class AotSdkTypeRegistryWriter extends AotSubRegistrarWriter {
  /// {@macro aot_sdk_type_registry_writer}
  const AotSdkTypeRegistryWriter();

  /// Dart SDK library URIs inspected for throwable declarations, mapped to the
  /// import prefix used when referencing their types in generated code.
  ///
  /// `dart:core` maps to the empty prefix because its declarations are already
  /// in scope without an import. Other entries map to a stable `sdk_`-prefixed
  /// alias emitted by [write] in [SdkTypeRegistryResult.importLines].
  static const Map<String, String> _sdkLibraries = {
    Constant.DART_CORE_LIBRARY: '',
    Constant.DART_ASYNC_LIBRARY: 'sdk_async',
    'dart:collection': 'sdk_collection',
    'dart:convert': 'sdk_convert',
    'dart:io': 'sdk_io',
    'dart:isolate': 'sdk_isolate',
    'dart:typed_data': 'sdk_typed_data',
  };

  /// Qualified names of the root SDK throwable types that seed throwable
  /// reachability during discovery.
  ///
  /// A discovered class is emitted when it transitively extends, implements,
  /// or mixes in one of these seeded types.
  static const Set<String> _throwableRoots = {
    'dart:core.Error',
    'dart:core.Exception',
  };

  /// Parses the installed Dart SDK and writes the SDK throwable hierarchy part
  /// file into [generatedRootDir].
  ///
  /// The generated file is named [Constant.REGISTRY_SDK_TYPES_FILE_NAME] and is
  /// a part of the master `registry.g.dart`. It contains a top-level
  /// registration function that calls [MaterializedLibrary.registerType] and
  /// [MaterializedLibrary.registerTypeHierarchy] for every public throwable
  /// type discovered by [discoverSdkThrowableTypes].
  ///
  /// **Parameters:**
  /// - [generatedRootDir]: directory containing the master `registry.g.dart`
  ///   (normally `lib/_jetleaf/main` or `lib/_jetleaf/test`). It is created
  ///   recursively when it does not exist.
  ///
  /// **Returns:** a [SdkTypeRegistryResult] describing the generated function
  /// name, part file name, and SDK import lines required by the part, or
  /// `null` when [locateSdkLibDirectory] cannot find the SDK `lib` directory or
  /// no public throwable types were discovered.
  ///
  /// **Side effects:** overwrites any existing generated part file at
  /// `[generatedRootDir]/[Constant.REGISTRY_SDK_TYPES_FILE_NAME]`. The master
  /// registry is not modified here; [AotRegistrarWriter] consumes the result
  /// to add the `part` directive, imports, and runtime initialization call.
  ///
  /// Example:
  /// ```dart
  /// final result = await const AotSdkTypeRegistryWriter().write(
  ///   generatedRootDir: Directory('lib/_jetleaf/main'),
  /// );
  /// if (result != null) {
  ///   // Add result.partPath as a part and result.functionName() to _initRuntime.
  /// }
  /// ```
  Future<SdkTypeRegistryResult?> write({required Directory generatedRootDir}) async {
    final sdkLibDir = locateSdkLibDirectory();
    if (sdkLibDir == null) return null;

    final entries = discoverSdkThrowableTypes(sdkLibDirectory: sdkLibDir);
    if (entries.isEmpty) return null;

    final usedLibraries = <String>{};
    for (final entry in entries) {
      if (entry.libraryUri != Constant.DART_CORE_LIBRARY) {
        usedLibraries.add(entry.libraryUri);
      }

      if (entry.superClassLibraryUri case final uri? when uri != Constant.DART_CORE_LIBRARY) {
        usedLibraries.add(uri);
      }

      for (final uri in entry.interfaceLibraryUris) {
        if (uri != Constant.DART_CORE_LIBRARY) {
          usedLibraries.add(uri);
        }
      }
    }

    String typeExpression(String libraryUri, String name) {
      final prefix = _sdkLibraries[libraryUri];
      if (prefix == null) return name;
      return prefix.isEmpty ? name : '$prefix.$name';
    }

    const fnName = '_registerSdkTypeHierarchies';

    final buffer = StringBuffer();
    writeRootPartHeader(buffer, 'AOT SDK Type Hierarchy Registry');
    buffer.writeln('void $fnName() {');
    for (final entry in entries) {
      final typeExpr = typeExpression(entry.libraryUri, entry.name);
      buffer.writeln(
        "  MaterializedLibrary.registerType('${entry.name}', $typeExpr, '${entry.qualifiedName}');",
      );

      final args = StringBuffer("$typeExpr, '${entry.qualifiedName}'");
      if (entry.superClassName case final superName?) {
        final superUri = entry.superClassLibraryUri ?? Constant.DART_CORE_LIBRARY;
        args.write(', superClass: ${typeExpression(superUri, superName)}');
      }

      if (entry.interfaceNames.isNotEmpty) {
        final interfaces = <String>[];
        for (var i = 0; i < entry.interfaceNames.length; i++) {
          final uri = i < entry.interfaceLibraryUris.length
            ? entry.interfaceLibraryUris[i]
            : Constant.DART_CORE_LIBRARY;
          interfaces.add(typeExpression(uri, entry.interfaceNames[i]));
        }
        args.write(', interfaces: const [${interfaces.join(', ')}]');
      }
      buffer.writeln('  MaterializedLibrary.registerTypeHierarchy($args);');
    }
    buffer.writeln('}');

    if (!generatedRootDir.existsSync()) {
      generatedRootDir.createSync(recursive: true);
    }
    final file = File(p.join(generatedRootDir.path, Constant.REGISTRY_SDK_TYPES_FILE_NAME));
    await file.writeAsString(buffer.toString());

    final sortedLibraries = usedLibraries.toList()..sort();
    final importLines = [
      for (final uri in sortedLibraries) ...{
        "import '$uri' as ${_sdkLibraries[uri]};",
      }
    ];

    return SdkTypeRegistryResult(
      functionName: fnName,
      partPath: Constant.REGISTRY_SDK_TYPES_FILE_NAME,
      importLines: importLines,
    );
  }

  /// Locates the installed Dart SDK's `lib` directory.
  ///
  /// The `DART_SDK` environment variable is checked first; when it names an
  /// SDK root containing a `lib` directory, that directory is returned. This
  /// allows builds to target a specifically configured SDK (for example the
  /// Flutter-bundled Dart SDK) even when the build runs under another Dart
  /// executable.
  ///
  /// When `DART_SDK` is unset or invalid, the location is derived from
  /// [Platform.resolvedExecutable]: `<sdk>/bin/dart` resolves to `<sdk>/lib`.
  /// The derived directory is accepted only when both the `lib` directory and
  /// its `core` subdirectory exist, which guards against unrelated executable
  /// layouts.
  ///
  /// **Returns:** the SDK `lib` [Directory], or `null` when neither lookup
  /// yields a valid Dart SDK layout.
  ///
  /// Example:
  /// ```dart
  /// final sdkLib = AotSdkTypeRegistryWriter.locateSdkLibDirectory();
  /// print(sdkLib?.path); // e.g. /usr/local/flutter/bin/cache/dart-sdk/lib
  /// ```
  static Directory? locateSdkLibDirectory() {
    final envSdk = Platform.environment['DART_SDK'];
    if (envSdk != null && envSdk.isNotEmpty) {
      final candidate = Directory(p.join(envSdk, 'lib'));
      if (candidate.existsSync()) return candidate;
    }

    final executable = File(Platform.resolvedExecutable);
    final sdkRoot = executable.parent.parent;
    final candidate = Directory(p.join(sdkRoot.path, 'lib'));
    if (candidate.existsSync() && Directory(p.join(candidate.path, 'core')).existsSync()) {
      return candidate;
    }

    return null;
  }

  /// Discovers every public `Error` / `Exception` subtype declared in the Dart
  /// SDK libraries listed in [_sdkLibraries].
  ///
  /// Each candidate `.dart` file under the selected SDK library directories is
  /// parsed with the analyzer (never `dart:mirrors`, which is unavailable to
  /// AOT executables). Files that do not mention `Error` or `Exception` are
  /// skipped cheaply. For each public class declaration, the direct superclass,
  /// implemented interfaces, and mixins are collected with the class's owning
  /// SDK library URI (read from a `part of 'dart:...'` directive when present,
  /// otherwise the library directory being scanned).
  ///
  /// Reachability is then computed recursively from the [_throwableRoots]:
  /// a class is throwable when its superclass, any implemented interface, or
  /// any mixin resolves to a throwable type. Only relationships pointing at
  /// `Object` or another throwable type are retained in the returned entries.
  ///
  /// **Parameters:**
  /// - [sdkLibDirectory]: optional SDK `lib` directory to inspect. Defaults to
  ///   [locateSdkLibDirectory] when omitted.
  ///
  /// **Returns:** a deterministically sorted (by [SdkThrowableType.qualifiedName])
  /// list of discovered public throwable types, or an empty list when no SDK
  /// directory is available or no throwable types can be parsed.
  ///
  /// **Notes:**
  /// - Private classes (`_`-prefixed) are ignored so generated code never
  ///   references inaccessible SDK internals.
  /// - Resolution prefers declarations in the same library, then `dart:core`,
  ///   then a unique match by simple name across the scanned SDK libraries.
  /// - Types that cannot be resolved to a known relationship retain only the
  ///   links that could be resolved.
  ///
  /// Example:
  /// ```dart
  /// final types = AotSdkTypeRegistryWriter.discoverSdkThrowableTypes();
  /// final stateError = types.firstWhere((t) => t.name == 'StateError');
  /// print(stateError.superClassName); // Error
  /// ```
  static List<SdkThrowableType> discoverSdkThrowableTypes({
    Directory? sdkLibDirectory,
  }) {
    final libDir = sdkLibDirectory ?? locateSdkLibDirectory();
    if (libDir == null) return const [];

    final rawClasses = <String, _RawSdkClass>{};
    final partOfPattern = RegExp(r'''part\s+of\s+['"]dart:([A-Za-z0-9_]+)['"]''');

    for (final libraryUri in _sdkLibraries.keys) {
      final dirName = libraryUri.split(':').last;
      final dir = Directory(p.join(libDir.path, dirName));
      if (!dir.existsSync()) continue;

      final files = dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith(Constant.DART_FILE_EXTENSION))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      for (final file in files) {
        String content;
        try {
          content = file.readAsStringSync();
        } catch (_) {
          continue;
        }
        // Cheap pre-filter: a throwable class declaration must mention its
        // own name, which always ends in `Error` or `Exception`.
        if (!content.contains('Error') && !content.contains('Exception')) continue;

        final unit = parseString(
          content: content,
          throwIfDiagnostics: false,
        ).unit;

        final declaredLib = partOfPattern.firstMatch(content);
        final owningLibrary = declaredLib != null ? 'dart:${declaredLib.group(1)}' : libraryUri;

        for (final declaration in unit.declarations.whereType<ast.ClassDeclaration>()) {
          final name = declaration.namePart.typeName.lexeme;
          if (name.startsWith('_')) continue;

          final superName = declaration.extendsClause?.superclass.name.lexeme;
          final interfaces = declaration.implementsClause?.interfaces
            .map((type) => type.name.lexeme)
            .toList(growable: false) ?? const <String>[];
          final mixins = declaration.withClause?.mixinTypes
            .map((type) => type.name.lexeme)
            .toList(growable: false) ?? const <String>[];

          rawClasses['$owningLibrary.$name'] = _RawSdkClass(
            name: name,
            libraryUri: owningLibrary,
            superClassName: superName,
            interfaceNames: interfaces,
            mixinNames: mixins,
          );
        }
      }
    }

    if (rawClasses.isEmpty) return const [];

    final byLibrary = <String, Map<String, _RawSdkClass>>{};
    final bySimpleName = <String, List<_RawSdkClass>>{};
    for (final raw in rawClasses.values) {
      byLibrary.putIfAbsent(raw.libraryUri, () => {})[raw.name] = raw;
      bySimpleName.putIfAbsent(raw.name, () => []).add(raw);
    }

    String? resolveKey(_RawSdkClass owner, String? name) {
      if (name == null) return null;
      final sameLib = byLibrary[owner.libraryUri]?[name];
      if (sameLib != null) return sameLib.qualifiedName;
      final core = byLibrary[Constant.DART_CORE_LIBRARY]?[name];
      if (core != null) return core.qualifiedName;
      final candidates = bySimpleName[name];
      if (candidates != null && candidates.length == 1) {
        return candidates.single.qualifiedName;
      }
      return null;
    }

    final reachable = <String, bool>{};
    final visiting = <String>{};

    bool isThrowableKey(String key) {
      if (_throwableRoots.contains(key)) return true;
      final cached = reachable[key];
      if (cached != null) return cached;
      final raw = rawClasses[key];
      if (raw == null) return false;
      if (!visiting.add(key)) return false;

      var result = false;
      for (final name in [
        if (raw.superClassName != null) raw.superClassName!,
        ...raw.interfaceNames,
        ...raw.mixinNames,
      ]) {
        final target = resolveKey(raw, name);
        if (target != null && isThrowableKey(target)) {
          result = true;
          break;
        }
      }
      visiting.remove(key);
      reachable[key] = result;
      return result;
    }

    final result = <SdkThrowableType>[];
    for (final raw in rawClasses.values) {
      if (!isThrowableKey(raw.qualifiedName)) continue;

      String? superName;
      String? superLibrary;
      if (raw.superClassName case final name?) {
        final key = resolveKey(raw, name);
        if (key != null && (key == 'dart:core.Object' || isThrowableKey(key))) {
          final resolved = rawClasses[key]!;
          superName = resolved.name;
          superLibrary = resolved.libraryUri;
        } else if (name == 'Object') {
          superName = 'Object';
          superLibrary = Constant.DART_CORE_LIBRARY;
        }
      }

      final interfaceNames = <String>[];
      final interfaceLibraries = <String>[];
      for (final name in [...raw.interfaceNames, ...raw.mixinNames]) {
        final key = resolveKey(raw, name);
        if (key == null || !isThrowableKey(key)) continue;
        final resolved = rawClasses[key]!;
        interfaceNames.add(resolved.name);
        interfaceLibraries.add(resolved.libraryUri);
      }

      result.add(SdkThrowableType(
        name: raw.name,
        libraryUri: raw.libraryUri,
        superClassName: superName,
        superClassLibraryUri: superLibrary,
        interfaceNames: interfaceNames,
        interfaceLibraryUris: interfaceLibraries,
      ));
    }

    result.sort((a, b) => a.qualifiedName.compareTo(b.qualifiedName));
    return result;
  }
}

/// Raw class declaration facts collected while scanning SDK source files.
///
/// [_RawSdkClass] is an internal intermediate representation used only by
/// [AotSdkTypeRegistryWriter.discoverSdkThrowableTypes]. It keeps unresolved
/// simple names for the superclass, interfaces, and mixins so relationships can
/// be resolved across SDK libraries once every scanned declaration is known.
final class _RawSdkClass {
  /// The simple class name declared by the SDK source, for example `StateError`.
  final String name;

  /// The owning SDK library URI, for example `dart:core`.
  final String libraryUri;

  /// The simple name of the direct superclass, or `null` when none was declared.
  final String? superClassName;

  /// The simple names of directly implemented interfaces, in source order.
  final List<String> interfaceNames;

  /// The simple names of directly applied mixins, in source order.
  final List<String> mixinNames;

  /// Creates raw declaration facts for a scanned SDK class.
  ///
  /// [name] and [libraryUri] identify the class; [superClassName],
  /// [interfaceNames], and [mixinNames] hold unresolved names that are resolved
  /// later against the complete set of scanned SDK declarations.
  const _RawSdkClass({
    required this.name,
    required this.libraryUri,
    required this.superClassName,
    required this.interfaceNames,
    required this.mixinNames,
  });

  /// The fully qualified declaration name in `dart:library.ClassName` form.
  String get qualifiedName => '$libraryUri.$name';
}