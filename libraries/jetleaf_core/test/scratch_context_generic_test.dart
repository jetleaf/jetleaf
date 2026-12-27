import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:test/test.dart';

import 'lang/meta/test_data.dart' show ensureTestAotRegisteredSync;

abstract interface class _Manager<T> {}

final class _ObjectManager implements _Manager<Object?> {
  const _ObjectManager();
}

final class _StringManager implements _Manager<String> {
  const _StringManager();
}

final class _Consumer {
  final _Manager<Object?> manager;
  _Consumer(this.manager);
}

final class _Main {}

class _Registrar implements PodRegistrar {
  @override
  void register(PodRegistry registry, Environment env) {
    registry.registerPod(Class<_ObjectManager>(), name: 'objectManager');
    registry.registerPod(Class<_StringManager>(), name: 'stringManager');
    registry.registerPod(Class<_Consumer>(), name: 'consumer');
  }
}

class _Context extends AnnotationConfigApplicationContext {
  _Context() {
    setApplicationStartup(DefaultApplicationStartup());
    setMainApplicationClass(Class<_Main>());
    setApplicationEventBus(SimpleApplicationEventBus(this));
    prepareSetup();
  }
}

@JetleafTest()
void main() {
  ensureTestAotRegisteredSync();

  test('generic interface injection with multiple candidates', () async {
    Runtime.registerType<_Manager>('_Manager', _Manager, 'test._Manager');
    Runtime.registerType<_ObjectManager>('_ObjectManager', _ObjectManager, 'test._ObjectManager');
    Runtime.registerType<_StringManager>('_StringManager', _StringManager, 'test._StringManager');
    Runtime.registerTypeHierarchy(_ObjectManager, 'test._ObjectManager', interfaces: [_Manager<Object?>]);
    Runtime.registerTypeHierarchy(_StringManager, 'test._StringManager', interfaces: [_Manager<String>]);

    final context = _Context();
    context.register(_Registrar());

    final names = await context.getPodNames(Class<_Manager>());
    print('names=$names');

    final consumer = await context.get(Class<_Consumer>());
    print('consumer manager=${consumer.manager.runtimeType}');
  }, timeout: const Timeout(Duration(seconds: 20)));
}
