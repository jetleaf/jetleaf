// Mock implementations
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:test/test.dart';
import '../../../lang/meta/test_data.dart' show ensureTestAotRegisteredSync;


class MockPodFactoryPostProcessor implements PodFactoryPostProcessor {
  bool called = false;
  
  @override
  Future<void> postProcessFactory(ConfigurableListablePodFactory factory) async {
    called = true;
  }
}

class MockPriorityPostProcessor implements PodFactoryPostProcessor, PriorityOrdered {
  final int priority;
  bool called = false;
  
  MockPriorityPostProcessor(this.priority);
  
  @override
  Future<void> postProcessFactory(ConfigurableListablePodFactory factory) async {
    called = true;
  }
  
  @override
  int getOrder() => priority;
}

class MockPodProcessor implements PodProcessor {
  bool called = false;
  
  Future<void> process(dynamic pod) async {
    called = true;
  }
}

/// A plain "main application" type: it is not a [PodFactoryPostProcessor],
/// [PriorityOrdered] or [Ordered]. Private so its scanned declaration has an
/// erased (`Object`) type, like an application class resolved at runtime.
class _MockApplication {}

@JetleafTest()
void main() {
  ensureTestAotRegisteredSync();
  late DefaultListablePodFactory factory;

  setUpAll(() async {
    factory = DefaultListablePodFactory();
    return Future<void>.value();
  });

  group('PodPostProcessorManager', () {
    test('should invoke post processors in order', () async {
      final processor1 = MockPodFactoryPostProcessor();
      final processor2 = MockPodFactoryPostProcessor();
      
      final manager = PodPostProcessorManager(factory);
      await manager.invokePodFactoryPostProcessor([processor2, processor1]);
      
      expect(processor1.called, isTrue);
      expect(processor2.called, isTrue);
    });

    test('should prioritize PriorityOrdered processors', () async {
      final highPriority = MockPriorityPostProcessor(1);
      final lowPriority = MockPriorityPostProcessor(10);
      
      final manager = PodPostProcessorManager(factory);
      await manager.invokePodFactoryPostProcessor([lowPriority, highPriority]);
      
      expect(highPriority.called, isTrue);
      expect(lowPriority.called, isTrue);
    });

    test('should handle regular processors after ordered ones', () async {
      final priorityProcessor = MockPriorityPostProcessor(1);
      final regularProcessor = MockPodFactoryPostProcessor();
      
      final manager = PodPostProcessorManager(factory);
      await manager.invokePodFactoryPostProcessor([priorityProcessor, regularProcessor]);
      
      expect(priorityProcessor.called, isTrue);
      expect(regularProcessor.called, isTrue);
    });

    test('does not treat the main application class as a post processor', () async {
      // Regression: `Class<PriorityOrdered>(null, package)` can resolve to a
      // declaration whose type was erased to `Object`. Matching that handle
      // against the main application class used to fall back to the `Object`
      // type reifier, which claims every value. `getPod<PodFactoryPostProcessor>
      // (name)` then cast the application to a processor and threw a TypeError
      // during context setup.
      // An erased declaration: the class type could not be reified, so the
      // declaration only reports `Object`.
      final erasedDeclaration = StandardClassDeclaration(
        name: '_ErasedApplication',
        type: Object,
        isPublic: true,
        isAbstract: false,
        isSynthetic: true,
        library: StandardLibraryDeclaration(
          uri: 'package:synthetic/_ErasedApplication.dart',
          name: '_ErasedApplication',
          isPublic: true,
          isSynthetic: true,
          parentPackage: const MaterialPackage(
            name: 'synthetic',
            version: '0.0.0',
            isRootPackage: false,
            filePath: null,
            rootUri: null,
            dependencies: [],
            devDependencies: [],
            jetleafDependencies: [],
          ),
        ),
      );

      final erasedPriority = Class<PriorityOrdered>.declared(
        erasedDeclaration,
        ProtectionDomain.current(),
      );
      final erasedProcessor = Class<PodFactoryPostProcessor>.declared(
        erasedDeclaration,
        ProtectionDomain.current(),
      );

      expect(erasedPriority.isInstance(_MockApplication()), isFalse);
      expect(erasedProcessor.isInstance(_MockApplication()), isFalse);
    });
  });

  group('Processor Ordering', () {
    test('should sort by priority correctly', () {
      final processors = [
        MockPriorityPostProcessor(10),
        MockPriorityPostProcessor(1),
        MockPriorityPostProcessor(5),
      ];
      
      processors.sort((a, b) => a.getOrder().compareTo(b.getOrder()));
      
      expect(processors[0].getOrder(), equals(1));
      expect(processors[1].getOrder(), equals(5));
      expect(processors[2].getOrder(), equals(10));
    });

    test('should handle equal priorities', () {
      final processor1 = MockPriorityPostProcessor(5);
      final processor2 = MockPriorityPostProcessor(5);
      
      expect(processor1.getOrder(), equals(processor2.getOrder()));
    });
  });
}