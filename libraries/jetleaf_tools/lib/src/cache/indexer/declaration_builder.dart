import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart' as ast;
import 'package:path/path.dart' as p;

import './discovered_files.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_parsed_unit}
/// One analyzed library unit plus the source context needed to build
/// declarations from it.
///
/// Produced in the first pass of [DeclarationBuilder.build]: the file is
/// parsed once, its package URI is resolved (following `part of` to the owning
/// library), and its imports are indexed for later link resolution.
/// {@endtemplate}
class _ParsedUnit {
  /// The source file.
  final File file;

  /// Name of the package that owns [file].
  final String packageName;

  /// Canonical `package:` URI of the library, or a `file:` URI when the file
  /// lies outside a package's `lib/` directory.
  final String uri;

  /// Source lines, used to compute declaration line numbers.
  final List<String> lines;

  /// Parsed AST of [file].
  final ast.CompilationUnit unit;

  /// Import URIs referenced by [unit], normalized to package or file URIs.
  final Set<String> imports;

  /// {@macro jetleaf_tools_parsed_unit}
  const _ParsedUnit({
    required this.file,
    required this.packageName,
    required this.uri,
    required this.lines,
    required this.unit,
    required this.imports,
  });
}

/// {@template jetleaf_tools_pending_annotation}
/// An annotation whose arguments were captured syntactically and whose
/// metadata is resolved in the final pass.
///
/// Annotations are built before all classes are known, so constructor
/// parameter names, field types and defaults cannot be resolved yet. Instances
/// are queued in [DeclarationBuilder._pendingAnnotations] and completed by
/// `_resolveAnnotations`.
/// {@endtemplate}
class _PendingAnnotation {
  /// The partially built annotation declaration.
  final StandardAnnotationDeclaration declaration;

  /// Simple annotation class name, for example `Query`.
  final String name;

  /// Named constructor used at the annotation site, or an empty string.
  final String constructorName;

  /// Positional arguments, evaluated from the AST in source order.
  final List<dynamic> positionalArgs;

  /// Named arguments, keyed by their source names.
  final Map<String, dynamic> namedArgs;

  /// {@macro jetleaf_tools_pending_annotation}
  const _PendingAnnotation({
    required this.declaration,
    required this.name,
    required this.constructorName,
    required this.positionalArgs,
    required this.namedArgs,
  });
}

/// {@template jetleaf_tools_pending_super_param}
/// A `super.name` constructor parameter whose type and default value must be
/// copied from the superclass constructor or field.
///
/// Dart allows `super(name)`, which has no declared type at the use site. The
/// information lives in the superclass hierarchy, which is only fully indexed
/// after all units are built, so the parameter is queued and resolved by
/// `_resolveSuperParameters`.
/// {@endtemplate}
class _PendingSuperParam {
  /// The parameter declaration to complete.
  final StandardParameterDeclaration parameter;

  /// Name of the class declaring the constructor that uses `super.name`.
  final String className;

  /// Name of the forwarded parameter.
  final String paramName;

  /// {@macro jetleaf_tools_pending_super_param}
  const _PendingSuperParam({
    required this.parameter,
    required this.className,
    required this.paramName,
  });
}

/// {@template jetleaf_tools_declaration_builder}
/// Builds Jetleaf declarations from discovered Dart files using the analyzer.
///
/// The builder is a three-pass pipeline over [DiscoveredFiles]:
///
/// 1. **Parse and index** — every analyzable file is parsed; package URIs,
///    imports, top-level constants and class-static constants are indexed.
/// 2. **Build declarations** — classes, mixins and enums become
///    [ClassDeclaration]s with constructors, fields, methods, annotations and
///    supertype links.
/// 3. **Resolve** — pending `super` parameters, link targets and annotation
///    metadata are completed once every declaration is known.
///
/// The result is a list of [ClassDeclaration]s directly; no intermediate
/// representation is exposed. Files that cannot be parsed are skipped rather
/// than failing the build.
/// {@endtemplate}
final class DeclarationBuilder {
  /// Top-level `const`/`final` initializers, keyed by variable name.
  ///
  /// Used by `_evalAstExpression` to evaluate annotation arguments that
  /// reference constants.
  final Map<String, ast.Expression> _topLevelConsts = {};

  /// Static class constants, keyed by `ClassName.member`.
  final Map<String, ast.Expression> _classStaticConsts = {};

  /// Annotations waiting for constructor and field metadata resolution.
  final List<_PendingAnnotation> _pendingAnnotations = [];

  /// `super` parameters waiting for their superclass declaration.
  final List<_PendingSuperParam> _pendingSuperParams = [];

  /// Every link created during a build, resolved in one pass.
  final List<StandardLinkDeclaration> _allLinks = [];

  /// Constant names currently being evaluated, guarded against cycles.
  final Set<String> _evaluatingConsts = {};

  /// Class whose body is currently being built, used to resolve unqualified
  /// static constants.
  String? _currentClassName;

  /// URI of the unit currently being built.
  String? _currentUri;

  /// Origin unit of each registered link, keyed by identity.
  final Map<StandardLinkDeclaration, String> _linkOriginUri = Map.identity();

  /// Import URIs per unit URI, used to resolve links to imported classes.
  final Map<String, Set<String>> _importsByUri = {};

  /// Builds class declarations from [files] in [packageName].
  ///
  /// Clears all per-build state, then runs the three passes described on
  /// [DeclarationBuilder]:
  ///
  /// 1. parse every analyzable file and index package URIs, imports and
  ///    constants;
  /// 2. build declarations for classes, mixins and enums;
  /// 3. resolve queued `super` parameters, links and annotation metadata.
  ///
  /// [files] supplies the analyzable sources and package metadata;
  /// [packageName] is the fallback owner when a file has no package mapping.
  ///
  /// A file that cannot be read or parsed is skipped without failing the
  /// build. Returns every declaration that was built.
  Future<List<ClassDeclaration>> build({required DiscoveredFiles files, required String packageName}) async {
    _topLevelConsts.clear();
    _classStaticConsts.clear();
    _pendingAnnotations.clear();
    _pendingSuperParams.clear();
    _allLinks.clear();
    _evaluatingConsts.clear();
    _linkOriginUri.clear();
    _importsByUri.clear();
    _currentUri = null;

    final parsedUnits = <_ParsedUnit>[];

    // Generated proxy implementations are normally excluded as generated
    // output, but they must be part of the declarations so the pod and type
    // registries can wire repositories and interception proxies.
    final sourceFiles = <File>{...files.getAnalyzableDartFiles()};
    sourceFiles.addAll(files.getGeneratedDataProxyFiles());

    // Pass 1: Parse AST units and index static/top-level constant declarations
    for (final file in sourceFiles) {
      try {
        final owner = files.packageNames[file.path] ?? files.packageNames[file.absolute.path] ?? packageName;
        final content = await file.readAsString();
        final result = parseString(content: content, throwIfDiagnostics: false);
        final unit = result.unit;
        final lines = content.split('\n');
        var uri = _resolveToPackageUri(file.path, owner);

        final imports = <String>{};
        for (final directive in unit.directives) {
          if (directive is ast.PartOfDirective) {
            final partUri = directive.uri?.stringValue;
            if (partUri != null) {
              final parentFilePath = p.normalize(p.join(p.dirname(file.path), partUri));
              uri = _resolveToPackageUri(parentFilePath, owner);
            }
            break;
          } else if (directive is ast.ImportDirective) {
            final importStr = directive.uri.stringValue;
            if (importStr != null && importStr.isNotEmpty) {
              if (importStr.startsWith(Constant.PACKAGE_URI_PREFIX) || importStr.startsWith(Constant.DART_URI_PREFIX)) {
                imports.add(importStr);
              } else {
                final resolved = p.normalize(p.join(p.dirname(uri), importStr));
                imports.add(resolved);
              }
            }
          }
        }

        _importsByUri[uri] = imports;
        _indexConstants(unit);
        parsedUnits.add(_ParsedUnit(
          file: file,
          packageName: owner,
          uri: uri,
          lines: lines,
          unit: unit,
          imports: imports,
        ));
      } catch (_) {
        // Skip files that can't be parsed
      }
    }

    // Pass 2: Build declarations for all classes, mixins, and enums
    final components = <ClassDeclaration>[];
    final classesByUri = <String, Map<String, ClassDeclaration>>{};
    for (final parsed in parsedUnits) {
      try {
        _currentUri = parsed.uri;
        final classes = _buildLibraryFromUnit(parsed);
        components.addAll(classes);
        final map = classesByUri.putIfAbsent(parsed.uri, () => <String, ClassDeclaration>{});
        for (final c in classes) {
          map[c.getName()] = c;
        }
      } catch (_) {}
    }
    _currentUri = null;

    // Build lookup map by simple name (prefer root package or public declarations)
    final classByName = <String, ClassDeclaration>{};
    for (final comp in components) {
      final name = comp.getName();
      if (!classByName.containsKey(name) || comp.getPackageUri().startsWith('package:$packageName/')) {
        classByName[name] = comp;
      }
    }

    // Pass 3: Resolve super formal parameters, links, and annotation metadata
    _resolveSuperParameters(classByName);
    _resolveLinks(classByName, classesByUri);
    _resolveAnnotations(classByName);

    return components;
  }

