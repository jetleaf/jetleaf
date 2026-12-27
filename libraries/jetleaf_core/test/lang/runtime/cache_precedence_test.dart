import 'dart:io';

import 'package:test/test.dart';

void main() {
  group('Runtime cache precedence', () {
    test('ignores process-directory cache when workspace does not contain script', () async {
      final temp = await Directory.systemTemp.createTemp('jl_cache_prec_');
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });

      final cwdRepo = Directory('${temp.path}/cwd_repo');
      final scriptPkg = Directory('${temp.path}/outside_app');
      await cwdRepo.create(recursive: true);
      await scriptPkg.create(recursive: true);

      final packageConfig = await _findPackageConfig();

      // CWD has a cache, but the script lives outside this workspace.
      await _writeCache(
        packageConfig: packageConfig,
        workspaceRoot: cwdRepo,
        packageName: 'cwd_cache',
        qualifiedName: 'package:cwd_cache/probe.dart.CachePrecedenceProbe',
      );

      final probe = File('${scriptPkg.path}/probe.dart');
      await probe.writeAsString(_probeScript);

      final result = await Process.run(
        Platform.resolvedExecutable,
        ['run', '--packages=$packageConfig', probe.path],
        workingDirectory: cwdRepo.path,
      ).timeout(const Duration(seconds: 60));

      final stdoutText = result.stdout as String;
      final stderrText = result.stderr as String;
      final combined = '$stdoutText\n$stderrText';

      // The unrelated CWD cache must not be used.
      expect(
        combined,
        isNot(contains('package:cwd_cache/probe.dart.CachePrecedenceProbe')),
      );
      expect(result.exitCode, 0, reason: 'stdout:\n$stdoutText\nstderr:\n$stderrText');
      // Runtime may synthesize a declaration when no cache is used; that is
      // acceptable. The important part is that the unrelated CWD cache did not win.
      expect(stdoutText.trim(), isNot('package:cwd_cache/probe.dart.CachePrecedenceProbe'));
    });

    test('prefers script package cache over unrelated process-directory cache', () async {
      final temp = await Directory.systemTemp.createTemp('jl_cache_prec_');
      addTearDown(() async {
        if (await temp.exists()) {
          await temp.delete(recursive: true);
        }
      });

      final cwdRepo = Directory('${temp.path}/cwd_repo');
      final scriptPkg = Directory('${temp.path}/outside_app');
      await cwdRepo.create(recursive: true);
      await scriptPkg.create(recursive: true);

      final packageConfig = await _findPackageConfig();

      await _writeCache(
        packageConfig: packageConfig,
        workspaceRoot: cwdRepo,
        packageName: 'cwd_cache',
        qualifiedName: 'package:cwd_cache/probe.dart.CachePrecedenceProbe',
      );
      await _writeCache(
        packageConfig: packageConfig,
        workspaceRoot: scriptPkg,
        packageName: 'script_cache',
        qualifiedName: 'package:script_cache/probe.dart.CachePrecedenceProbe',
      );

      final probe = File('${scriptPkg.path}/probe.dart');
      await probe.writeAsString(_probeScript);

      final result = await Process.run(
        Platform.resolvedExecutable,
        ['run', '--packages=$packageConfig', probe.path],
        workingDirectory: cwdRepo.path,
      ).timeout(const Duration(seconds: 60));

      expect(
        result.exitCode,
        0,
        reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}',
      );
      expect((result.stdout as String).trim(), 'package:script_cache/probe.dart.CachePrecedenceProbe');
    });
  });
}

const String _probeScript = r'''
import 'package:jetleaf_core/jetleaf_core.dart';

void main() {
  try {
    final decl = Runtime.findClassByName('CachePrecedenceProbe');
    print(decl.getQualifiedName());
  } catch (_) {
    print('CACHE_MISS');
  }
}
''';

Future<void> _writeCache({
  required String packageConfig,
  required Directory workspaceRoot,
  required String packageName,
  required String qualifiedName,
}) async {
  final helper = File('${workspaceRoot.path}/_make_cache_$packageName.dart');
  await helper.parent.create(recursive: true);
  await helper.writeAsString(_cacheBuilderScript);

  final outBin = '${workspaceRoot.path}/.jetleaf/cache/main/cache_test.bin';
  final result = await Process.run(
    Platform.resolvedExecutable,
    [
      'run',
      '--packages=$packageConfig',
      helper.path,
      outBin,
      packageName,
      qualifiedName,
    ],
    workingDirectory: workspaceRoot.path,
  ).timeout(const Duration(seconds: 60));

  if (result.exitCode != 0) {
    fail('Failed to build cache fixture:\n${result.stdout}\n${result.stderr}');
  }

  final fp = File('${workspaceRoot.path}/.jetleaf/cache/main/fingerprint.txt');
  await fp.writeAsString('test');
}

Future<String> _findPackageConfig() async {
  var dir = Directory.current;
  for (var i = 0; i < 10; i++) {
    final candidate = File('${dir.path}/.dart_tool/package_config.json');
    if (await candidate.exists()) {
      return candidate.absolute.path;
    }
    final parent = dir.parent;
    if (parent.path == dir.path) {
      break;
    }
    dir = parent;
  }

  fail('Could not locate package_config.json for test subprocess');
}

const String _cacheBuilderScript = r'''
import 'dart:io';

import 'package:jetleaf_core/src/lang/cache/serializer/cacheable_serializer.dart';
import 'package:jetleaf_core/src/lang/declaration/declaration.dart';

void main(List<String> args) {
  final out = args[0];
  final packageName = args[1];
  final qualifiedName = args[2];
  final uri = 'package:$packageName/probe.dart';

  final pkg = MaterialPackage(
    name: packageName,
    version: '0.0.0',
    isRootPackage: true,
    filePath: '',
    rootUri: null,
    jetleafDependencies: const [],
    dependencies: const [],
    devDependencies: const [],
  );

  final library = StandardLibraryDeclaration(
    uri: uri,
    parentPackage: pkg,
    name: packageName,
    isPublic: true,
    isSynthetic: false,
  );

  final decl = StandardClassDeclaration(
    name: 'CachePrecedenceProbe',
    type: Object,
    isPublic: true,
    isAbstract: false,
    isSynthetic: false,
    library: library,
    qualifiedName: qualifiedName,
    typeArguments: const [],
  );

  final bytes = CacheSerializer.serialize([decl], const <String, int>{});
  final file = File(out);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(bytes);
}
''';
