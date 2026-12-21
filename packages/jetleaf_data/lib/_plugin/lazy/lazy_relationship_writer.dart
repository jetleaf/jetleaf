// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:jetleaf_core/lang.dart' hide ClassDeclaration;
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:path/path.dart' as p;

import '../scanner/default_repository_source_scanner.dart';
import '../scanner/repository_source_scanner.dart';
import './lazy_manifest_writer.dart';
import './lazy_relationship.dart';
import './lazy_relationship_emitter.dart';

/// {@template jetleaf_data_lazy_relationship_writer}
/// Scans `@Entity` classes for `@Lazy()` relationship fields and writes the
/// generated extensions that expose a cached `LazyReference` and an explicit
/// asynchronous accessor for each one.
///
/// ### Responsibilities
/// - Resolve project sources with the analyzer, exactly like the repository
///   proxy writer.
/// - Keep only `@Entity` classes that declare at least one `@Lazy()` field.
/// - Derive the foreign key (to-one) or inverse property and owner id
///   (to-many) from annotation hints, sibling fields and identifier fields.
/// - Emit one deterministic file per entity under
///   `lib/_jetleaf/proxies/data/lazy/`.
/// - Record every generated file in `.jetleaf/proxy/lazy_manifest.json`.
///
/// ### Opt-in
/// Nothing is generated unless a field carries `@Lazy()`. Relationships
/// without it keep their current behavior.
///
/// ### Why this shape
/// Dart property access is synchronous and database I/O is asynchronous, so a
/// transparent proxy would have to block. The generated accessors are
/// explicit `Future`s instead, and the reference caches the result.
///
/// ### See Also
/// - `LazyRelationshipEmitter`
/// - `LazyManifestWriter`
/// {@endtemplate}
final class LazyRelationshipWriter {
  /// Directory, relative to `lib/_jetleaf/proxies/data`, that holds generated
  /// lazy extensions.
  static const String OUTPUT_DIRECTORY = 'lazy';

  /// Default owner id recorded on generated artifacts.
  static const String DEFAULT_ARTIFACT_OWNER = 'jetleaf.data.lazy';

  /// Collection type names treated as to-many relationships.
  static const Set<String> COLLECTION_TYPE_NAMES = {
    'List',
    'Set',
    'Iterable',
    'Collection',
  };

  /// Relationship annotation names recognised by the scanner.
  static const Set<String> RELATIONSHIP_ANNOTATION_NAMES = {
    'OneToOne',
    'OneToMany',
    'ManyToOne',
    'ManyToMany',
  };

  /// Discovers the source files to analyze.
  final RepositorySourceScanner scanner;

  /// Emits the generated extension source.
  final LazyRelationshipEmitter emitter;

  /// Persists the manifest of generated artifacts.
  final LazyManifestWriter manifestWriter;

  /// {@macro jetleaf_data_lazy_relationship_writer}
  const LazyRelationshipWriter({
    this.scanner = const DefaultRepositorySourceScanner(),
    this.emitter = const LazyRelationshipEmitter(),
    this.manifestWriter = const JsonLazyManifestWriter(),
  });

