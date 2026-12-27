import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/src/pod/core/default_listable_pod_factory.dart';
import 'package:jetleaf_core/src/pod/definition/pod_definition.dart';
import 'package:test/test.dart';

abstract interface class _Manager<T> {}

final class _ObjectManager implements _Manager<Object?> {}

final class _StringManager implements _Manager<String> {}

@JetleafTest()
void main() {
  test('generic interface with multiple candidates', () async {
    Runtime.registerType<_Manager>('_Manager', _Manager, 'test._Manager');
    Runtime.registerType<_ObjectManager>('_ObjectManager', _ObjectManager, 'test._ObjectManager');
    Runtime.registerType<_StringManager>('_StringManager', _StringManager, 'test._StringManager');
    Runtime.registerTypeHierarchy(_ObjectManager, 'test._ObjectManager', interfaces: [_Manager]);
    Runtime.registerTypeHierarchy(_StringManager, 'test._StringManager', interfaces: [_Manager]);

    final factory = DefaultListablePodFactory();
    await factory.registerDefinition('objectManager', RootPodDefinition(type: Class<_ObjectManager>()));
    await factory.registerDefinition('stringManager', RootPodDefinition(type: Class<_StringManager>()));

    print('requested raw: ${Class<_Manager>().getName()}');
    final names = await factory.getPodNames(Class<_Manager>());
    print('names=$names');

    print('requested reified: ${Class<_Manager<Object?>>().getName()}');
    final names2 = await factory.getPodNames(Class<_Manager<Object?>>());
    print('names2=$names2');

    final resolved = await factory.get(Class<_Manager>());
    print('resolved=$resolved');
  }, timeout: const Timeout(Duration(seconds: 15)));
}
