import 'dart:io';

import 'package:jetleaf_tools/jetleaf_tools.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('ReachabilityAnalyzer', () {
    late Directory project;
    late DiscoveredFiles files;
    late File mainFile;
    late File webFile;
    late File retryFile;
    late File otherFile;

    setUp(() {
      project = Directory.systemTemp.createTempSync('jetleaf_reachability_');

      final lib = Directory(p.join(project.path, 'lib'))
        ..createSync(recursive: true);
      final webLib = Directory(p.join(project.path, 'deps', 'jetleaf_web', 'lib'))
        ..createSync(recursive: true);
      final retryLib = Directory(
        p.join(project.path, 'deps', 'jetleaf_retry', 'lib'),
      )..createSync(recursive: true);
      final otherLib = Directory(p.join(project.path, 'deps', 'http', 'lib'))
        ..createSync(recursive: true);

      mainFile = File(p.join(lib.path, 'main.dart'))
        ..writeAsStringSync('void main() {}\n');
      webFile = File(p.join(webLib.path, 'web.dart'))
        ..writeAsStringSync('class WebContext {}\n');
      retryFile = File(p.join(retryLib.path, 'retry.dart'))
        ..writeAsStringSync('class RetryInterceptor {}\n');
      otherFile = File(p.join(otherLib.path, 'client.dart'))
        ..writeAsStringSync('class Client {}\n');

      files = DiscoveredFiles()
        ..add(mainFile, packageName: 'demo')
        ..add(webFile, packageName: 'jetleaf_web')
        ..add(retryFile, packageName: 'jetleaf_retry')
        ..add(otherFile, packageName: 'http');

      files.packageUris['demo'] = Uri.directory(project.path);
      files.packageUris['jetleaf_web'] = Uri.directory(
        p.join(project.path, 'deps', 'jetleaf_web'),
      );
      files.packageUris['jetleaf_retry'] = Uri.directory(
        p.join(project.path, 'deps', 'jetleaf_retry'),
      );
      files.packageUris['http'] = Uri.directory(
        p.join(project.path, 'deps', 'http'),
      );
    });

    tearDown(() {
      project.deleteSync(recursive: true);
    });

    test('recognises Jetleaf package names', () {
      for (final name in [
        'jetleaf',
        'jetleaf_core',
        'jetleaf_web',
        'jetleaf_data',
        'jetson',
        'jtl',
      ]) {
        expect(
          ReachabilityAnalyzer.isJetleafPackage(name),
          isTrue,
          reason: '$name should be always reachable',
        );
      }

      for (final name in ['demo', 'http', 'jetleafish', 'my_jtl_clone']) {
        expect(
          ReachabilityAnalyzer.isJetleafPackage(name),
          isFalse,
          reason: '$name should follow normal import-based reachability',
        );
      }
    });

    test('keeps Jetleaf sources reachable without any import', () async {
      final result = await ReachabilityAnalyzer(
        projectRoot: project,
        files: files,
      ).analyze(includeTests: false);

      final webPath = p.normalize(webFile.absolute.path);
      final retryPath = p.normalize(retryFile.absolute.path);

      expect(result.reachablePaths, contains(webPath));
      expect(result.reachablePaths, contains(retryPath));
      expect(result.prunedPaths, isNot(contains(webPath)));
      expect(result.prunedPaths, isNot(contains(retryPath)));
    });

    test('on-import packages are reached only through imports', () async {
      File(p.join(project.path, 'deps', 'jetleaf_web', 'pubspec.yaml'))
          .writeAsStringSync('name: jetleaf_web\njetleaf:\n  discovery: on-import\n');

      final result = await ReachabilityAnalyzer(
        projectRoot: project,
        files: files,
      ).analyze(includeTests: false);

      expect(result.prunedPaths, contains(p.normalize(webFile.absolute.path)));
      expect(result.reachablePaths, contains(p.normalize(retryFile.absolute.path)));
    });

    test('on-import packages are reached when imported', () async {
      File(p.join(project.path, 'deps', 'jetleaf_web', 'pubspec.yaml'))
          .writeAsStringSync('name: jetleaf_web\njetleaf:\n  discovery: on-import\n');
      mainFile.writeAsStringSync("import 'package:jetleaf_web/web.dart';\nvoid main() {}\n");

      final result = await ReachabilityAnalyzer(
        projectRoot: project,
        files: files,
      ).analyze(includeTests: false);

      expect(result.reachablePaths, contains(p.normalize(webFile.absolute.path)));
      expect(result.prunedPaths, isNot(contains(p.normalize(webFile.absolute.path))));
    });

    test('auto discovery keeps seeding packages', () async {
      File(p.join(project.path, 'deps', 'jetleaf_web', 'pubspec.yaml'))
          .writeAsStringSync('name: jetleaf_web\njetleaf:\n  discovery: auto\n');

      final result = await ReachabilityAnalyzer(
        projectRoot: project,
        files: files,
      ).analyze(includeTests: false);

      expect(result.reachablePaths, contains(p.normalize(webFile.absolute.path)));
    });

    test('still prunes unrelated packages without an import', () async {
      final result = await ReachabilityAnalyzer(
        projectRoot: project,
        files: files,
      ).analyze(includeTests: false);

      expect(result.prunedPaths, contains(p.normalize(otherFile.absolute.path)));
    });

  group('PackageDiscoveryPolicy', () {
    late Directory directory;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('jetleaf_discovery_');
    });

    tearDown(() => directory.deleteSync(recursive: true));

    PackageDiscovery read(String content) {
      final file = File(p.join(directory.path, 'pubspec.yaml'))
        ..writeAsStringSync(content);
      return PackageDiscoveryPolicy.readFromPubspec(file);
    }

    test('defaults to auto when the marker is absent', () {
      expect(read('name: demo\n'), PackageDiscovery.auto);
      expect(
        PackageDiscoveryPolicy.readFromPubspec(File(p.join(directory.path, 'missing.yaml'))),
        PackageDiscovery.auto,
      );
    });

    test('reads block and inline forms', () {
      expect(read('name: demo\njetleaf:\n  discovery: on-import\n'), PackageDiscovery.onImport);
      expect(read('name: demo\njetleaf: { discovery: on-import }\n'), PackageDiscovery.onImport);
      expect(read('name: demo\njetleaf:\n  discovery: auto\n'), PackageDiscovery.auto);
    });

    test('ignores a jetleaf dependency nested under dependencies', () {
      expect(read('name: demo\ndependencies:\n  jetleaf: ^2.0.0\n'), PackageDiscovery.auto);
    });

    test('parses aliases and unknown values', () {
      expect(PackageDiscovery.parse('on_import'), PackageDiscovery.onImport);
      expect(PackageDiscovery.parse('import'), PackageDiscovery.onImport);
      expect(PackageDiscovery.parse('unknown'), PackageDiscovery.auto);
      expect(PackageDiscovery.parse(null), PackageDiscovery.auto);
    });
  });
  });
}