import 'package:jetleaf_core/lang.dart';

/// {@template aot_sub_registrar_writer}
/// 🛠️ **Base AOT Registry Code Generator**
///
/// An abstract foundational writer that provides shared code generation primitives,
/// identifier validation, naming sanitization, and standardized header generation
/// for all Ahead-Of-Time (AOT) sub-registry generators in the Jetleaf build pipeline.
///
/// ## 🛡️ Lint Suppression Architecture
///
/// Generated AOT artifacts contain complex synthetic identifiers, deep generic instantiations,
/// and dynamic type casts required for reflection-free execution. [AotSubRegistrarWriter] ensures
/// every generated file begins with comprehensive lint suppression directives (`// ignore_for_file: ...`),
/// preventing compiler warnings or IDE errors from surfacing in user workspaces regardless of
/// the user's local `analysis_options.yaml` configuration:
///
/// ```dart
/// // ignore_for_file: type=lint, unused_import, unused_local_variable, unnecessary_cast, ...
/// ```
///
/// ## 🎯 Usage Example
///
/// ```dart
/// class MyCustomAotWriter extends AotSubRegistrarWriter {
///   const MyCustomAotWriter();
///
///   void generate(StringBuffer buffer) {
///     // Write standardized header linked to root registry.g.dart
///     writeNestedPartHeader(buffer, 'Custom Sub-Registry');
///
///     final safeName = sanitizePackageIdentifier('my-package.core');
///     buffer.writeln('void _registerCustom_$safeName() { ... }');
///   }
/// }
/// ```
/// {@endtemplate}
abstract class AotSubRegistrarWriter {
  /// {@template aot_sub_registrar_writer_constructor}
  /// Creates a stateless writer.
  ///
  /// The base writer keeps no state: every operation receives the
  /// [StringBuffer] it writes into, so one `const` instance can serve any
  /// number of generators and registries. Subclasses are expected to declare a
  /// `const` constructor that forwards to this one.
  ///
  /// ### Example
  /// ```dart
  /// class MyWriter extends AotSubRegistrarWriter {
  ///   const MyWriter();
  /// }
  /// ```
  /// {@endtemplate}
  const AotSubRegistrarWriter();

  /// {@template aot_sub_registrar_writer_skipped_member_names}
  /// Members inherited from `Object` that must not be registered as custom
  /// field or method accessors.
  ///
  /// AOT registries enumerate the members of every pod class and emit a
  /// reflective dispatcher for each one. `Object` already provides
  /// `toString`, `hashCode`, `noSuchMethod`, `runtimeType` and `==` on every
  /// instance, so registering them again would shadow the root
  /// implementations and bloat the generated dispatch tables. Generators skip
  /// any member whose name is contained in this set.
  ///
  /// The value is [Constant.OBJECT_MEMBERS], so the set stays in sync with the
  /// rest of the framework rather than being duplicated here.
  ///
  /// ### See Also
  /// - [Constant.OBJECT_MEMBERS]
  /// {@endtemplate}
  static const Set<String> skippedMemberNames = Constant.OBJECT_MEMBERS;

  /// {@template aot_sub_registrar_writer_package_name_from_uri}
  /// Extracts the package name from a `package:` URI.
  ///
  /// `package:jetleaf_core/lang.dart` yields `jetleaf_core`: the prefix
  /// [Constant.PACKAGE_URI_PREFIX] is stripped and everything before the first
  /// `/` is returned. Registry generators use it to decide which package a
  /// declaration belongs to, for file placement and component-scan filtering.
  ///
  /// ### Parameters
  /// - [uri]: the library URI to inspect.
  ///
  /// ### Returns
  /// The package name, or `null` when [uri] is not a package URI, when it has
  /// no `/` after the prefix, or when the package segment is empty (for
  /// example `package:/foo.dart`). Non-package URIs such as `dart:core` or
  /// `file:///...` also return `null`, so callers must treat `null` as
  /// "package unknown" rather than "root package".
  /// {@endtemplate}
  static String? packageNameFromUri(String uri) {
    if (!uri.startsWith(Constant.PACKAGE_URI_PREFIX)) return null;
    final rest = uri.substring(Constant.PACKAGE_URI_PREFIX.length);
    final slash = rest.indexOf('/');
    if (slash <= 0) return null;
    return rest.substring(0, slash);
  }