  /// Generates lazy relationship extensions for [projectRoot].
  ///
  /// Every Dart file under `lib/` is analyzed except generated output. A file
  /// is written only for an `@Entity` class that has at least one resolvable
  /// `@Lazy()` relationship field.
  ///
  /// [packageName] is used to build `package:` imports for generated code.
  /// Returns the number of generated files.
  Future<int> emitProjectLazyAccessors({
    required Directory projectRoot,
    required String packageName,
    required void Function(String) log,
    ArtifactSink? artifacts,
    DiagnosticSink? diagnostics,
    AnalyzerService? analyzer,
    PackageGraphService? packages,
    String artifactOwner = DEFAULT_ARTIFACT_OWNER,
  }) async {
    final root = projectRoot.absolute;
    final libDir = Directory(p.join(root.path, 'lib'));
    if (!await libDir.exists()) return 0;

    final generatedRelativeDir = p.join(
      Constant.JETLEAF_GENERATED_DIR_NAME,
      Constant.PROXIES_JETLEAF_GENERATED_DIR_NAME,
      Constant.DATA_PROXY_DIR_NAME,
      OUTPUT_DIRECTORY,
    );
    final outputDir = Directory(p.join(libDir.path, generatedRelativeDir));

    // The directory is exclusively owned by this generator. Clearing it keeps
    // stale extensions from surviving a rename or a removed @Lazy() marker.
    if (await outputDir.exists()) {
      await outputDir.delete(recursive: true);
    }

    final collection = analyzer == null
        ? AnalysisContextCollection(includedPaths: [root.path])
        : null;
    final entities = <LazyEntityModel>[];

    try {
      final files = await scanner.scan(libDir);
      for (final filePath in files) {
        final result = analyzer != null
          ? await analyzer.withResolvedUnit(filePath, (unit) async => unit)
          : await collection!
            .contextFor(filePath)
            .currentSession
            .getResolvedUnit(filePath);
        if (result is! ResolvedUnitResult) continue;

        final relativePath = p.relative(filePath, from: libDir.path);
        for (final declaration in result.unit.declarations.whereType<ClassDeclaration>()) {
          final element = declaration.declaredFragment?.element;
          if (element == null) continue;
          if (_annotationValue(element.metadata.annotations, 'Entity') == null) {
            continue;
          }

          final libraryUri = element.library.uri;
          final isProjectLibrary = packages != null
            ? packages.resolvePackageName(filePath) == packageName
            : libraryUri.toString().startsWith('${Constant.PACKAGE_URI_PREFIX}$packageName/')
              || (libraryUri.isScheme('file') && p.isWithin(root.path, libraryUri.toFilePath()));
          if (!isProjectLibrary) continue;

          final model = _buildEntity(
            element,
            relativePath: relativePath,
            packageName: packageName,
            libDir: libDir,
            log: log,
            diagnostics: diagnostics,
          );
          if (model != null) entities.add(model);
        }
      }
    } finally {
      collection?.dispose();
    }

    // Deterministic order independent of filesystem iteration.
    entities.sort((a, b) => a.fileName.compareTo(b.fileName));

    final manifest = <LazyManifestArtifact>[];
    for (final entity in entities) {
      final source = emitter.emit(entity);
      final parsed = parseString(content: source, throwIfDiagnostics: false);
      if (parsed.errors.isNotEmpty) {
        _report(
          'JDL201',
          'Generated lazy extension for ${entity.className} is not valid Dart: ${parsed.errors.first.message}',
          log,
          diagnostics,
          isError: true,
        );
        continue;
      }

      final relativeOutput = p.join(generatedRelativeDir, entity.fileName);
      final outputPath = p.join(libDir.path, relativeOutput);

      if (artifacts != null) {
        await artifacts.write(
          relativePath: p.relative(outputPath, from: root.path),
          content: source,
          owner: artifactOwner,
        );
      } else {
        final file = File(outputPath);
        await file.parent.create(recursive: true);
        await file.writeAsString(source);
      }

      manifest.add(
        LazyManifestArtifact(
          source: p.posix.join('lib', relativePathOf(entity.sourcePath)),
          entity: entity.className,
          extension: entity.extensionName,
          output: p.posix.joinAll(relativeOutput.split(p.separator)),
          properties: [
            for (final relationship in entity.relationships)
              relationship.property,
          ],
        ),
      );
    }

    await manifestWriter.write(
      outputDirectory: JetleafPaths.proxyDir(root),
      artifacts: manifest,
    );

    return manifest.length;
  }

  /// Normalizes a path that is already relative to `lib/`.
  static String relativePathOf(String path) => path.split(p.separator).join('/');