  /// Indexes top-level and class-level `static const`/`static final`
  /// initializers for constant evaluation.
  ///
  /// Top-level entries are keyed by variable name. Class statics are keyed by
  /// `ClassName.member`, and are also added under their simple name when that
  /// name is free, so unqualified references can still resolve. During
  /// evaluation the current class's static is preferred over the top-level
  /// entry, matching Dart's lexical lookup inside a class body.
  void _indexConstants(ast.CompilationUnit unit) {
    for (final decl in unit.declarations) {
      if (decl is ast.TopLevelVariableDeclaration) {
        if (decl.variables.isConst || decl.variables.isFinal) {
          for (final v in decl.variables.variables) {
            if (v.initializer != null) {
              _topLevelConsts[v.name.lexeme] = v.initializer!;
            }
          }
        }
      } else if (decl is ast.ClassDeclaration) {
        final className = decl.namePart.typeName.lexeme;
        if (decl.body is ast.BlockClassBody) {
          for (final member in (decl.body as ast.BlockClassBody).members) {
            if (member is ast.FieldDeclaration && member.isStatic && (member.fields.isConst || member.fields.isFinal)) {
              for (final v in member.fields.variables) {
                if (v.initializer != null) {
                  _classStaticConsts['$className.${v.name.lexeme}'] = v.initializer!;
                  _topLevelConsts.putIfAbsent(v.name.lexeme, () => v.initializer!);
                }
              }
            }
          }
        }
      }
    }
  }

  /// Builds all declarations of one parsed unit.
  ///
  /// Creates the synthetic [StandardLibraryDeclaration] for [parsed] and maps
  /// each top-level class, mixin and enum to its declaration. The library is
  /// public and non-synthetic; its parent package carries the owner name and an
  /// unknown version, because declaration resolution does not need versions.
  List<ClassDeclaration> _buildLibraryFromUnit(_ParsedUnit parsed) {
    final unit = parsed.unit;
    final uri = parsed.uri;
    final lines = parsed.lines;
    final declarations = <ClassDeclaration>[];

    final library = StandardLibraryDeclaration(
      uri: uri,
      name: uri,
      isPublic: true,
      isSynthetic: false,
      parentPackage: MaterialPackage(
        name: parsed.packageName,
        version: Constant.UNKNOWN_PACKAGE_NAME,
        isRootPackage: false,
        filePath: null,
        rootUri: null,
        dependencies: const [],
        devDependencies: const [],
        jetleafDependencies: const [],
      ),
    );

    for (final declaration in unit.declarations) {
      if (declaration is ast.ClassDeclaration) {
        declarations.add(_buildClass(declaration, uri, lines, library));
      } else if (declaration is ast.MixinDeclaration) {
        declarations.add(_buildMixin(declaration, uri, lines, library));
      } else if (declaration is ast.EnumDeclaration) {
        declarations.add(_buildEnum(declaration, uri, lines, library));
      }
    }

    return declarations;
  }

  /// Builds a class declaration from [node].
  ///
  /// Fields are collected first so constructors and parameters can resolve
  /// untyped field-formal and `super` parameters against their declared field
  /// types. Constructors and methods are built next, a synthetic default
  /// constructor is added for non-abstract classes without one, and the
  /// superclass, interfaces, mixins, type parameters and annotations are
  /// recorded.
  ///
  /// [uri] is the owning library URI, [lines] the source lines used for the
  /// declaration location, and [library] the parent declaration.
  /// `_currentClassName` is set for the duration of the call so constant
  /// evaluation can resolve unqualified static members.
  ClassDeclaration _buildClass(ast.ClassDeclaration node, String uri, List<String> lines, LibraryDeclaration library) {
    final name = node.namePart.typeName.lexeme;
    final prevClassName = _currentClassName;
    _currentClassName = name;
    try {
      final isPublic = !_isPrivateName(name);
      final qualifiedClassName = '$uri.$name';

      final constructors = <ConstructorDeclaration>[];
      final fields = <FieldDeclaration>[];
      final methods = <MethodDeclaration>[];
      final annotations = _buildAnnotations(node.metadata, library);

      if (node.body is ast.BlockClassBody) {
        final members = (node.body as ast.BlockClassBody).members;
        final fieldTypes = <String, String>{};
        final fieldLinks = <String, StandardLinkDeclaration>{};
        final fieldNullability = <String, bool>{};

        for (final member in members) {
          if (member is ast.FieldDeclaration) {
            final typeName = _resolveType(member.fields.type);
            final link = _buildTypeAnnotationLink(member.fields.type);
            final nullable = _isNullableType(member.fields.type);
            for (final v in member.fields.variables) {
              final vName = v.name.lexeme;
              fieldTypes[vName] = typeName;
              fieldLinks[vName] = link;
              fieldNullability[vName] = nullable;
            }
            fields.addAll(_buildFields(member, name, qualifiedClassName, library));
          }
        }

        for (final member in members) {
          if (member is ast.ConstructorDeclaration) {
            constructors.add(_buildConstructor(member, name, qualifiedClassName, library, fieldTypes, fieldLinks, fieldNullability));
          } else if (member is ast.MethodDeclaration) {
            methods.add(_buildMethod(member, name, qualifiedClassName, library));
          }
        }
      }

      if (constructors.isEmpty && node.abstractKeyword == null) {
        constructors.add(StandardConstructorDeclaration(
          name: '',
          type: Object,
          isPublic: true,
          isSynthetic: true,
          parentClass: _registerLink(StandardLinkDeclaration(
            name: name,
            type: Object,
            isPublic: isPublic,
            isSynthetic: false,
            pointerType: Object,
            qualifiedName: qualifiedClassName,
          )),
          parameters: const [],
          annotations: const [],
          sourceLocation: null,
          isConst: false,
          isFactory: false,
        ));
      }

      StandardLinkDeclaration? superClass;
      if (node.extendsClause != null) {
        superClass = _buildNamedTypeLink(node.extendsClause!.superclass);
      }

      final interfaces = <StandardLinkDeclaration>[];
      if (node.implementsClause != null) {
        for (final iface in node.implementsClause!.interfaces) {
          interfaces.add(_buildNamedTypeLink(iface));
        }
      }

      final mixins = <StandardLinkDeclaration>[];
      if (node.withClause != null) {
        for (final mixin in node.withClause!.mixinTypes) {
          mixins.add(_buildNamedTypeLink(mixin));
        }
      }

      final typeArguments = <LinkDeclaration>[];
      if (node.namePart.typeParameters case final typeParams?) {
        for (final tp in typeParams.typeParameters) {
          final tpName = tp.name.lexeme;
          typeArguments.add(_registerLink(StandardLinkDeclaration(
            name: tpName,
            type: Object,
            pointerType: Object,
            qualifiedName: tpName,
            isPublic: true,
            isSynthetic: false,
          )));
        }
      }

      return StandardClassDeclaration(
        name: name,
        type: Object,
        isPublic: isPublic,
        isSynthetic: false,
        library: library,
        constructors: constructors,
        fields: fields,
        methods: methods,
        superClass: superClass,
        interfaces: interfaces,
        mixins: mixins,
        typeArguments: typeArguments,
        annotations: annotations,
        sourceLocation: Uri.parse('$uri:${_getStartLine(node, lines)}'),
        isAbstract: node.abstractKeyword != null,
        isMixin: node.mixinKeyword != null,
        isSealed: node.sealedKeyword != null,
        isBase: node.baseKeyword != null,
        isInterface: node.interfaceKeyword != null,
        qualifiedName: qualifiedClassName,
        isFinal: node.finalKeyword != null,
        isRecord: false,
        packageUri: uri,
        simpleName: name,
        kind: TypeKind.classType,
      );
    } finally {
      _currentClassName = prevClassName;
    }
  }