  /// {@template aot_sub_registrar_writer_resolve_component_scan_roots}
  /// Collects the package names declared as scan roots by
  /// `@ComponentScan` annotations among [components].
  ///
  /// Both annotation forms are honoured: `basePackages` entries are taken
  /// verbatim (trimmed, empty strings dropped), and `basePackageClasses`
  /// entries are parsed for a `ClassType<Anchor>` token, the anchor is looked up
  /// in [components] by simple class name, and the anchor's library package is
  /// added when it can be resolved.
  ///
  /// An annotation is recognised when its name is `ComponentScan` or ends with
  /// `.ComponentScan`, so imported and prefixed forms both match.
  ///
  /// ### Parameters
  /// - [components]: the declarations of the current build; used both as the
  ///   source of annotations and as the lookup table for class anchors.
  ///
  /// ### Returns
  /// The set of root package names, or `null` when no `@ComponentScan` is
  /// present or none of them declares a usable root. Callers must treat `null`
  /// as "do not restrict registration" rather than "match nothing".
  ///
  /// ### Notes
  /// - Anchors whose class is not among [components], or whose library URI is
  ///   not a package URI, are silently ignored.
  /// - Duplicated roots collapse because the result is a [Set].
  /// {@endtemplate}
  Set<String>? resolveComponentScanRoots(List<ClassDeclaration> components) {
    const scanName = 'ComponentScan';
    const anchorPattern = r'ClassType<\s*([A-Za-z_$][A-Za-z0-9_$]*)\s*>';
    final roots = <String>{};

    for (final component in components) {
      for (final annotation in component.getAnnotations()) {
        final name = annotation.getName();
        if (name != scanName && !name.endsWith('.$scanName')) continue;

        final values = annotation.getUserProvidedValues();

        final basePackages = values['basePackages'];
        if (basePackages is List) {
          for (final entry in basePackages) {
            final s = entry?.toString().trim() ?? '';
            if (s.isNotEmpty) roots.add(s);
          }
        }

        final basePackageClasses = values['basePackageClasses'];
        if (basePackageClasses is List) {
          for (final entry in basePackageClasses) {
            final source = entry?.toString() ?? '';
            final match = RegExp(anchorPattern).firstMatch(source);
            if (match == null) continue;
            final anchor = components.where((c) => c.getName() == match.group(1)).firstOrNull;
            if (anchor == null) continue;
            final pkg = packageNameFromUri(anchor.getLibrary().getUri());
            if (pkg != null) roots.add(pkg);
          }
        }
      }
    }

    if (roots.isEmpty) return null;
    return roots;
  }

  /// {@template aot_sub_registrar_writer_resolve_effective_component_scan_roots}
  /// Resolves component-scan roots for [components] and discards them when
  /// nothing matches.
  ///
  /// A declared `@ComponentScan` that points at packages absent from the build
  /// would otherwise make the registrar drop every pod, because nothing is
  /// inside the roots. This method guards against that: it calls
  /// [resolveComponentScanRoots] and then checks whether at least one
  /// component in [components] satisfies [isComponentScanned].
  ///
  /// ### Parameters
  /// - [components]: the declarations of the current build.
  ///
  /// ### Returns
  /// The roots when at least one component is scanned, otherwise `null` -
  /// either because no scan was declared or because the declared roots match
  /// nothing, in which case registration must stay unrestricted.
  ///
  /// ### See Also
  /// - [resolveComponentScanRoots]
  /// - [isComponentScanned]
  /// {@endtemplate}
  Set<String>? resolveEffectiveComponentScanRoots(List<ClassDeclaration> components) {
    final roots = resolveComponentScanRoots(components);
    if (roots == null) return null;
    final matched = components.where((c) => isComponentScanned(c, roots));
    return matched.isEmpty ? null : roots;
  }

  /// {@template aot_sub_registrar_writer_is_component_scanned}
  /// Whether [component] belongs to one of the declared [scanRoots].
  ///
  /// The component's library URI is reduced with [packageNameFromUri] and the
  /// package is looked up in [scanRoots].
  ///
  /// ### Parameters
  /// - [component]: the declaration to test.
  /// - [scanRoots]: non-null package roots, as produced by
  ///   [resolveComponentScanRoots]. Passing `null` is not supported; call
  ///   [resolveComponentScanRoots] first.
  ///
  /// ### Returns
  /// `true` when the component's package is in [scanRoots], and also when the
  /// library URI is not a package URI (the component cannot be attributed to a
  /// package, so it is kept rather than silently dropped).
  /// {@endtemplate}
  bool isComponentScanned(ClassDeclaration component, Set<String> scanRoots) {
    final pkg = packageNameFromUri(component.getLibrary().getUri());
    if (pkg == null) return true;
    return scanRoots.contains(pkg);
  }

