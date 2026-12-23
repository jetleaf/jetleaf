import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:test/test.dart';

import '../src/models.dart';
import '../src/process_runner.dart';
import '../src/pub_ignore_shield.dart';
import '../src/publish_orchestrator.dart';
import '../src/registry_client.dart';
import 'support/fakes.dart';

void main() {
  group('PublishOrchestrator', () {
    Workspace sampleWorkspace({Map<String, String>? coreDependencies}) {
      return testWorkspace(
        [
          testPackage(
            'jetleaf_core',
            directory: 'packages/core',
            dependencies: coreDependencies ?? const {},
          ),
          testPackage(
            'jetleaf_plugin',
            version: '1.5.0',
            directory: 'packages/plugin',
            dependencies: {'jetleaf_core': '^1.0.0'},
          ),
        ],
        root: testPackage(
          'jetleaf',
          version: '2.0.0',
          dependencies: {'jetleaf_plugin': '^1.5.0'},
          isRoot: true,
        ),
      );
    }

    PublishOrchestrator build({
      required FakeProcessRunner runner,
      required FakeRegistryClient registry,
      required FakeConsole console,
      Workspace? workspace,
    }) {
      return PublishOrchestrator(
        workspaceSource: FakeWorkspaceSource(workspace ?? sampleWorkspace()),
        processRunner: runner,
        registryClient: registry,
        console: console,
        shield: const NoopPubIgnoreShield(),
      );
    }

    test(
      'dry-runs in dependency order, then publishes only unpublished packages',
      () async {
        final runner = FakeProcessRunner();
        final registry = FakeRegistryClient({
          'jetleaf_core': const PackagePublication(
            packageName: 'jetleaf_core',
            versions: ['1.0.0'],
          ),
          'jetleaf_plugin': const PackagePublication(
            packageName: 'jetleaf_plugin',
            versions: ['1.4.0'],
          ),
          'jetleaf': null,
        });
        final console = FakeConsole(answers: ['y']);

        await build(runner: runner, registry: registry, console: console).run();

        expect(runner.dryRuns.map((call) => call.workingDirectory), [
          '/workspace/packages/core',
          '/workspace/packages/plugin',
          '/workspace',
        ]);
        expect(
          runner.dryRuns.every(
            (call) => call.arguments.join(' ') == 'pub publish --dry-run',
          ),
          isTrue,
        );
        expect(
          runner.publishes.map((call) => call.workingDirectory),
          ['/workspace/packages/plugin', '/workspace'],
          reason:
              'jetleaf_core 1.0.0 is already on pub.dev and must be skipped',
        );
        expect(
          runner.publishes.every(
            (call) => call.arguments.join(' ') == 'pub publish --force',
          ),
          isTrue,
        );
        expect(registry.lookups, ['jetleaf_core', 'jetleaf_plugin', 'jetleaf']);
        expect(console.prompts, ['Run real publish? (y/N) ']);
        expect(
          console.messages.join('\n'),
          contains('already published (skip)'),
        );
      },
    );

    test('stops before publishing when any dry run fails', () async {
      final runner = FakeProcessRunner((call) {
        if (call.isDryRun &&
            call.workingDirectory == '/workspace/packages/plugin') {
          return const ProcessOutcome(exitCode: 1, stderr: 'invalid archive');
        }
        return const ProcessOutcome(exitCode: 0);
      });
      final registry = FakeRegistryClient();
      final console = FakeConsole(answers: ['y']);

      await expectLater(
        build(runner: runner, registry: registry, console: console).run(),
        throwsA(
          isA<IllegalStateException>().having(
            (error) => error.message,
            'message',
            allOf(contains('Dry run failed'), contains('invalid archive')),
          ),
        ),
      );

      expect(runner.publishes, isEmpty);
      expect(registry.lookups, isEmpty);
      expect(console.prompts, isEmpty);
    });

    test('does not publish unless the answer is yes', () async {
      final runner = FakeProcessRunner();
      final registry = FakeRegistryClient();
      final console = FakeConsole(answers: ['n']);

      await build(runner: runner, registry: registry, console: console).run();

      expect(console.prompts, hasLength(1));
      expect(runner.publishes, isEmpty);
      expect(console.messages.join('\n'), contains('Publish cancelled.'));
    });

    test('accepts yes and skips the prompt with --yes', () async {
      final runner = FakeProcessRunner();
      final registry = FakeRegistryClient();
      final console = FakeConsole(answers: ['yes']);

      await build(
        runner: runner,
        registry: registry,
        console: console,
      ).run(assumeYes: true);

      expect(console.prompts, isEmpty);
      expect(runner.publishes, hasLength(3));
    });

    test('--dry-run stops after the summary', () async {
      final runner = FakeProcessRunner();
      final registry = FakeRegistryClient();
      final console = FakeConsole(answers: ['y']);

      await build(
        runner: runner,
        registry: registry,
        console: console,
      ).run(dryRun: true);

      expect(registry.lookups, hasLength(3));
      expect(console.prompts, isEmpty);
      expect(runner.publishes, isEmpty);
      expect(console.messages.join('\n'), contains('--dry-run'));
    });

    test(
      'rejects an unpinned Jetleaf dependency before running anything',
      () async {
        final runner = FakeProcessRunner();
        final registry = FakeRegistryClient();
        final console = FakeConsole();

        await expectLater(
          build(
            runner: runner,
            registry: registry,
            console: console,
            workspace: sampleWorkspace(
              coreDependencies: {'jetleaf_plugin': 'any'},
            ),
          ).run(),
          throwsA(
            isA<IllegalStateException>().having(
              (error) => error.message,
              'message',
              allOf(
                contains('Unpinned Jetleaf dependencies'),
                contains('jetleaf_plugin: any'),
              ),
            ),
          ),
        );

        expect(runner.calls, isEmpty);
        expect(registry.lookups, isEmpty);
      },
    );

    test(
      'stops on the first real publish failure and reports what was published',
      () async {
        final runner = FakeProcessRunner((call) {
          if (call.isPublish &&
              call.workingDirectory == '/workspace/packages/plugin') {
            return const ProcessOutcome(
              exitCode: 1,
              stderr: 'authentication failed',
            );
          }
          return const ProcessOutcome(exitCode: 0);
        });
        final registry = FakeRegistryClient();
        final console = FakeConsole();

        await expectLater(
          build(
            runner: runner,
            registry: registry,
            console: console,
          ).run(assumeYes: true),
          throwsA(
            isA<IllegalStateException>().having(
              (error) => error.message,
              'message',
              allOf(
                contains('authentication failed'),
                contains('jetleaf_core 1.0.0'),
              ),
            ),
          ),
        );

        expect(runner.publishes.map((call) => call.workingDirectory), [
          '/workspace/packages/core',
          '/workspace/packages/plugin',
        ], reason: 'the root package must not be attempted after the failure');
      },
    );

    test('reports workspace members that are not publishable', () async {
      final workspace = testWorkspace([
        testPackage('jetleaf_core', directory: 'packages/core'),
        testPackage(
          'sample_app',
          directory: 'sample_projects/app',
          publishable: false,
        ),
      ]);
      final console = FakeConsole();

      await build(
        runner: FakeProcessRunner(),
        registry: FakeRegistryClient(),
        console: console,
        workspace: workspace,
      ).run(dryRun: true);

      expect(
        console.messages.join('\n'),
        contains('Skipping 1 package(s) with publish_to: none: sample_app'),
      );
    });

    test('reports when every version is already published', () async {
      final runner = FakeProcessRunner();
      final registry = FakeRegistryClient({
        'jetleaf_core': const PackagePublication(
          packageName: 'jetleaf_core',
          versions: ['1.0.0'],
        ),
        'jetleaf_plugin': const PackagePublication(
          packageName: 'jetleaf_plugin',
          versions: ['1.5.0'],
        ),
        'jetleaf': const PackagePublication(
          packageName: 'jetleaf',
          versions: ['2.0.0'],
        ),
      });
      final console = FakeConsole(answers: ['y']);

      await build(runner: runner, registry: registry, console: console).run();

      expect(console.prompts, isEmpty);
      expect(runner.publishes, isEmpty);
      expect(console.messages.join('\n'), contains('Nothing to publish'));
    });
  });
}