  LazyEntityModel? _buildEntity(
    ClassElement element, {
    required String relativePath,
    required String packageName,
    required Directory libDir,
    required void Function(String) log,
    required DiagnosticSink? diagnostics,
  }) {
    final ownerId = _findIdFieldName(element);
    final relationships = <LazyRelationship>[];

    for (final field in element.fields) {
      if (field.isStatic || !field.isPublic) continue;
      final lazy = _lazyMarker(field.metadata.annotations);
      if (lazy == null) continue;

      final property = field.name;
      if (property == null) continue;

      final relationship = _resolveRelationship(
        element,
        field,
        lazy,
        ownerId: ownerId,
        packageName: packageName,
        libDir: libDir,
      );

      if (relationship == null) {
        _report(
          'JDL101',
          'Skipped @Lazy() field "$property" on ${element.name}: '
            'the target, foreign key or inverse property could not be derived. '
            'Declare @Lazy(foreignKey: ...) or @Lazy(mappedBy: ...).',
          log,
          diagnostics,
        );
        continue;
      }

      relationships.add(relationship);
    }

    if (relationships.isEmpty) return null;

    final ownerImport = _importForElement(element, packageName, libDir);
    if (ownerImport == null) {
      _report(
        'JDL102',
        'Skipped @Lazy() generation for ${element.name}: its library URI cannot be imported from generated code.',
        log,
        diagnostics,
      );
      return null;
    }

    return LazyEntityModel(
      className: element.name ?? 'Entity',
      sourcePath: relativePath,
      ownerImport: ownerImport,
      relationships: relationships,
    );
  }

  LazyRelationship? _resolveRelationship(
    ClassElement owner,
    FieldElement field,
    DartObject lazy, {
    required String? ownerId,
    required String packageName,
    required Directory libDir,
  }) {
    final property = field.name;
    if (property == null) return null;

    final declaredType = field.type;
    final relationshipAnnotation = _relationshipAnnotation(
      field.metadata.annotations,
    );
    final relationshipKind = relationshipAnnotation?.type?.element?.name;

    final bool toMany;
    final DartType targetType;
    if (declaredType is InterfaceType &&
        COLLECTION_TYPE_NAMES.contains(declaredType.element.name)) {
      toMany = true;
      if (declaredType.typeArguments.isEmpty) return null;
      targetType = declaredType.typeArguments.first;
    } else {
      toMany = false;
      targetType = declaredType;
    }

    // The batched-query strategy only covers a child foreign key. A
    // many-to-many join table has no single inverse property to query.
    if (toMany && relationshipKind == 'ManyToMany') return null;

    final target = targetType is InterfaceType ? targetType.element : null;
    final targetName = target?.name;
    if (target == null || targetName == null) return null;

    final targetImport = _importForElement(target, packageName, libDir);
    if (targetImport == null) return null;

    if (toMany) {
      var mappedBy = lazy.getField('mappedBy')?.toStringValue();
      if (mappedBy == null || mappedBy.isEmpty) {
        mappedBy = relationshipAnnotation?.getField('mappedBy')?.toStringValue();
      }
      if (mappedBy == null || mappedBy.isEmpty) {
        mappedBy = _inversePropertyName(target, owner);
      }
      if (mappedBy == null || mappedBy.isEmpty) return null;
      if (ownerId == null) return null;

      return LazyRelationship(
        property: property,
        targetType: targetName,
        targetImport: targetImport,
        cardinality: LazyRelationshipCardinality.toMany,
        ownerIdExpression: 'this.$ownerId',
        mappedBy: mappedBy,
      );
    }

    final targetNullable =
        declaredType.nullabilitySuffix == NullabilitySuffix.question;
    String? foreignKey;

    final explicitForeignKey = lazy.getField('foreignKey')?.toStringValue();
    if (explicitForeignKey != null && explicitForeignKey.isNotEmpty) {
      foreignKey = 'this.$explicitForeignKey';
    } else {
      final sibling = '${property}Id';
      final hasSibling = owner.fields.any(
        (candidate) => candidate.name == sibling && !candidate.isStatic,
      );
      if (hasSibling) {
        foreignKey = 'this.$sibling';
      } else {
        // Inverse to-one sides store the foreign key on the target; loading
        // the target by its own id would be wrong. Require an explicit hint.
        final inverse = relationshipAnnotation?.getField('mappedBy')?.toStringValue();
        if (inverse != null && inverse.isNotEmpty) return null;

        final targetId = _findIdFieldName(target);
        if (targetId != null) {
          foreignKey = targetNullable
            ? 'this.$property?.$targetId'
            : 'this.$property.$targetId';
        }
      }
    }

    if (foreignKey == null) return null;

    return LazyRelationship(
      property: property,
      targetType: targetName,
      targetImport: targetImport,
      cardinality: LazyRelationshipCardinality.toOne,
      targetNullable: targetNullable,
      foreignKeyExpression: foreignKey,
    );
  }

