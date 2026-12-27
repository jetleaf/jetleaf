import 'dart:io';

import 'package:test/test.dart';

void main() {
  group('Generic interface resolution', () {
    test('resolving raw and parameterized generic interface does not hang', () async {
      final result = await _runProbe(_probeScript);
      expect(result.exitCode, 0, reason: 'stdout:\n${result.stdout}\nstderr:\n${result.stderr}');
      final out = (result.stdout as String);
      expect(out, contains('RAW_NAMES='));
      expect(out, contains('objectManager'));
      expect(out, contains('stringManager'));
      // Ambiguous or a resolved pod are both acceptable; hanging/crashing is not.
      expect(out, contains('RAW_GET=RESOLVED'));
      expect(out, contains('PARAM_NAMES='));
      expect(out, contains('PARAM_GET=RESOLVED'));
      expect(out, isNot(contains('HANG')));
    }, timeout: const Timeout(Duration(seconds: 60)));
  });
}

Future<ProcessResult> _runProbe(String script) async {
  final temp = await Directory.systemTemp.createTemp('jl_generic_probe_');
  try {
    final file = File('${temp.path}/probe.dart');
    await file.writeAsString(script);
    final packageConfig = await _findPackageConfig();
    return await Process.run(
      Platform.resolvedExecutable,
      ['run', '--packages=$packageConfig', file.path],
      workingDirectory: temp.path,
    ).timeout(const Duration(seconds: 45));
  } finally {
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  }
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

const String _probeScript = r'''
import 'dart:async';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_core/src/lang/declaration/declaration.dart';
import 'package:jetleaf_core/src/lang/runtime/provider/runtime_provider.dart' show registerClassDeclaration;

StandardLibraryDeclaration _lib(String name) {
  final uri = 'package:test/$name.dart';
  final pkg = MaterialPackage(
    name: 'test',
    version: '0.0.0',
    isRootPackage: true,
    filePath: '',
    rootUri: null,
    jetleafDependencies: const [],
    dependencies: const [],
    devDependencies: const [],
  );
  return StandardLibraryDeclaration(uri: uri, parentPackage: pkg, name: 'test', isPublic: true, isSynthetic: false);
}

StandardLinkDeclaration _link(String name, {List<LinkDeclaration> typeArgs = const [], Type type = Object}) {
  return StandardLinkDeclaration(
    name: name,
    type: type,
    pointerType: type,
    qualifiedName: 'package:test/$name.dart.$name',
    typeArguments: typeArgs,
    isPublic: true,
    isSynthetic: false,
  );
}

void main() async {
  final managerDecl = StandardClassDeclaration(
    name: 'Manager',
    type: Object,
    isPublic: true,
    isAbstract: true,
    isSynthetic: false,
    library: _lib('Manager'),
    qualifiedName: 'package:test/Manager.dart.Manager',
    typeArguments: const [],
    interfaces: const [],
  );
  final stringManagerDecl = StandardClassDeclaration(
    name: 'StringManager',
    type: Object,
    isPublic: true,
    isAbstract: false,
    isSynthetic: false,
    library: _lib('StringManager'),
    qualifiedName: 'package:test/StringManager.dart.StringManager',
    typeArguments: const [],
    interfaces: [_link('Manager', typeArgs: [_link('String', type: String)])],
  );
  final objectManagerDecl = StandardClassDeclaration(
    name: 'ObjectManager',
    type: Object,
    isPublic: true,
    isAbstract: false,
    isSynthetic: false,
    library: _lib('ObjectManager'),
    qualifiedName: 'package:test/ObjectManager.dart.ObjectManager',
    typeArguments: const [],
    interfaces: [_link('Manager', typeArgs: [_link('Object', type: Object)])],
  );

  registerClassDeclaration(managerDecl);
  registerClassDeclaration(stringManagerDecl);
  registerClassDeclaration(objectManagerDecl);

  final managerClass = Class.forName('Manager');
  final stringClass = Class.forName('StringManager');
  final objectClass = Class.forName('ObjectManager');

  final factory = DefaultListablePodFactory();
  factory.registerDefinition('stringManager', RootPodDefinition(type: stringClass));
  factory.registerDefinition('objectManager', RootPodDefinition(type: objectClass));

  final rawNames = await factory.getPodNames(managerClass, includeNonSingletons: true).timeout(const Duration(seconds: 5));
  print('RAW_NAMES=${(rawNames.toList()..sort()).join(',')}');

  String rawGet;
  try {
    await factory.getPodsOf(managerClass, includeNonSingletons: true).timeout(const Duration(seconds: 5));
    rawGet = 'RESOLVED';
  } catch (e) {
    rawGet = e.runtimeType.toString();
  }
  print('RAW_GET=$rawGet');

  // Parameterized Manager<Object?> - must terminate.
  final paramManagerDecl = StandardClassDeclaration(
    name: 'Manager',
    type: Object,
    isPublic: true,
    isAbstract: true,
    isSynthetic: false,
    library: _lib('Manager'),
    qualifiedName: 'package:test/Manager.dart.Manager',
    typeArguments: [_link('Object', type: Object)],
    interfaces: const [],
  );
  final pd = managerClass.getProtectionDomain();
  final paramManagerClass = Class.declared(paramManagerDecl, pd);
  final paramNames = await factory.getPodNames(paramManagerClass, includeNonSingletons: true).timeout(const Duration(seconds: 5));
  print('PARAM_NAMES=${(paramNames.toList()..sort()).join(',')}');

  String paramGet;
  try {
    await factory.getPodsOf(paramManagerClass, includeNonSingletons: true).timeout(const Duration(seconds: 5));
    paramGet = 'RESOLVED';
  } catch (e) {
    paramGet = e.runtimeType.toString();
  }
  print('PARAM_GET=$paramGet');
}
''';