  /// Builds a mixin declaration from [node].
  ///
  /// Mixins have no constructors, a `superClass` of `null`, and capture
  /// `implements` interfaces plus `on` constraints. Fields and methods are
  /// built like class members.
  ClassDeclaration _buildMixin(ast.MixinDeclaration node, String uri, List<String> lines, LibraryDeclaration library) {
    final name = node.name.lexeme;
    final isPublic = !_isPrivateName(name);
    final qualifiedClassName = '$uri.$name';

    final fields = <FieldDeclaration>[];
    final methods = <MethodDeclaration>[];
    for (final member in node.body.members) {
      if (member is ast.FieldDeclaration) {
        fields.addAll(_buildFields(member, name, qualifiedClassName, library));
      } else if (member is ast.MethodDeclaration) {
        methods.add(_buildMethod(member, name, qualifiedClassName, library));
      }
    }

    final interfaces = <StandardLinkDeclaration>[];
    if (node.implementsClause != null) {
      for (final iface in node.implementsClause!.interfaces) {
        interfaces.add(_buildNamedTypeLink(iface));
      }
    }

    final constraints = <StandardLinkDeclaration>[];
    if (node.onClause != null) {
      for (final constraint in node.onClause!.superclassConstraints) {
        constraints.add(_buildNamedTypeLink(constraint));
      }
    }

    final annotations = _buildAnnotations(node.metadata, library);

    return StandardMixinDeclaration(
      name: name,
      type: Object,
      isPublic: isPublic,
      isSynthetic: false,
      library: library,
      constructors: const [],
      fields: fields,
      methods: methods,
      superClass: null,
      interfaces: interfaces,
      mixins: const [],
      annotations: annotations,
      sourceLocation: Uri.parse('$uri:${_getStartLine(node, lines)}'),
      isAbstract: false,
      isMixin: true,
      isSealed: false,
      isBase: node.baseKeyword != null,
      isInterface: false,
      qualifiedName: qualifiedClassName,
      isFinal: false,
      isRecord: false,
      packageUri: uri,
      simpleName: name,
      constraints: constraints,
    );
  }

  /// Builds an enum declaration from [node].
  ///
  /// Enums are modeled as class-like declarations: fields, constructors,
  /// methods, interfaces and mixins are captured, and each enum constant
  /// becomes a [StandardEnumFieldDeclaration] linked to
  /// `<qualifiedName>.<constant>` with its declaration index as position.
  ClassDeclaration _buildEnum(ast.EnumDeclaration node, String uri, List<String> lines, LibraryDeclaration library) {
    final name = node.namePart.typeName.lexeme;
    final isPublic = !_isPrivateName(name);
    final qualifiedClassName = '$uri.$name';

    final constructors = <ConstructorDeclaration>[];
    final fields = <FieldDeclaration>[];
    final methods = <MethodDeclaration>[];
    final annotations = _buildAnnotations(node.metadata, library);

    final fieldTypes = <String, String>{};
    final fieldLinks = <String, StandardLinkDeclaration>{};
    final fieldNullability = <String, bool>{};

    for (final member in node.body.members) {
      if (member is ast.FieldDeclaration) {
        final typeName = _resolveType(member.fields.type);
        final link = _buildTypeAnnotationLink(member.fields.type);
        final nullable = _isNullableType(member.fields.type);
        for (final v in member.fields.variables) {
          final vName = v.name.lexeme;
          fieldTypes[vName] = typeName;
          fieldLinks[vName] = link;
          fieldNullability[vName] = nullable;
        }
        fields.addAll(_buildFields(member, name, qualifiedClassName, library));
      }
    }

    for (final member in node.body.members) {
      if (member is ast.ConstructorDeclaration) {
        constructors.add(_buildConstructor(member, name, qualifiedClassName, library, fieldTypes, fieldLinks, fieldNullability));
      } else if (member is ast.MethodDeclaration) {
        methods.add(_buildMethod(member, name, qualifiedClassName, library));
      }
    }

    final interfaces = <StandardLinkDeclaration>[];
    if (node.implementsClause != null) {
      for (final iface in node.implementsClause!.interfaces) {
        interfaces.add(_buildNamedTypeLink(iface));
      }
    }

    final mixins = <StandardLinkDeclaration>[];
    if (node.withClause != null) {
      for (final mixin in node.withClause!.mixinTypes) {
        mixins.add(_buildNamedTypeLink(mixin));
      }
    }

    final enumValues = <EnumFieldDeclaration>[];
    final enumBody = node.body;
    final enumConstants = enumBody is ast.BlockEnumBody
        ? enumBody.constants
        : const <ast.EnumConstantDeclaration>[];
    for (var i = 0; i < enumConstants.length; i++) {
      final constant = enumConstants[i];
      enumValues.add(StandardEnumFieldDeclaration(
        name: constant.name.lexeme,
        type: Object,
        isPublic: !_isPrivateName(constant.name.lexeme),
        isSynthetic: false,
        value: null,
        position: i,
        isNullable: false,
        parentName: name,
        linkDeclaration: _registerLink(StandardLinkDeclaration(
          name: constant.name.lexeme,
          type: Object,
          isPublic: true,
          isSynthetic: false,
          pointerType: Object,
          qualifiedName: '$qualifiedClassName.${constant.name.lexeme}',
        )),
      ));
    }

    return StandardEnumDeclaration(
      name: name,
      type: Object,
      isPublic: isPublic,
      isSynthetic: false,
      library: library,
      constructors: constructors,
      fields: fields,
      methods: methods,
      superClass: null,
      interfaces: interfaces,
      mixins: mixins,
      annotations: annotations,
      sourceLocation: Uri.parse('$uri:${_getStartLine(node, lines)}'),
      isAbstract: false,
      qualifiedName: qualifiedClassName,
      values: enumValues,
    );
  }