  /// {@template aot_sub_registrar_writer_escape_dart_string_literal}
  /// Escapes [value] for embedding inside a single-quoted Dart string literal
  /// in generated code.
  ///
  /// Three characters can terminate or corrupt a single-quoted literal and are
  /// escaped: `\` becomes `\\`, `'` becomes `\'`, and `$` becomes `\$` (a bare
  /// dollar starts interpolation, which broke proxy class names such as
  /// `$$JLInterfaced$$...` when they were emitted raw).
  ///
  /// The backslash is escaped first, so the replacements do not double-escape
  /// each other.
  ///
  /// ### Parameters
  /// - [value]: the raw text to embed.
  ///
  /// ### Returns
  /// A fragment without surrounding quotes, ready to interpolate into a
  /// `'...'` section of emitted source.
  ///
  /// ### Example
  /// ```dart
  /// final escaped = escapeDartStringLiteral(r"it's $5");
  /// print(escaped); // it\'s \$5
  /// ```
  /// {@endtemplate}
  String escapeDartStringLiteral(String value) {
    return value
      .replaceAll('\\', '\\\\')
      .replaceAll("'", "\\'")
      .replaceAll('\$', r'\$');
  }

  /// {@template aot_sub_registrar_writer_is_valid_dart_identifier}
  /// Whether [name] is a syntactically legal Dart identifier.
  ///
  /// The check is `^[a-zA-Z_$][a-zA-Z0-9_$]*$`, so it accepts letters, digits,
  /// `_` and `$`, provided the first character is not a digit. Registry
  /// generators use it to decide whether a reflected member name can be emitted
  /// as a symbol dispatch target.
  ///
  /// ### Parameters
  /// - [name]: the candidate identifier.
  ///
  /// ### Returns
  /// `true` for identifiers such as `foo`, `_bar`, `$baz` or `a1`; `false` for
  /// operator names (`[]`, `+`, `*`), symbols, whitespace-containing text and
  /// empty strings. Reserved words are **not** filtered: `class` passes.
  /// {@endtemplate}
  bool isValidDartIdentifier(String name) {
    return RegExp(r'^[a-zA-Z_$][a-zA-Z0-9_$]*$').hasMatch(name);
  }

  /// {@template aot_sub_registrar_writer_sanitize_package_identifier}
  /// Turns an arbitrary package name into a valid Dart identifier suffix.
  ///
  /// Every character outside `[a-zA-Z0-9_$]` - hyphens, dots, colons and
  /// spaces - is replaced by `_`. Generated sub-registry function and file
  /// names embed the package name, which is not itself a valid identifier
  /// (`jetleaf-core`), so it must be sanitized first.
  ///
  /// ### Parameters
  /// - [packageName]: the package name to sanitize.
  ///
  /// ### Returns
  /// The sanitized name; already-valid names are returned unchanged.
  ///
  /// ### Example
  /// ```dart
  /// sanitizePackageIdentifier('jetleaf-core.v2'); // 'jetleaf_core_v2'
  /// ```
  /// {@endtemplate}
  String sanitizePackageIdentifier(String packageName) {
    return packageName.replaceAll(RegExp(r'[^a-zA-Z0-9_$]'), '_');
  }

  /// {@template aot_sub_registrar_writer_camel_case}
  /// Converts a `PascalCase` class or type identifier to `camelCase`.
  ///
  /// Only the first character is lowercased; the rest of the string is left
  /// untouched. Used for default pod names and method-invoker identifiers,
  /// where a class such as `UserService` becomes the bean name `userService`.
  ///
  /// ### Parameters
  /// - [input]: the identifier to convert; an empty string is returned as is.
  ///
  /// ### Returns
  /// [input] with a lowercase first character.
  ///
  /// ### Notes
  /// Acronyms are not collapsed: `HTTPClient` becomes `hTTPClient`, not
  /// `httpClient`.
  ///
  /// ### Example
  /// ```dart
  /// camelCase('UserService'); // 'userService'
  /// camelCase('HTTPClient');  // 'hTTPClient'
  /// ```
  /// {@endtemplate}
  String camelCase(String input) {
    if (input.isEmpty) return input;
    return input[0].toLowerCase() + input.substring(1);
  }

