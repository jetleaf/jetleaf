import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:jetleaf_plugin/jetleaf_plugin.dart';
import 'package:path/path.dart' as p;

import '../contract/repository_contract_model.dart';
import '../contract/repository_diagnostic.dart';
import '../contract/resolver/default_repository_contract_resolver.dart';
import '../contract/resolver/repository_contract_resolver.dart';
import '../emitter/default_repository_source_emitter.dart';
import '../emitter/repository_source_emitter.dart';
import '../manifest/json_repository_manifest_writer.dart';
import '../manifest/repository_manifest_writer.dart';
import '../scanner/default_repository_source_scanner.dart';
import '../scanner/repository_source_scanner.dart';
import '../validator/analyzer_entity_metadata_factory.dart';
import '../validator/default_repository_method_validator.dart';
import '../validator/parse_repository_source_validator.dart';
import '../validator/repository_method_validator.dart';
import '../validator/repository_source_validator.dart';
import 'package:jetleaf_core/lang.dart' hide ClassDeclaration;

/// {@template jetleaf_data_aot_data_proxy_writer}
/// AOT writer that emits concrete implementations for abstract repository
/// contracts.
///
/// ### Responsibilities
/// - Resolves every abstract class under the project `lib/` with the analyzer.
/// - Keeps declarations that inherit a Jetleaf repository root.
/// - Emits one concrete implementation per contract into
///   `lib/_jetleaf/proxies/data/`.
/// - Validates the generated source after writing it, deleting invalid files.
/// - Records every artifact in the repository manifest.
///
/// ### Why no pod registry change is required
/// The generated class is concrete and carries a normalized
/// `@Repository('<podName>')` annotation. After the build rediscovers files,
/// the existing pod registry writer registers it like any hand-written
/// repository. The abstract contract itself stays non-instantiable.
///
/// ### Replaceable collaborators
/// Resolution, source emission and manifest persistence are injected through
/// [resolver], [emitter] and [manifestWriter]. A project can provide its own
/// implementation (for example a different generated class shape or a YAML
/// manifest) without changing this writer.
///
/// ### Generated layout
/// ```text
/// lib/_jetleaf/proxies/data/
/// └── user_repository_user_repository.proxy.dart
///
/// .jetleaf/proxy/
/// └── repository_manifest.json
/// ```
/// {@endtemplate}
final class AotDataProxyWriter extends AotSubRegistrarWriter {
  /// Resolves a declaration into a repository contract model.
  final RepositoryContractResolver resolver;

  /// Emits the concrete implementation source.
  final RepositorySourceEmitter emitter;

  /// Persists the manifest of generated artifacts.
  final RepositoryManifestWriter manifestWriter;

  /// Discovers the source files to analyze.
  final RepositorySourceScanner scanner;

  /// Validates generated source before it is kept.
  ///
  /// Defaults to syntax validation. The build pipeline supplies
  /// [AnalysisContextRepositorySourceValidator] so type errors are caught too.
  final RepositorySourceValidator validator;

  /// Validates derived query methods before source is emitted.
  final RepositoryMethodValidator methodValidator;

  /// {@macro jetleaf_data_aot_data_proxy_writer}
  ///
  /// All collaborators default to the framework implementations; supply your
  /// own to replace resolution, emission, manifest persistence, source
  /// discovery, method validation or generated-source validation.
  const AotDataProxyWriter({
    this.resolver = const DefaultRepositoryContractResolver(),
    this.emitter = const DefaultRepositorySourceEmitter(),
    this.manifestWriter = const JsonRepositoryManifestWriter(),
    this.scanner = const DefaultRepositorySourceScanner(),
    this.validator = const ParseRepositorySourceValidator(),
    this.methodValidator = const DefaultRepositoryMethodValidator(),
  });