  /// Finds the inverse property on [target] that points back at [owner].
  String? _inversePropertyName(InterfaceElement target, ClassElement owner) {
    final ownerName = owner.name;
    if (ownerName == null) return null;

    for (final field in target.fields) {
      if (field.isStatic) continue;
      final type = field.type;
      if (type is InterfaceType && type.element.name == ownerName) {
        return field.name;
      }
    }
    return null;
  }

  /// Returns the relationship annotation value on [annotations], if any.
  DartObject? _relationshipAnnotation(List<ElementAnnotation> annotations) {
    for (final annotation in annotations) {
      final value = annotation.computeConstantValue();
      final name = value?.type?.element?.name;
      if (name != null && RELATIONSHIP_ANNOTATION_NAMES.contains(name)) {
        return value;
      }
    }
    return null;
  }

  /// Returns the identifier field name declared by [element] or a supertype.
  String? _findIdFieldName(InterfaceElement element) {
    InterfaceElement? current = element;
    while (current != null) {
      for (final field in current.fields) {
        if (field.isStatic) continue;
        final name = field.name;
        if (name == null) continue;
        if (_annotationValue(field.metadata.annotations, 'Id') != null) {
          return name;
        }
      }
      current = current.supertype?.element;
    }
    return null;
  }

  /// Returns the data `@Lazy()` marker on [annotations], if present.
  ///
  /// `jetleaf_core` also declares a `Lazy` annotation (for pod scope), so the
  /// name alone is not enough: the marker must come from `jetleaf_data` or
  /// expose the relationship hints (`foreignKey` / `mappedBy`).
  DartObject? _lazyMarker(List<ElementAnnotation> annotations) {
    for (final annotation in annotations) {
      final value = annotation.computeConstantValue();
      final element = value?.type?.element;
      if (element == null || element.name != 'Lazy') continue;

      if (element is InterfaceElement && element.fields.any((field) => field.name == 'foreignKey' || field.name == 'mappedBy')) {
        return value;
      }

      final uri = element.library?.uri.toString() ?? '';
      if (uri.contains('jetleaf_data')) return value;
    }
    return null;
  }

  /// Returns the constant value of the annotation named [name], if present.
  DartObject? _annotationValue(List<ElementAnnotation> annotations, String name) {
    for (final annotation in annotations) {
      final value = annotation.computeConstantValue();
      if (value?.type?.element?.name == name) return value;
    }
    return null;
  }

  /// Builds the import URI that makes [element] visible in generated code.
  String? _importForElement(Element element, String packageName, Directory libDir) {
    final uri = element.library?.uri;
    if (uri == null) return null;
    if (uri.isScheme('dart')) return null;
    if (uri.isScheme('package')) return uri.toString();
    if (uri.isScheme('file')) {
      final path = uri.toFilePath();
      if (p.isWithin(libDir.path, path)) {
        final relative = p
          .relative(path, from: libDir.path)
          .split(p.separator)
          .join('/');
        return '${Constant.PACKAGE_URI_PREFIX}$packageName/$relative';
      }
    }
    return null;
  }

  void _report(
    String code,
    String message,
    void Function(String) log,
    DiagnosticSink? sink, {
    bool isError = false,
  }) {
    log('  data-lazy: $code $message');
    if (sink == null) return;
    if (isError) {
      sink.reportError(code, message);
    } else {
      sink.reportWarning(code, message);
    }
  }
}