  /// {@template aot_sub_registrar_writer_is_primitive_type}
  /// Whether [typeName] is a Dart primitive or a built-in collection type.
  ///
  /// Primitive values are treated as scalars during code generation: they are
  /// never looked up as IoC pods, because no pod can provide `int`, `String`
  /// or `List`. Registrars use this to decide whether a parameter or field
  /// type needs a dependency resolution step.
  ///
  /// ### Parameters
  /// - [typeName]: a type name as written in source, without generic arguments.
  ///
  /// ### Returns
  /// `true` for `int`, `double`, `num`, `String`, `bool`, `List`, `Map`, `Set`,
  /// `Iterable`, `dynamic`, `Object`, `void` and `Function`; `false` otherwise,
  /// including for parameterized forms such as `List<String>` (pass the raw
  /// name) and for user-defined types.
  /// {@endtemplate}
  bool isPrimitiveType(String typeName) {
    return const {
      'int',
      'double',
      'num',
      'String',
      'bool',
      'List',
      'Map',
      'Set',
      'Iterable',
      'dynamic',
      'Object',
      'void',
      'Function',
    }.contains(typeName);
  }

  /// {@template aot_sub_registrar_writer_render_collection_type_signature}
  /// Renders a generic collection type signature for [link].
  ///
  /// Produces text such as `List<CascadeType>` or `Map<String, User>` when
  /// [link] is a `List`, `Set`, `Iterable` or `Map` with concrete type
  /// arguments. It is used when emitting field and parameter types into the
  /// registry, where unresolved type parameters cannot be written because the
  /// generated code has no matching generic scope.
  ///
  /// ### Parameters
  /// - [link]: the type reference to render.
  /// - [typeParamNames]: names of type parameters that are still unresolved at
  ///   the emission site; defaults to an empty set.
  ///
  /// ### Returns
  /// The rendered signature, or `null` when [link] is not one of the four
  /// collection types, has no type arguments, contains an unresolved type
  /// parameter (see [_containsUnresolvedTypeParam]), or renders as
  /// `<name><dynamic>`.
  ///
  /// ### See Also
  /// - [_formatLinkSignature]
  /// {@endtemplate}
  String? renderCollectionTypeSignature(
    LinkDeclaration link, [
    Set<String> typeParamNames = const {},
  ]) {
    final name = link.getName();
    if (name != 'List' && name != 'Set' && name != 'Iterable' && name != 'Map') {
      return null;
    }
    final args = link.getTypeArguments();
    if (args.isEmpty) return null;
    if (_containsUnresolvedTypeParam(link, typeParamNames)) return null;
    final rendered = _formatLinkSignature(link);
    if (rendered == '$name<dynamic>') return null;
    return rendered;
  }

  /// {@template aot_sub_registrar_writer_contains_unresolved_type_param}
  /// Whether [link] or any of its type arguments refers to a name in
  /// [typeParamNames].
  ///
  /// The check is recursive: `Map<String, T>` is unresolved when `T` is a class
  /// type parameter, even though `String` is concrete. Registry emission uses
  /// it to skip signatures that would not compile outside the generic scope of
  /// the original declaration.
  ///
  /// ### Parameters
  /// - [link]: the type reference to inspect.
  /// - [typeParamNames]: the names considered unresolved.
  ///
  /// ### Returns
  /// `true` when the link's own name, or any nested type argument's name, is
  /// contained in [typeParamNames].
  /// {@endtemplate}
  bool _containsUnresolvedTypeParam(LinkDeclaration link, Set<String> typeParamNames) {
    final name = link.getName();
    if (typeParamNames.contains(name)) return true;
    for (final arg in link.getTypeArguments()) {
      if (_containsUnresolvedTypeParam(arg, typeParamNames)) return true;
    }
    return false;
  }

  /// {@template aot_sub_registrar_writer_format_link_signature}
  /// Renders [link] and its type arguments as Dart type syntax.
  ///
  /// Non-generic links render as their plain name; generic links render
  /// recursively as `Name<Arg1, Arg2>`. No package qualifier or nullability is
  /// added - the output is exactly the names the link declares.
  ///
  /// ### Parameters
  /// - [link]: the type reference to render.
  ///
  /// ### Returns
  /// The rendered signature, for example `Map<String, User>`.
  ///
  /// ### See Also
  /// - [renderCollectionTypeSignature]
  /// {@endtemplate}
  String _formatLinkSignature(LinkDeclaration link) {
    final name = link.getName();
    final args = link.getTypeArguments();
    if (args.isEmpty) return name;
    return '$name<${args.map(_formatLinkSignature).join(', ')}>';
  }