  /// Builds a constructor declaration from [node].
  ///
  /// The parent class link points at [qualifiedClassName]. [fieldTypes],
  /// [fieldLinks] and [fieldNullability] let untyped field-formal and `super`
  /// parameters inherit the corresponding field declaration. `const` and
  /// `factory` modifiers are preserved; the source location is `null` because
  /// constructors are reached through their parent class.
  ConstructorDeclaration _buildConstructor(
    ast.ConstructorDeclaration node,
    String className,
    String qualifiedClassName,
    LibraryDeclaration library, [
    Map<String, String>? fieldTypes,
    Map<String, StandardLinkDeclaration>? fieldLinks,
    Map<String, bool>? fieldNullability,
  ]) {
    final ctorName = node.name?.lexeme ?? '';
    final params = _buildParameters(
      node.parameters,
      library,
      className: className,
      fieldTypes: fieldTypes,
      fieldLinks: fieldLinks,
      fieldNullability: fieldNullability,
    );
    final annotations = _buildAnnotations(node.metadata, library);

    return StandardConstructorDeclaration(
      name: ctorName,
      type: Object,
      isPublic: node.name == null || !_isPrivateName(ctorName),
      isSynthetic: false,
      parentClass: _registerLink(StandardLinkDeclaration(
        name: className,
        type: Object,
        isPublic: !_isPrivateName(className),
        isSynthetic: false,
        pointerType: Object,
        qualifiedName: qualifiedClassName,
      )),
      parameters: params,
      annotations: annotations,
      sourceLocation: null,
      isConst: node.constKeyword != null,
      isFactory: node.factoryKeyword != null,
    );
  }

  /// Builds field declarations from [node].
  ///
  /// Every variable in a multi-variable field declaration becomes its own
  /// [StandardFieldDeclaration]. Field-level and variable-level annotations are
  /// merged in source order, and static/late/const/final/nullability modifiers
  /// are preserved.
  List<FieldDeclaration> _buildFields(
    ast.FieldDeclaration node,
    String className,
    String qualifiedClassName,
    LibraryDeclaration library,
  ) {
    final fields = <FieldDeclaration>[];
    final link = _buildTypeAnnotationLink(node.fields.type);
    final nullable = _isNullableType(node.fields.type);
    final annotations = _buildAnnotations(node.metadata, library);

    for (final field in node.fields.variables) {
      final fieldAnns = [
        ...annotations,
        ..._buildAnnotations(field.metadata, library),
      ];
      fields.add(StandardFieldDeclaration(
        name: field.name.lexeme,
        type: Object,
        parentClass: _registerLink(StandardLinkDeclaration(
          name: className,
          type: Object,
          isPublic: !_isPrivateName(className),
          isSynthetic: false,
          pointerType: Object,
          qualifiedName: qualifiedClassName,
        )),
        linkDeclaration: link,
        annotations: fieldAnns,
        isPublic: !_isPrivateName(field.name.lexeme),
        isSynthetic: false,
        sourceLocation: null,
        isStatic: node.isStatic,
        isLate: node.fields.isLate,
        isConst: node.fields.isConst,
        isFinal: node.fields.isFinal || node.fields.isConst,
        isNullable: nullable,
      ));
    }

    return fields;
  }

  /// Registers [link] for the post-pass in `_resolveLinks`.
  ///
  /// Records the link's origin unit when one is active, so the link can later
  /// be resolved against the declaring library's own declarations before
  /// falling back to imported libraries and the global name index.
  ///
  /// Returns [link] unchanged so callers can inline registration.
  StandardLinkDeclaration _registerLink(StandardLinkDeclaration link) {
    _allLinks.add(link);
    if (_currentUri != null) {
      _linkOriginUri[link] = _currentUri!;
    }
    return link;
  }

  /// Builds a [StandardLinkDeclaration] from [typeNode].
  ///
  /// Named types recurse through `_buildNamedTypeLink` to capture type
  /// arguments. Other annotations (function types, records, `dynamic`, ...)
  /// fall back to their source text with any trailing `?` stripped.
  StandardLinkDeclaration _buildTypeAnnotationLink(ast.TypeAnnotation? typeNode) {
    if (typeNode is ast.NamedType) {
      return _buildNamedTypeLink(typeNode);
    }
    final raw = _resolveType(typeNode);
    final clean = raw.endsWith('?') ? raw.substring(0, raw.length - 1) : raw;
    return _registerLink(StandardLinkDeclaration(
      name: clean,
      type: Object,
      pointerType: Object,
      qualifiedName: clean,
      isPublic: true,
      isSynthetic: false,
    ));
  }

  /// Builds a [StandardLinkDeclaration] from [namedType].
  ///
  /// Captures the simple name, publicness and every nested type argument
  /// recursively. The pointer qualified name starts as the simple name and is
  /// resolved later by `_resolveLinks`.
  StandardLinkDeclaration _buildNamedTypeLink(ast.NamedType namedType) {
    final name = namedType.name.lexeme;
    final typeArgs = <LinkDeclaration>[];
    if (namedType.typeArguments case final argsNode?) {
      for (final arg in argsNode.arguments) {
        typeArgs.add(_buildTypeAnnotationLink(arg));
      }
    }
    return _registerLink(StandardLinkDeclaration(
      name: name,
      type: Object,
      pointerType: Object,
      typeArguments: typeArgs,
      qualifiedName: name,
      isPublic: !_isPrivateName(name),
      isSynthetic: false,
    ));
  }

  /// Builds a method declaration from [node].
  ///
  /// Setters are stored with a trailing `=` so getters and setters share one
  /// name space. Return type, nullability, parameters, annotations and
  /// modifiers (`static`, `abstract`, `external`, getter/setter, async) are
  /// preserved. A method is abstract when its body is empty and it is not
  /// `external`.
  MethodDeclaration _buildMethod(
    ast.MethodDeclaration node,
    String className,
    String qualifiedClassName,
    LibraryDeclaration library,
  ) {
    final returnLink = _buildTypeAnnotationLink(node.returnType);
    final nullableReturn = _isNullableType(node.returnType);
    final params = _buildParameters(node.parameters, library, className: className);
    final annotations = _buildAnnotations(node.metadata, library);

    return StandardMethodDeclaration(
      name: node.isSetter ? '${node.name.lexeme}=' : node.name.lexeme,
      type: Object,
      returnType: returnLink,
      parameters: params,
      annotations: annotations,
      isPublic: !_isPrivateName(node.name.lexeme),
      isSynthetic: false,
      sourceLocation: null,
      isStatic: node.isStatic,
      isAbstract: node.body is ast.EmptyFunctionBody && node.externalKeyword == null,
      isExternal: node.externalKeyword != null,
      isGetter: node.isGetter,
      isSetter: node.isSetter,
      isAsync: node.body.isAsynchronous,
      parentClass: _registerLink(StandardLinkDeclaration(
        name: className,
        type: Object,
        isPublic: !_isPrivateName(className),
        isSynthetic: false,
        pointerType: Object,
        qualifiedName: qualifiedClassName,
      )),
      hasNullableReturn: nullableReturn,
    );
  }

