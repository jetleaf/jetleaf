import 'dart:io';

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_tools/src/aot/aot_sdk_type_registry_writer.dart';
import 'package:test/test.dart';

void main() {
  test('discovers SDK throwable hierarchy from the installed SDK sources', () {
    final types = AotSdkTypeRegistryWriter.discoverSdkThrowableTypes();
    final byQualifiedName = {
      for (final type in types) type.qualifiedName: type,
    };

    final stateError = byQualifiedName['dart:core.StateError'];
    expect(stateError, isNotNull);
    expect(stateError!.superClassName, 'Error');
    expect(stateError.superClassLibraryUri, 'dart:core');

    final formatException = byQualifiedName['dart:core.FormatException'];
    expect(formatException, isNotNull);
    expect(formatException!.interfaceNames, contains('Exception'));

    final indexError = byQualifiedName['dart:core.IndexError'];
    expect(indexError, isNotNull);
    expect(indexError!.superClassName, 'ArgumentError');
    expect(indexError.interfaceNames, contains('RangeError'));

    expect(byQualifiedName.containsKey('dart:io.FileSystemException'), isTrue);
    expect(byQualifiedName.containsKey('dart:async.TimeoutException'), isTrue);
    expect(byQualifiedName.keys.where((name) => name.split('.').last.startsWith('_')), isEmpty);
  });

  test('writes the SDK hierarchy registry part with required imports', () async {
    final dir = await Directory.systemTemp.createTemp('jetleaf_sdk_registry_');
    addTearDown(() => dir.delete(recursive: true));

    final result = await const AotSdkTypeRegistryWriter().write(generatedRootDir: dir);
    expect(result, isNotNull);
    expect(result!.partPath, Constant.REGISTRY_SDK_TYPES_FILE_NAME);
    expect(result.importLines, contains("import 'dart:io' as sdk_io;"));

    final content = File('${dir.path}/${Constant.REGISTRY_SDK_TYPES_FILE_NAME}').readAsStringSync();
    expect(content, contains('void _registerSdkTypeHierarchies()'));
    expect(
      content,
      contains("MaterializedLibrary.registerTypeHierarchy(StateError, 'dart:core.StateError', superClass: Error);"),
    );
    expect(
      content,
      contains("MaterializedLibrary.registerTypeHierarchy(FormatException, 'dart:core.FormatException', interfaces: const [Exception]);"),
    );
    expect(
      content,
      contains("MaterializedLibrary.registerType('FileSystemException', sdk_io.FileSystemException, 'dart:io.FileSystemException');"),
    );
  });
}