  /// Generates repository implementations for [projectRoot].
  ///
  /// Every Dart file under `lib/` is analyzed except the generated
  /// `_jetleaf` tree, `.g.dart` files and `.freezed.dart` files. A file is
  /// written only when the contract resolves completely and the emitter
  /// produces valid source. After writing, [validator] checks every generated
  /// file; files with errors are deleted and excluded from the manifest, and
  /// their diagnostics are forwarded to [log].
  ///
  /// [packageName] is used to build the `package:` URI of each generated file.
  /// [roots] identifies the repository contracts to recognize; it defaults to
  /// the roots shipped by `jetleaf_data`.
  ///
  /// Returns the number of implementation files written.
  Future<int> emitProjectDataProxies({
    required Directory projectRoot,
    required String packageName,
    required void Function(String) log,
    List<ContractRoot> roots = RepositoryContractRoots.ALL,
    ArtifactSink? artifacts,
    DiagnosticSink? diagnostics,
    AnalyzerService? analyzer,
    PackageGraphService? packages,
    String artifactOwner = 'jetleaf.data.repository',
  }) async {
    final root = projectRoot.absolute;
    final libDir = Directory(p.join(root.path, 'lib'));
    if (!await libDir.exists()) return 0;

    final outputDir = Directory(
      p.join(
        libDir.path,
        Constant.JETLEAF_GENERATED_DIR_NAME,
        Constant.PROXIES_JETLEAF_GENERATED_DIR_NAME,
        Constant.DATA_PROXY_DIR_NAME,
      ),
    );
    if (await outputDir.exists()) {
      await outputDir.delete(recursive: true);
    }
    await outputDir.create(recursive: true);

    final collection = analyzer == null
      ? AnalysisContextCollection(includedPaths: [root.path])
      : null;
    final manifestArtifacts = <RepositoryManifestArtifact>[];
    final candidates = <({String path, RepositoryManifestArtifact artifact})>[];
    final pending = <({String relativePath, RepositoryContractModel model})>[];
    final elementsByName = <String, ClassElement>{};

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

          final elementName = element.name;
          if (elementName != null) {
            elementsByName.putIfAbsent(elementName, () => element);
          }

          if (!element.isAbstract) continue;

          // Generic contracts are reusable bases, not pods: a pod needs
          // concrete entity and identifier types. Concrete subinterfaces are
          // resolved separately through allSupertypes, so skipping here keeps
          // base interfaces silent instead of reporting unresolved generics.
          if (element.typeParameters.isNotEmpty) continue;

          // Repository generation is scoped to the project being built. The
          // workspace scan also yields dependency packages (including
          // jetleaf_data's own generic contracts); generating for them would
          // write proxies for other packages and report irrelevant errors.
          final libraryUri = element.library.uri;
          final isProjectLibrary = packages != null
            ? packages.resolvePackageName(filePath) == packageName
            : libraryUri.toString().startsWith('${Constant.PACKAGE_URI_PREFIX}$packageName/')
              || (libraryUri.isScheme('file') && p.isWithin(root.path, libraryUri.toFilePath()));
          if (!isProjectLibrary) continue;

          // A repository root is infrastructure, not an application
          // repository; never generate an implementation for it.
          if (roots.any((contractRoot) => contractRoot.matches(element))) continue;

          final resolution = resolver.resolve(
            element,
            typeSystem: result.typeSystem,
            roots: roots,
            location: SourceLocation.fromNode(
              node: declaration,
              lineInfo: result.lineInfo,
              uri: relativePath.split(p.separator).join('/'),
            ),
          );

          if (!resolution.isValid) {
            _logDiagnostics(
              resolution.diagnostics,
              log,
              diagnostics,
              skipUnrelated: true,
            );
            continue;
          }

          pending.add((
            relativePath: relativePath,
            model: resolution.model!,
          ));
        }
      }
      final metadataFactory = AnalyzerEntityMetadataFactory(elementsByName);
      for (final entry in pending) {
        final model = entry.model;

        // Validate derived queries against the entity model before emitting
        // anything. Unknown entities are skipped conservatively.
        final entityMetadata = metadataFactory.tryResolve(model.entityType.name);
        if (entityMetadata != null) {
          final validations = methodValidator.validate(
            model: model,
            entityMetadata: entityMetadata,
            metadataResolver: metadataFactory.resolve,
          );
          final methodDiagnostics = <RepositoryDiagnostic>[
            for (final validation in validations) ...validation.diagnostics,
          ];
          if (methodDiagnostics.isNotEmpty) {
            for (final diagnostic in methodDiagnostics) {
              _report(diagnostic, log, diagnostics);
            }
            continue;
          }
        }

        final relativePath = entry.relativePath;
        final base = relativePath.substring(
          0,
          relativePath.length - Constant.DART_FILE_EXTENSION.length,
        );
        final proxyRelative = p.join(
          Constant.JETLEAF_GENERATED_DIR_NAME,
          Constant.PROXIES_JETLEAF_GENERATED_DIR_NAME,
          Constant.DATA_PROXY_DIR_NAME,
          '${base}_${_toSnakeCase(model.contract.name)}'
          '${Constant.PROXY_FILE_EXTENSION}',
        );
        final proxyPath = p.join(libDir.path, proxyRelative);
        final proxyUriPath = p.split(proxyRelative).join('/');
        final implementationLibraryUri = '${Constant.PACKAGE_URI_PREFIX}$packageName/$proxyUriPath';

        final emission = emitter.emit(
          model: model,
          implementationLibraryUri: implementationLibraryUri,
        );

        if (!emission.isValid) {
          _logDiagnostics(emission.diagnostics, log, diagnostics);
          continue;
        }

        if (artifacts != null) {
          await artifacts.write(
            relativePath: p.relative(proxyPath, from: root.path),
            content: emission.source!,
            owner: artifactOwner,
          );
        } else {
          final proxyFile = File(proxyPath);
          await proxyFile.parent.create(recursive: true);
          await proxyFile.writeAsString(emission.source!);
        }

        candidates.add((
          path: proxyPath,
          artifact: RepositoryManifestArtifact(
            source: relativePath.split(p.separator).join('/'),
            contract: model.contract.toString(),
            implementation: emission.implementationClassName,
            output: proxyUriPath,
            podName: model.podName,
          ),
        ));
      }
    } finally {
      collection?.dispose();
    }

    // Validate after writing: resolved validation needs the file on disk.
    // Files with errors are deleted and excluded from the manifest, so a
    // build never keeps code it cannot vouch for.
    final validations = await validator.validate(
      projectRoot: root,
      sourcePaths: [for (final candidate in candidates) candidate.path],
    );
    final invalidPaths = <String>{};
    for (final validation in validations) {
      if (validation.hasErrors) {
        invalidPaths.add(validation.sourcePath);
      }
      for (final diagnostic in validation.diagnostics) {
        _report(diagnostic, log, diagnostics);
      }
    }

    for (final candidate in candidates) {
      if (invalidPaths.contains(candidate.path)) {
        final file = File(candidate.path);
        if (await file.exists()) {
          await file.delete();
        }
      } else {
        manifestArtifacts.add(candidate.artifact);
      }
    }
    final written = manifestArtifacts.length;

    await manifestWriter.write(
      outputDirectory: JetleafPaths.proxyDir(root),
      artifacts: manifestArtifacts,
    );

    return written;
  }

  /// Forwards error diagnostics to [log].
  ///
  /// When [skipUnrelated] is true, `JDR001` diagnostics are omitted: the
  /// writer scans every abstract class, and most are unrelated infrastructure
  /// rather than attempted repository contracts.
  void _logDiagnostics(
    List<RepositoryDiagnostic> diagnostics,
    void Function(String) log,
    DiagnosticSink? sink, {
    bool skipUnrelated = false,
  }) {
    for (final diagnostic in diagnostics) {
      if (skipUnrelated && diagnostic.code == RepositoryDiagnosticCodes.NOT_A_REPOSITORY_CONTRACT) {
        continue;
      }
      _report(diagnostic, log, sink);
    }
  }

  /// Forwards [diagnostic] to [log] and, when a [sink] is available, to the
  /// build's diagnostic channel.
  ///
  /// The stable `JDR` code is preserved, notes are appended to the message and
  /// the source location is translated to the plugin SPI's location type.
  void _report(RepositoryDiagnostic diagnostic, void Function(String) log, DiagnosticSink? sink) {
    log('  data-proxy: ${diagnostic.format()}');
    if (sink == null) return;

    final message = diagnostic.notes.isEmpty
      ? diagnostic.message
      : '${diagnostic.message}\n'
          '${diagnostic.notes.map((note) => '  note: $note').join('\n')}';
    final source = diagnostic.location;
    final location = source == null
      ? null
      : PluginSourceLocation(
          uri: source.uri,
          offset: source.offset,
          length: source.length,
          line: source.line,
          column: source.column,
        );

    switch (diagnostic.severity) {
      case RepositoryDiagnosticSeverity.error:
        sink.reportError(diagnostic.code, message, location: location);
      case RepositoryDiagnosticSeverity.warning:
        sink.reportWarning(diagnostic.code, message, location: location);
    }
  }

  /// Converts [input] from PascalCase/camelCase to snake_case.
  ///
  /// Used for generated file names, for example
  /// `UserRepository` -> `user_repository`.
  static String _toSnakeCase(String input) {
    final buffer = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final character = input[i];
      if (character.toUpperCase() == character && character.toLowerCase() != character) {
        if (i > 0) buffer.write('_');
        buffer.write(character.toLowerCase());
      } else {
        buffer.write(character);
      }
    }
    return buffer.toString();
  }
}