  /// Builds parameter declarations from [params].
  ///
  /// Handles every analyzer 14 parameter form uniformly:
  /// - typed parameters use their declared type;
  /// - function-typed parameters become `Function` links, with nullability
  ///   from the function suffix;
  /// - untyped field-formal and `super` parameters inherit the enclosing
  ///   class's field metadata;
  /// - untyped optional parameters fall back to `dynamic`.
  ///
  /// Default values are evaluated from the AST, using the declared type as a
  /// hint for collection literals. Parameters keep their index, named /
  /// optional / required flags, annotations and publicness.
  ///
  /// Untyped `super` parameters are queued in [_pendingSuperParams] for the
  /// final pass, because the superclass may not be built yet.
  List<ParameterDeclaration> _buildParameters(
    ast.FormalParameterList? params,
    LibraryDeclaration library, {
    String? className,
    Map<String, String>? fieldTypes,
    Map<String, StandardLinkDeclaration>? fieldLinks,
    Map<String, bool>? fieldNullability,
  }) {
    if (params == null) return [];

    final parameters = <ParameterDeclaration>[];
    var index = 0;

    for (final param in params.parameters) {
      String? name;
      StandardLinkDeclaration? link;
      bool isNullable = false;
      final bool isRequired = param.isRequired;
      final bool isOptional = param.isOptional;
      final bool isNamed = param.isNamed;
      bool hasDefaultValue = false;
      dynamic defaultValue;
      bool isUnresolvedSuperParam = false;

      if (param.defaultClause != null) {
        hasDefaultValue = true;
        final declaredType = param.type?.toSource()
            ?? (fieldLinks != null ? fieldLinks[param.name?.lexeme ?? '']?.getName() : null);
        defaultValue = _evalAstExpression(param.defaultClause!.value, declaredType);
      }

      // Parameter resolution is uniform since analyzer 14: parameters are a
      // flat sealed hierarchy; field/super params distinguish themselves by
      // who owns the link, function-typed by the presence of a suffix.
      name = param.name?.lexeme ?? '';
      final tagged = param;

      if (param.functionTypedSuffix != null) {
        link = _registerLink(StandardLinkDeclaration(
          name: 'Function',
          type: Function,
          isPublic: true,
          isSynthetic: false,
          pointerType: Function,
          qualifiedName: 'Function',
        ));
        isNullable = param.functionTypedSuffix?.question != null;
      } else if (tagged.type != null) {
        link = _buildTypeAnnotationLink(tagged.type);
        isNullable = _isNullableType(tagged.type);
      } else if (tagged is ast.FieldFormalParameter || tagged is ast.SuperFormalParameter) {
        // Untyped field/super parameter: look up the declared field type via
        // the primary-constructor field map so the link round-trips.
        final fallbackName = name;
        if (fieldLinks != null && fallbackName.isNotEmpty && fieldLinks.containsKey(fallbackName)) {
          link = fieldLinks[fallbackName]!;
          isNullable = fieldNullability != null ? (fieldNullability[fallbackName] ?? false) : false;
        } else {
          final fallbackType = (fieldTypes != null ? fieldTypes[fallbackName] : null) ?? 'dynamic';
          final clean = fallbackType.endsWith('?') ? fallbackType.substring(0, fallbackType.length - 1) : fallbackType;
          link = _registerLink(StandardLinkDeclaration(
            name: clean,
            type: Object,
            isPublic: true,
            isSynthetic: false,
            pointerType: Object,
            qualifiedName: clean,
          ));
          isNullable = fallbackType.endsWith('?');
        }
        if (tagged is ast.SuperFormalParameter && tagged.type == null) {
          isUnresolvedSuperParam = true;
        }
      } else {
        link = _registerLink(StandardLinkDeclaration(
          name: 'dynamic',
          type: Object,
          isPublic: true,
          isSynthetic: false,
          pointerType: Object,
          qualifiedName: 'dynamic',
        ));
        isNullable = !isRequired;
      }

      final paramAnnotations = <AnnotationDeclaration>[
        ..._buildAnnotations(param.metadata, library),
      ];

      // `link` is assigned in every branch above, so it is non-null here.
      final paramDecl = StandardParameterDeclaration(
        name: name,
        type: Object,
        typeDeclaration: link,
        isNullable: isNullable,
        isRequired: isRequired,
        isOptional: isOptional,
        isNamed: isNamed,
        hasDefaultValue: hasDefaultValue,
        defaultValue: defaultValue,
        index: index,
        isPublic: !_isPrivateName(name),
        isSynthetic: false,
        sourceLocation: null,
        annotations: paramAnnotations,
      );
      if (isUnresolvedSuperParam && className != null) {
        _pendingSuperParams.add(_PendingSuperParam(
          parameter: paramDecl,
          className: className,
          paramName: name,
        ));
      }
      parameters.add(paramDecl);
      index++;
    }

    return parameters;
  }

  /// Builds annotation declarations for every annotation in [metadata].
  ///
  /// Returns an empty list for an empty node list. Each annotation is built by
  /// `_buildAnnotation` and queued for metadata resolution.
  List<AnnotationDeclaration> _buildAnnotations(ast.NodeList<ast.Annotation> metadata, LibraryDeclaration library) {
    if (metadata.isEmpty) return const [];
    return [
      for (final meta in metadata) ...[
        _buildAnnotation(meta, library)
      ],
    ];
  }

  /// Builds one annotation and queues it for resolution.
  ///
  /// Supports `@Name`, `@prefix.Name`, `@Name.constructor` and
  /// `@prefix.Name.constructor`, positional and named arguments, and type
  /// arguments (recorded as `__typeArgument` / `__typeArguments`). Positional
  /// arguments are also exposed as `$0`, `$1`, ... and the first one as
  /// `value` when no explicit `value` exists, matching the runtime convention.
  ///
  /// The returned declaration is incomplete until `_resolveAnnotations` runs.
  AnnotationDeclaration _buildAnnotation(ast.Annotation meta, LibraryDeclaration library) {
    String annName;
    String ctorName = meta.constructorName?.name ?? '';
    final id = meta.name;
    if (id is ast.PrefixedIdentifier) {
      annName = id.prefix.name;
      if (ctorName.isEmpty) {
        ctorName = id.identifier.name;
      }
    } else {
      annName = id.name;
    }

    final positionalArgs = <dynamic>[];
    final namedArgs = <String, dynamic>{};

    if (meta.arguments case final argList?) {
      for (final arg in argList.arguments) {
        final expression = arg.argumentExpression;
        if (arg is ast.NamedArgument) {
          namedArgs[arg.name.lexeme] = _evalAstExpression(expression);
        } else {
          positionalArgs.add(_evalAstExpression(expression));
        }
      }
    }

    final initialUserValues = <String, dynamic>{...namedArgs};
    for (var i = 0; i < positionalArgs.length; i++) {
      initialUserValues['\$$i'] = positionalArgs[i];
    }
    if (positionalArgs.length == 1 && !initialUserValues.containsKey('value')) {
      initialUserValues['value'] = positionalArgs[0];
    }
    if (meta.typeArguments case final typeArgs?) {
      final args = typeArgs.arguments.map((a) => a.toSource()).toList();
      if (args.isNotEmpty) {
        initialUserValues['__typeArgument'] = args.first;
        initialUserValues['__typeArguments'] = args;
      }
    }

    // Named redirecting constructors can encode field values that are not
    // written as user arguments. Preserve the effective value for known cases
    // the AOT registry generator relies on.
    if (annName == 'Profile' && ctorName == 'not' && !initialUserValues.containsKey('negate')) {
      initialUserValues['negate'] = true;
    }

    final initialFields = <String, AnnotationFieldDeclaration>{};
    var pos = 0;
    for (final entry in initialUserValues.entries) {
      if (entry.key.startsWith(r'$')) continue;
      initialFields[entry.key] = StandardAnnotationFieldDeclaration(
        name: entry.key,
        isPublic: true,
        isSynthetic: false,
        defaultValue: null,
        hasDefaultValue: false,
        userValue: entry.value,
        hasUserValue: true,
        position: pos++,
        type: Object,
        linkDeclaration: _registerLink(StandardLinkDeclaration(
          name: entry.key,
          type: Object,
          pointerType: Object,
          qualifiedName: entry.key,
          isPublic: true,
          isSynthetic: false,
        )),
      );
    }

    final link = _registerLink(StandardLinkDeclaration(
      name: annName,
      type: Object,
      isPublic: true,
      isSynthetic: false,
      pointerType: Object,
      qualifiedName: annName,
    ));

    final decl = StandardAnnotationDeclaration(
      linkDeclaration: link,
      instance: null,
      isPublic: true,
      isSynthetic: false,
      name: annName,
      type: Object,
      fields: initialFields,
      userProvidedValues: initialUserValues,
    );

    _pendingAnnotations.add(_PendingAnnotation(
      declaration: decl,
      name: annName,
      constructorName: ctorName,
      positionalArgs: positionalArgs,
      namedArgs: namedArgs,
    ));

    return decl;
  }