  /// {@template aot_sub_registrar_writer_write_generated_header}
  /// Writes the standard header of a generated AOT file.
  ///
  /// The emitted block starts with an `ignore_for_file` directive that
  /// suppresses every lint the synthetic registry code would otherwise
  /// trigger, then appends the Jetleaf ASCII banner, the auto-generated
  /// marker carrying [targetDescription], the do-not-edit warning and the
  /// license block from [Constant.getHeader].
  ///
  /// ### Parameters
  /// - [buffer]: the output buffer to write into.
  /// - [targetDescription]: human-readable description of the artifact,
  ///   embedded in the `AUTO-GENERATED` marker.
  /// - [partOf]: when given, a blank line and `part of '<partOf>';` directive
  ///   are appended after the header.
  ///
  /// ### Behavior
  /// A trailing blank line is always written, so subsequent content starts on
  /// a fresh line. The buffer is not inspected first: the header is appended
  /// wherever the buffer currently ends.
  ///
  /// ### See Also
  /// - [writeNestedPartHeader]
  /// - [writeRootPartHeader]
  /// {@endtemplate}
  void writeGeneratedHeader(StringBuffer buffer, String targetDescription, {
    String? partOf,
  }) {
    buffer.writeln('''// ignore_for_file: type=lint, unused_import, unused_local_variable, unnecessary_cast, avoid_redundant_argument_values, depend_on_referenced_packages, implementation_imports, invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member, invalid_use_of_internal_member, deprecated_member_use, unnecessary_non_null_assertion, duplicate_import, prefer_final_fields, library_prefixes, unnecessary_underscores, unnecessary_import, lines_longer_than_80_chars, avoid_dynamic_calls, inference_failure_on_function_invocation, unnecessary_nullable_for_final_variable_declarations, non_constant_identifier_names, avoid_shadowing_type_parameters
//
${Constant.getHeader(description: targetDescription)}''');
    if (partOf != null) {
      buffer.writeln();
      buffer.writeln("part of '$partOf';");
    }
    buffer.writeln();
  }

  /// {@template aot_sub_registrar_writer_write_nested_part_header}
  /// Writes the header of a package-nested sub-registry file.
  ///
  /// Nested sub-registries live in `lib/_jetleaf/<main|test>/<package>/` and
  /// are emitted as `part of '../registry.g.dart';`, so they share the root
  /// registry's scope. This delegates to [writeGeneratedHeader] with
  /// [Constant.REGISTRY_FILE_NAME] prefixed by `../`.
  ///
  /// ### Parameters
  /// - [buffer]: the output buffer to write into.
  /// - [description]: artifact description for the auto-generated marker;
  ///   defaults to `AOT Package Sub-Registry`.
  ///
  /// ### See Also
  /// - [writeRootPartHeader]
  /// {@endtemplate}
  void writeNestedPartHeader(StringBuffer buffer, [String description = 'AOT Package Sub-Registry']) {
    writeGeneratedHeader(
      buffer,
      description,
      partOf: '../${Constant.REGISTRY_FILE_NAME}',
    );
  }

  /// {@template aot_sub_registrar_writer_write_root_part_header}
  /// Writes the header of a root registry file.
  ///
  /// Root registries live directly in `lib/_jetleaf/<main|test>/` and are
  /// emitted as `part of 'registry.g.dart';`. This delegates to
  /// [writeGeneratedHeader] with [Constant.REGISTRY_FILE_NAME] as the part
  /// target.
  ///
  /// ### Parameters
  /// - [buffer]: the output buffer to write into.
  /// - [description]: artifact description for the auto-generated marker;
  ///   defaults to `AOT Root Registry`.
  ///
  /// ### See Also
  /// - [writeNestedPartHeader]
  /// {@endtemplate}
  void writeRootPartHeader(StringBuffer buffer, [String description = 'AOT Root Registry']) {
    writeGeneratedHeader(
      buffer,
      description,
      partOf: Constant.REGISTRY_FILE_NAME,
    );
  }
}