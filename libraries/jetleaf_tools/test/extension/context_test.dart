import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/logging.dart';
import 'package:jetleaf_tools/jetleaf_tools.dart';
import 'package:test/test.dart';

import './support/extension_test_support.dart';

void main() {
  group('PluginContextBuilder', () {
    test('rejects a context without collaborators', () {
      expect(
        () => PluginContextBuilder().build(),
        throwsA(isA<PluginException>()),
      );
    });

    test('derives isForTests from the mode', () {
      final production = createTestContext();
      final tests = createTestContext(mode: PluginMode.test);

      expect(production.isForTests(), isFalse);
      expect(tests.isForTests(), isTrue);
      expect(tests.resolveMode(), PluginMode.test);
    });

    test('exposes the configured services', () {
      final context = createTestContext();

      expect(context.readApiVersion(), PluginApiVersion.CURRENT);
      expect(context.resolvePackageName(), 'test_app');
      expect(context.readArguments(), isEmpty);
      expect(context.readPackages().readPackageNames(), isEmpty);
    });

    test('returns every configured capability', () {
      final root = Directory.systemTemp.createTempSync('build_context_test_');
      try {
        final logger = LogFactory.getLog('context-test');
        final files = DiscoveredFiles();
        final components = <ClassDeclaration>[];
        final analyzer = StubAnalyzerService();
        final packages = DefaultPackageGraphService(packageRoots: const {});
        final artifacts = InMemoryArtifactSink();
        final diagnostics = CollectingDiagnosticSink();
        final reachability = ReachabilityResult(
          reachablePaths: const {},
          roots: const [],
          unresolvedImports: const [],
          prunedPaths: const [],
        );

        final context = PluginContextBuilder()
            .setProjectRoot(root)
            .setPackageName('demo_app')
            .setMode(PluginMode.proxy)
            .setArguments(const ['--test'])
            .setLogger(logger)
            .setFiles(files)
            .setComponents(components)
            .setAnalyzer(analyzer)
            .setPackages(packages)
            .setArtifacts(artifacts)
            .setDiagnostics(diagnostics)
            .setReachability(reachability)
            .build();

        expect(context.resolveProjectRoot().path, root.path);
        expect(context.resolvePackageName(), 'demo_app');
        expect(context.resolveMode(), PluginMode.proxy);
        expect(context.isForTests(), isFalse);
        expect(context.readArguments(), ['--test']);
        expect(identical(context.readLogger(), logger), isTrue);
        expect(identical(context.readFiles(), files), isTrue);
        expect(identical(context.readComponents(), components), isTrue);
        expect(identical(context.readAnalyzer(), analyzer), isTrue);
        expect(identical(context.readPackages(), packages), isTrue);
        expect(identical(context.obtainArtifacts(), artifacts), isTrue);
        expect(identical(context.obtainDiagnostics(), diagnostics), isTrue);
        expect(identical(context.readReachability(), reachability), isTrue);
      } finally {
        root.deleteSync(recursive: true);
      }
    });

    test('readReachability is null when not configured', () {
      expect(createTestContext().readReachability(), isNull);
    });
  });
}