  /// Resolves queued `super.name` parameters.
  ///
  /// Walks the superclass chain of each pending parameter's class, looking for
  /// a matching field first (declared type) and then a constructor parameter
  /// (type and default). The first concrete match wins and cycles are guarded
  /// by a visited set. Unresolved parameters keep their dynamic fallback.
  void _resolveSuperParameters(Map<String, ClassDeclaration> classByName) {
    for (final pending in _pendingSuperParams) {
      var current = classByName[pending.className];
      final visited = <String>{};
      while (current != null && visited.add(current.getName())) {
        final superLink = current.getSuperClass();
        if (superLink == null) break;
        final superClass = classByName[superLink.getName()];
        if (superClass == null) break;

        // Check superclass constructor parameters first (for default values and types)
        ParameterDeclaration? matchedParam;
        for (final ctor in superClass.getConstructors()) {
          for (final p in ctor.getParameters()) {
            if (p.getName() == pending.paramName) {
              matchedParam = p;
              break;
            }
          }
          if (matchedParam != null) break;
        }

        // Also check superclass fields for concrete type declaration
        FieldDeclaration? matchedField;
        for (final f in superClass.getFields()) {
          if (f.getName() == pending.paramName) {
            matchedField = f;
            break;
          }
        }

        if (matchedField != null && matchedField.getLinkDeclaration().getName() != 'dynamic') {
          pending.parameter.resolveSuperParameter(
            typeDeclaration: matchedField.getLinkDeclaration(),
            isNullable: matchedField.isNullable(),
            hasDefaultValue: matchedParam?.getHasDefaultValue(),
            defaultValue: matchedParam?.getDefaultValue(),
          );
          break;
        } else if (matchedParam != null && matchedParam.getLinkDeclaration().getName() != 'dynamic') {
          pending.parameter.resolveSuperParameter(
            typeDeclaration: matchedParam.getLinkDeclaration(),
            isNullable: matchedParam.getIsNullable(),
            hasDefaultValue: matchedParam.getHasDefaultValue(),
            defaultValue: matchedParam.getDefaultValue(),
          );
          break;
        }

        current = superClass;
      }
    }
  }

  /// Resolves every registered link's qualified name.
  ///
  /// Links start with their simple name as the pointer qualified name. For
  /// each unresolved link, resolution searches, in order:
  ///
  /// 1. the link's origin library;
  /// 2. libraries imported by that origin;
  /// 3. the global simple-name index.
  ///
  /// A match records the target's qualified name and canonical URI.
  void _resolveLinks(Map<String, ClassDeclaration> classByName, Map<String, Map<String, ClassDeclaration>> classesByUri) {
    for (final link in _allLinks) {
      final name = link.getName();
      final qName = link.getPointerQualifiedName();
      if (qName == name) {
        ClassDeclaration? targetClass;
        final originUri = _linkOriginUri[link];
        if (originUri != null) {
          // 1. Check if defined in the same file/library
          targetClass = classesByUri[originUri]?[name];

          // 2. Check if defined in imported libraries
          if (targetClass == null) {
            final imports = _importsByUri[originUri];
            if (imports != null) {
              for (final imp in imports) {
                if (classesByUri[imp]?[name] case final found?) {
                  targetClass = found;
                  break;
                }
              }
            }
          }
        }

        // 3. Fall back to classByName
        targetClass ??= classByName[name];

        if (targetClass != null) {
          final pkgUri = targetClass.getPackageUri();
          final uri = pkgUri.isNotEmpty ? Uri.tryParse(pkgUri) : null;
          link.resolveLink(targetClass.getQualifiedName(), uri);
        }
      }
    }
  }

  /// Completes every queued annotation with resolved metadata.
  ///
  /// For each pending annotation:
  ///
  /// 1. locate its class, synthesizing a declaration for known SDK
  ///    annotations such as `Deprecated`;
  /// 2. merge named arguments and positional arguments mapped through the
  ///    target constructor's parameter order;
  /// 3. collect fields, parameter types and defaults across the annotation
  ///    class hierarchy;
  /// 4. build the final field map and resolved link, including synthetic
  ///    `__typeArgument` entries;
  /// 5. publish everything through `resolveMetadata`.
  void _resolveAnnotations(Map<String, ClassDeclaration> classByName) {
    for (final pending in _pendingAnnotations) {
      var annClass = classByName[pending.name];

      // Built-in Dart SDK annotations (e.g. @Deprecated, @Todo) are not
      // declared in project sources, so the AST scan never sees them.
      // Synthesize a minimal declaration so positional parameters are mapped
      // to their declared names — matching how jit scanning handles them.
      if (annClass == null) {
        if (_builtInAnnotationPositionalParameters.containsKey(pending.name)) {
          annClass = _synthesizeBuiltInAnnotation(pending.name);
          classByName[pending.name] = annClass;
        } else {
          continue;
        }
      }

      final userValues = <String, dynamic>{
        ...pending.declaration.getUserProvidedValues(),
        ...pending.namedArgs,
      };

      // Locate target constructor on the annotation class
      final ctors = annClass.getConstructors();
      ConstructorDeclaration? targetCtor;
      if (ctors.isNotEmpty) {
        targetCtor = ctors.firstWhere(
          (c) => c.getName() == pending.constructorName,
          orElse: () => ctors.firstWhere(
            (c) => c.getName().isEmpty,
            orElse: () => ctors.first,
          ),
        );
      }

      if (targetCtor != null && pending.positionalArgs.isNotEmpty) {
        final posParams = targetCtor.getParameters().where((p) => !p.getIsNamed()).toList();
        for (var i = 0; i < pending.positionalArgs.length; i++) {
          if (i < posParams.length) {
            final paramName = posParams[i].getName();
            userValues[paramName] = pending.positionalArgs[i];
          } else {
            userValues['\$$i'] = pending.positionalArgs[i];
          }
        }
      } else if (pending.positionalArgs.isNotEmpty) {
        for (var i = 0; i < pending.positionalArgs.length; i++) {
          userValues['\$$i'] = pending.positionalArgs[i];
        }
        if (pending.positionalArgs.length == 1 && !userValues.containsKey('value')) {
          userValues['value'] = pending.positionalArgs[0];
        }
      }

      // Collect all fields and constructor parameter defaults across annClass and its superclasses
      final allFields = <String, FieldDeclaration>{};
      final paramDefaults = <String, dynamic>{};
      final paramHasDefault = <String, bool>{};
      final paramLinks = <String, LinkDeclaration>{};

      var current = annClass;
      final visited = <String>{};
      while (visited.add(current.getName())) {
        for (final f in current.getFields()) {
          if (!f.getIsStatic()) {
            allFields.putIfAbsent(f.getName(), () => f);
          }
        }
        for (final c in current.getConstructors()) {
          for (final p in c.getParameters()) {
            paramLinks.putIfAbsent(p.getName(), () => p.getLinkDeclaration());
            if (p.getHasDefaultValue() && !paramHasDefault.containsKey(p.getName())) {
              paramHasDefault[p.getName()] = true;
              paramDefaults[p.getName()] = p.getDefaultValue();
            }
          }
        }
        final superLink = current.getSuperClass();
        if (superLink == null) break;
        final next = classByName[superLink.getName()];
        if (next == null) break;
        current = next;
      }

      final resolvedFields = <String, AnnotationFieldDeclaration>{};
      var pos = 0;

      final fieldNames = <String>{
        ...allFields.keys,
        ...paramLinks.keys,
        ...userValues.keys.where((k) => !k.startsWith(r'$')),
      };

      for (final fieldName in fieldNames) {
        final fieldDecl = allFields[fieldName];
        final link = fieldDecl?.getLinkDeclaration() ?? paramLinks[fieldName] ?? _registerLink(StandardLinkDeclaration(
          name: 'Object',
          type: Object,
          pointerType: Object,
          qualifiedName: 'Object',
          isPublic: true,
          isSynthetic: false,
        ));
        final hasDefault = paramHasDefault[fieldName] ?? false;
        final defaultVal = paramDefaults[fieldName];
        final hasUser = userValues.containsKey(fieldName);
        final userVal = userValues[fieldName];

        resolvedFields[fieldName] = StandardAnnotationFieldDeclaration(
          name: fieldName,
          isPublic: !_isPrivateName(fieldName),
          isSynthetic: false,
          defaultValue: defaultVal,
          hasDefaultValue: hasDefault,
          userValue: userVal,
          hasUserValue: hasUser,
          position: pos++,
          type: link.getType(),
          linkDeclaration: link,
          isFinal: fieldDecl?.getIsFinal() ?? true,
          isConst: fieldDecl?.getIsConst() ?? false,
          isNullable: fieldDecl?.isNullable() ?? (defaultVal == null && userVal == null),
        );
      }

      final pkgUri = annClass.getPackageUri();
      final uri = pkgUri.isNotEmpty ? Uri.tryParse(pkgUri) : null;
      final resolvedLink = StandardLinkDeclaration(
        name: annClass.getName(),
        type: annClass.getType(),
        pointerType: annClass.getType(),
        qualifiedName: annClass.getQualifiedName(),
        canonicalUri: uri,
        referenceUri: uri,
        isPublic: annClass.getIsPublic(),
        isSynthetic: annClass.getIsSynthetic(),
      );

      for (final entry in pending.declaration.getUserProvidedValues().entries) {
        if (entry.key.startsWith('__')) {
          userValues[entry.key] = entry.value;
          resolvedFields[entry.key] = StandardAnnotationFieldDeclaration(
            name: entry.key,
            isPublic: true,
            isSynthetic: true,
            defaultValue: null,
            hasDefaultValue: false,
            userValue: entry.value,
            hasUserValue: true,
            position: pos++,
            type: Object,
            linkDeclaration: _registerLink(StandardLinkDeclaration(
              name: entry.key,
              type: Object,
              pointerType: Object,
              qualifiedName: entry.key,
              isPublic: true,
              isSynthetic: true,
            )),
          );
        }
      }

      pending.declaration.resolveMetadata(
        linkDeclaration: resolvedLink,
        fields: resolvedFields,
        userProvidedValues: userValues,
      );
    }
  }

  /// Evaluates a constant AST expression into a Dart runtime value.
  ///
  /// Supports null, boolean, numeric and string literals (including adjacent
  /// strings and interpolation), symbols, parentheses, unary `-`/`!`, simple
  /// `+`/`-`/`*`, list/set/map literals with element type inference, type
  /// literals, `Duration` construction, and references to indexed top-level or
  /// class-static constants.
  ///
  /// [declaredType] is a hint used to disambiguate `{}` literals as maps.
  /// Anything unsupported falls back to its source text, so callers receive a
  /// best-effort value rather than an error.
  dynamic _evalAstExpression(ast.Expression? expr, [String? declaredType]) {
    if (expr == null) return null;
    if (expr is ast.NullLiteral) return null;
    if (expr is ast.BooleanLiteral) return expr.value;
    if (expr is ast.IntegerLiteral) return expr.value;
    if (expr is ast.DoubleLiteral) return expr.value;
    if (expr is ast.SimpleStringLiteral) return expr.value;
    if (expr is ast.AdjacentStrings) {
      return expr.strings.map((s) => _evalAstExpression(s)?.toString() ?? '').join();
    }
    if (expr is ast.StringInterpolation) {
      final buffer = StringBuffer();
      for (final el in expr.elements) {
        if (el is ast.InterpolationString) {
          buffer.write(el.value);
        } else if (el is ast.InterpolationExpression) {
          final val = _evalAstExpression(el.expression);
          buffer.write(val?.toString() ?? '');
        }
      }
      return buffer.toString();
    }
    if (expr is ast.SymbolLiteral) {
      return expr.components.map((t) => t.lexeme).join('.');
    }
    if (expr is ast.ParenthesizedExpression) {
      return _evalAstExpression(expr.expression);
    }
    if (expr is ast.PrefixExpression) {
      final operand = _evalAstExpression(expr.operand);
      final op = expr.operator.lexeme;
      if (op == '-') {
        if (operand is int) return -operand;
        if (operand is double) return -operand;
      } else if (op == '!') {
        if (operand is bool) return !operand;
      }
      return operand;
    }
    if (expr is ast.BinaryExpression) {
      final left = _evalAstExpression(expr.leftOperand);
      final right = _evalAstExpression(expr.rightOperand);
      final op = expr.operator.lexeme;
      if (op == '+' && left is String && right is String) return left + right;
      if (op == '+' && left is int && right is int) return left + right;
      if (op == '-' && left is int && right is int) return left - right;
      if (op == '*' && left is int && right is int) return left * right;
    }
    if (expr is ast.ListLiteral) {
      final items = <dynamic>[];
      for (final el in expr.elements) {
        if (el is ast.Expression) {
          items.add(_evalAstExpression(el));
        }
      }
      if (items.isNotEmpty) {
        if (items.every((e) => e is String)) return items.cast<String>().toList();
        if (items.every((e) => e is int)) return items.cast<int>().toList();
        if (items.every((e) => e is double)) return items.cast<double>().toList();
        if (items.every((e) => e is bool)) return items.cast<bool>().toList();
      }
      final typeArg = expr.typeArguments?.arguments.firstOrNull?.toSource();
      if (items.isEmpty) {
        if (typeArg == 'String') return <String>[];
        if (typeArg == 'int') return <int>[];
        if (typeArg == 'bool') return <bool>[];
      }
      return items;
    }
    if (expr is ast.SetOrMapLiteral) {
      var isMap = expr.elements.any((e) => e is ast.MapLiteralEntry) || (expr.typeArguments?.arguments.length == 2);
      if (!isMap && declaredType != null) {
        final base = declaredType.trim().split('<').first.trim();
        if (base == 'Map' || base == 'LinkedHashMap' || base == 'HashMap') isMap = true;
      }
      if (isMap) {
        final map = <String, dynamic>{};
        for (final el in expr.elements) {
          if (el is ast.MapLiteralEntry) {
            final k = _evalAstExpression(el.key)?.toString() ?? '';
            map[k] = _evalAstExpression(el.value);
          }
        }
        return map;
      } else {
        final items = <dynamic>{};
        for (final el in expr.elements) {
          if (el is ast.Expression) {
            items.add(_evalAstExpression(el));
          }
        }
        if (items.isNotEmpty) {
          if (items.every((e) => e is String)) return items.cast<String>().toSet();
          if (items.every((e) => e is int)) return items.cast<int>().toSet();
          if (items.every((e) => e is bool)) return items.cast<bool>().toSet();
        }
        final typeArg = expr.typeArguments?.arguments.firstOrNull?.toSource();
        if (items.isEmpty) {
          if (typeArg == 'String') return <String>{};
          if (typeArg == 'int') return <int>{};
        }
        return items;
      }
    }
    if (expr is ast.TypeLiteral) {
      return expr.type.toSource();
    }
    if (expr is ast.PrefixedIdentifier) {
      final key = '${expr.prefix.name}.${expr.identifier.name}';
      if (_classStaticConsts.containsKey(key) && _evaluatingConsts.add(key)) {
        try {
          return _evalAstExpression(_classStaticConsts[key]);
        } finally {
          _evaluatingConsts.remove(key);
        }
      }
      return key;
    }
    if (expr is ast.SimpleIdentifier) {
      final key = expr.name;
      if (_currentClassName != null) {
        final classKey = '$_currentClassName.$key';
        if (_classStaticConsts.containsKey(classKey) && _evaluatingConsts.add(classKey)) {
          try {
            return _evalAstExpression(_classStaticConsts[classKey]);
          } finally {
            _evaluatingConsts.remove(classKey);
          }
        }
      }
      if (_topLevelConsts.containsKey(key) && _evaluatingConsts.add(key)) {
        try {
          return _evalAstExpression(_topLevelConsts[key]);
        } finally {
          _evaluatingConsts.remove(key);
        }
      }
      return key;
    }
    if (expr is ast.MethodInvocation) {
      if (expr.target == null && expr.methodName.name == 'Duration') {
        return _evalDurationArgs(expr.argumentList);
      }
    }
    if (expr is ast.InstanceCreationExpression) {
      final typeName = expr.constructorName.type.name.lexeme;
      if (typeName == 'Duration') {
        return _evalDurationArgs(expr.argumentList);
      }
    }
    return expr.toSource();
  }

  /// Evaluates a `Duration(...)` argument list.
  ///
  /// Reads named `days`, `hours`, `minutes`, `seconds`, `milliseconds` and
  /// `microseconds` arguments, coercing numeric values and ignoring unknown
  /// names. Returns a [Duration] with the collected components.
  Duration _evalDurationArgs(ast.ArgumentList argumentList) {
    int days = 0;
    int hours = 0;
    int minutes = 0;
    int seconds = 0;
    int milliseconds = 0;
    int microseconds = 0;

    for (final arg in argumentList.arguments) {
      if (arg is ast.NamedArgument) {
        final name = arg.name.lexeme;
        final val = _evalAstExpression(arg.argumentExpression);
        final intVal = val is int ? val : (int.tryParse(val?.toString() ?? '') ?? 0);
        switch (name) {
          case 'days':
            days = intVal;
            break;
          case 'hours':
            hours = intVal;
            break;
          case 'minutes':
            minutes = intVal;
            break;
          case 'seconds':
            seconds = intVal;
            break;
          case 'milliseconds':
            milliseconds = intVal;
            break;
          case 'microseconds':
            microseconds = intVal;
            break;
        }
      }
    }

    return Duration(
      days: days,
      hours: hours,
      minutes: minutes,
      seconds: seconds,
      milliseconds: milliseconds,
      microseconds: microseconds,
    );
  }

  /// Whether [type] admits `null`.
  ///
  /// True for a missing annotation, an explicit `?`, `dynamic` and `Object?`.
  bool _isNullableType(ast.TypeAnnotation? type) {
    if (type == null) return true;
    if (type.question != null) return true;
    final src = type.toSource();
    return src.endsWith('?') || src == 'dynamic' || src == 'Object?';
  }

  /// Renders [type] as source text, or `dynamic` when absent.
  String _resolveType(ast.TypeAnnotation? type) {
    if (type == null) return 'dynamic';
    return type.toString();
  }

  /// Whether [name] is library-private (starts with `_`).
  bool _isPrivateName(String name) => name.startsWith('_');

  /// One-based line of [node]'s start offset.
  ///
  /// Walks [lines], accumulating character counts (including line breaks)
  /// until the node offset is passed. Returns `0` for empty source and the
  /// last line when the offset is out of range.
  int _getStartLine(ast.AstNode node, List<String> lines) {
    if (lines.isEmpty) return 0;
    int charCount = 0;
    for (var i = 0; i < lines.length; i++) {
      charCount += lines[i].length + 1;
      if (charCount > node.offset) return i + 1;
    }
    return lines.length;
  }

  /// Maps [filePath] to a `package:` URI for [packageName].
  ///
  /// Finds the last `lib/` segment and returns everything after it as the
  /// package path. When the path is inside the current project's `lib/` but
  /// the segment search failed, the project-relative path is used. Otherwise
  /// the file is outside any package library and a `file://` URI is returned.
  String _resolveToPackageUri(String filePath, String packageName) {
    if (filePath.isEmpty) return '';

    final normalizedPath = p.normalize(filePath);

    final libSep = '${p.separator}lib${p.separator}';
    final libIndex = normalizedPath.lastIndexOf(libSep);
    if (libIndex != -1) {
      final relativePath = normalizedPath.substring(libIndex + libSep.length);
      return 'package:$packageName/$relativePath';
    }


    final currentProjectLibPath = p.normalize(p.join(Directory.current.path, 'lib'));
    if (p.isWithin(currentProjectLibPath, normalizedPath)) {
      final relativePath = p.relative(normalizedPath, from: currentProjectLibPath);
      final cleanedRelativePath = relativePath.startsWith('/') ? relativePath.substring(1) : relativePath;
      return 'package:$packageName/$cleanedRelativePath';
    }

    return 'file://$normalizedPath';
  }

  /// Positional parameter names for Dart SDK built-in annotations that are
  /// never declared in package source trees.
  ///
  /// The scan never sees these; the values supplied positionally at the
  /// annotation site are mapped through this table so that consumers reading
  /// `annotation.fieldName` receive the intended runtime value.
  static const Map<String, List<String>> _builtInAnnotationPositionalParameters = {
    'Deprecated': ['message'],
  };

  /// Synthesizes a minimal declaration for a Dart SDK built-in annotation
  /// so that project scans treat it like an ordinary class.
  ///
  /// The returned class lives in `dart:core`, is synthetic, and has one field
  /// and one constructor parameter per entry in
  /// [_builtInAnnotationPositionalParameters]. That is precisely what
  /// `_resolveAnnotations` needs to map user-provided positional arguments to
  /// their declared names (e.g. `@Deprecated('msg')` resolves
  /// `message: 'msg'`).
  ClassDeclaration _synthesizeBuiltInAnnotation(String name) {
    final positionalOrder = _builtInAnnotationPositionalParameters[name] ?? const <String>[];

    final library = StandardLibraryDeclaration(
      uri: Constant.DART_CORE_LIBRARY,
      name: Constant.DART_CORE_LIBRARY,
      isPublic: true,
      isSynthetic: true,
      parentPackage: MaterialPackage(
        name: Constant.DART_CORE_LIBRARY,
        version: '0.0.0',
        isRootPackage: false,
        filePath: null,
        rootUri: null,
        dependencies: const [],
        devDependencies: const [],
        jetleafDependencies: const [],
      ),
    );

    final qualifiedName = 'dart:core.$name';
    final parentLink = _registerLink(StandardLinkDeclaration(
      name: name,
      type: Object,
      pointerType: Object,
      qualifiedName: qualifiedName,
      isPublic: true,
      isSynthetic: true,
    ));

    final fields = <FieldDeclaration>[];
    final params = <ParameterDeclaration>[];
    for (var i = 0; i < positionalOrder.length; i++) {
      fields.add(StandardFieldDeclaration(
        name: positionalOrder[i],
        type: Object,
        parentClass: parentLink,
        linkDeclaration: _registerLink(StandardLinkDeclaration(
          name: positionalOrder[i],
          type: Object,
          pointerType: Object,
          qualifiedName: positionalOrder[i],
          isPublic: true,
          isSynthetic: false,
        )),
        isPublic: true,
        isSynthetic: true,
        isFinal: true,
      ));

      params.add(StandardParameterDeclaration(
        name: positionalOrder[i],
        type: Object,
        typeDeclaration: _registerLink(StandardLinkDeclaration(
          name: 'String',
          type: Object,
          pointerType: Object,
          qualifiedName: 'String',
          isPublic: true,
          isSynthetic: false,
        )),
        isPublic: true,
        isSynthetic: true,
        index: i,
      ));
    }

    final ctors = <ConstructorDeclaration>[
      StandardConstructorDeclaration(
        name: '',
        type: Object,
        parentClass: parentLink,
        parameters: params,
        isPublic: true,
        isSynthetic: true,
        isConst: true,
      ),
    ];

    return StandardClassDeclaration(
      name: name,
      type: Object,
      isPublic: true,
      isSynthetic: true,
      library: library,
      constructors: ctors,
      fields: fields,
      methods: const [],
      superClass: null,
      interfaces: const [],
      mixins: const [],
      typeArguments: const [],
      annotations: const [],
      sourceLocation: null,
      isAbstract: false,
      isMixin: false,
      isSealed: false,
      isBase: false,
      isInterface: false,
      qualifiedName: qualifiedName,
      isFinal: false,
      isRecord: false,
      packageUri: Constant.DART_CORE_LIBRARY,
      simpleName: name,
      kind: TypeKind.classType,
    );
  }
}