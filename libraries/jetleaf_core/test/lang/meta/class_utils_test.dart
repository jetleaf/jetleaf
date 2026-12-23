import 'package:jetleaf_core/lang.dart';
import 'package:test/test.dart';
import './test_data.dart';

class _CuAnimal {}

class _CuDog extends _CuAnimal {}

class _CuBox<T> {
  final T? value;

  _CuBox([this.value]);
}

class _CuStringBox extends _CuBox<String> {
  _CuStringBox([super.value]);
}

class _CuLateRegistered {}

@JetleafTest()
void main() {
  ensureTestAotRegisteredSync();
  group('isAssignableToError', () {
    test('recognizes synthesized Dart core errors', () {
      for (final type in <Type>[
        StateError,
        ArgumentError,
        RangeError,
        IndexError,
        TypeError,
        NoSuchMethodError,
        ConcurrentModificationError,
        UnimplementedError,
        UnsupportedError,
        StackOverflowError,
        OutOfMemoryError,
        AssertionError,
        FormatException,
        Error,
        Exception,
      ]) {
        expect(
          ClassUtils.isAssignableToError(Class.forType(type)),
          isTrue,
          reason: '$type should resolve as an error type',
        );
      }
    });

    test('does not classify ordinary types as errors', () {
      expect(ClassUtils.isAssignableToError(Class.forType(String)), isFalse);
      expect(ClassUtils.isAssignableToError(Class.forType(List)), isFalse);
    });

    test('synthesizes the core error superclass chain', () {
      final hierarchy = ClassUtils.getClassHierarchy(Class.forType(StateError))
          .map((clazz) => clazz.getType())
          .toSet();

      expect(hierarchy, contains(Error));
      expect(hierarchy, contains(Object));
    });
  });

  group('ClassUtils Tests', () {
    group('getClassHierarchy', () {
      test('should return hierarchy for basic class', () {
        final stringClass = Class.forType(String);
        final hierarchy = ClassUtils.getClassHierarchy(stringClass);
        
        expect(hierarchy, isNotEmpty);
        expect(hierarchy.first, equals(stringClass));
        expect(hierarchy.any((c) => c.getType() == Object), isTrue);
      });

      test('should handle Object class', () {
        final objectClass = Class.forType(Object);
        final hierarchy = ClassUtils.getClassHierarchy(objectClass);
        
        expect(hierarchy, isNotEmpty);
        expect(hierarchy.first, equals(objectClass));
      });

      test('should handle array types', () {
        final listClass = Class.forType(List);
        final hierarchy = ClassUtils.getClassHierarchy(listClass);
        
        expect(hierarchy, isNotEmpty);
        expect(hierarchy.first, equals(listClass));
      });

      test('should handle enum types', () {
        final enumClass = Class<Enum>();
        final hierarchy = ClassUtils.getClassHierarchy(enumClass);
        
        expect(hierarchy, isNotEmpty);
        expect(hierarchy.any((c) => c.getType() == Enum), isTrue);
        expect(hierarchy.any((c) => c.getType() == Object), isTrue);
      });

      test('should not add duplicate classes', () {
        final stringClass = Class.forType(String);
        final hierarchy = ClassUtils.getClassHierarchy(stringClass);
        
        final uniqueTypes = hierarchy.map((c) => c.getType()).toSet();
        expect(hierarchy.length, equals(uniqueTypes.length));
      });

      test('should handle null superclass gracefully', () {
        final objectClass = Class.forType(Object);
        final hierarchy = ClassUtils.getClassHierarchy(objectClass);
        
        expect(hierarchy, isNotEmpty);
        expect(() => ClassUtils.getClassHierarchy(objectClass), returnsNormally);
      });

      test('should include interfaces in hierarchy', () {
        final stringClass = Class.forType(String);
        final hierarchy = ClassUtils.getClassHierarchy(stringClass);
        
        // Should include Object and potentially other interfaces
        expect(hierarchy.length, greaterThan(1));
      });

      test('should handle complex inheritance chains', () {
        final intClass = Class.forType(int);
        final hierarchy = ClassUtils.getClassHierarchy(intClass);
        
        expect(hierarchy, isNotEmpty);
        expect(hierarchy.first, equals(intClass));
        expect(hierarchy.any((c) => c.getType() == Object), isTrue);
      });

      test('should handle generic list types', () {
        final listStringClass = Class.forType(List<String>);
        final hierarchy = ClassUtils.getClassHierarchy(listStringClass);
        
        expect(hierarchy, isNotEmpty);
        expect(hierarchy.any((c) => c.getType() == Object), isTrue);
      });

      test('should maintain proper ordering in hierarchy', () {
        final stringClass = Class.forType(String);
        final hierarchy = ClassUtils.getClassHierarchy(stringClass);
        print(hierarchy);
        
        expect(hierarchy.first, equals(stringClass));
        expect(hierarchy.last.getType(), equals(Object));
      });
    });

    group('Edge Cases', () {
      test('should handle very deep inheritance chains', () {
        final deepClass = Class.forType(String);
        expect(() => ClassUtils.getClassHierarchy(deepClass), returnsNormally);
      });

      test('should handle circular references safely', () {
        final testClass = Class.forType(Map);
        expect(() => ClassUtils.getClassHierarchy(testClass), returnsNormally);
      });

      test('should handle primitive types', () {
        final primitiveTypes = [int, double, bool, String];
        
        for (final type in primitiveTypes) {
          final clazz = Class.forType(type);
          final hierarchy = ClassUtils.getClassHierarchy(clazz);
          
          expect(hierarchy, isNotEmpty);
          expect(hierarchy.first.getType(), equals(type));
        }
      });

      test('should handle collection types', () {
        final collectionTypes = [List, Set, Map, Iterable];
        
        for (final type in collectionTypes) {
          final clazz = Class.forType(type);

          final hierarchy = ClassUtils.getClassHierarchy(clazz);
          
          expect(hierarchy, isNotEmpty);
          expect(hierarchy.first.getType(), equals(type));
        }
      });

      test('should handle function types', () {
        final functionClass = Class.forType(Function);
        final hierarchy = ClassUtils.getClassHierarchy(functionClass);
        
        expect(hierarchy, isNotEmpty);
        expect(hierarchy.first.getType(), equals(Function));
      });
    });
  });

  group('ClassUtils.loadClass', () {
    test('keeps the requested supertype for an instance lookup', () {
      final loaded = ClassUtils.loadClass<_CuAnimal>(_CuDog());

      expect(loaded, isNotNull);
      expect(loaded!.getOriginal(), _CuAnimal);
      expect(loaded.isInstance(_CuDog()), isTrue);
      expect(loaded.isInstance(_CuAnimal()), isTrue);
    });

    test('keeps the ClassType argument', () {
      final loaded = ClassUtils.loadClass(ClassType<_CuAnimal>());

      expect(loaded, isNotNull);
      expect(loaded!.isInstance(_CuDog()), isTrue);
      expect(loaded.isInstance(Object()), isFalse);
    });

    test('keeps an explicitly supplied type for a Type token', () {
      final loaded = ClassUtils.loadClass<_CuAnimal>(_CuAnimal as Object);

      expect(loaded, isNotNull);
      expect(loaded!.getOriginal(), _CuAnimal);
      expect(loaded.isInstance(_CuDog()), isTrue);
    });

    test('resolves the exact runtime type from a Type token', () {
      final loaded = ClassUtils.loadClass(_CuAnimal);

      expect(loaded, isNotNull);
      expect(loaded!.isInstance(_CuAnimal()), isTrue);
      expect(loaded.isExactInstance(_CuDog()), isFalse);
    });

    test('matches a generic subclass singleton', () {
      final singleton = _CuStringBox('registered');
      final loaded = ClassUtils.loadClass<_CuBox<String>>(singleton);

      expect(loaded, isNotNull);
      expect(loaded!.isInstance(singleton), isTrue);
      expect(loaded.isInstance(_CuBox<int>(1)), isFalse);
    });

    test('detects a subclass singleton through a registered type reifier', () {
      // The application registers the supertype at runtime. The Type-token
      // lookup then has an erased T but can still dispatch through the
      // compiled reifier, which performs the real `is` check.
      Runtime.registerType<_CuAnimal>('_CuAnimal', _CuAnimal);

      final loaded = ClassUtils.loadClass(_CuAnimal);
      expect(loaded, isNotNull);
      expect(loaded!.isInstance(_CuDog()), isTrue);
    });
  });

  group('Class exact instance semantics', () {
    test('isExactInstance rejects subclasses that isInstance accepts', () {
      final animalClass = Class<_CuAnimal>();

      expect(animalClass.isInstance(_CuDog()), isTrue);
      expect(animalClass.isExactInstance(_CuDog()), isFalse);
      expect(animalClass.isExactInstance(_CuAnimal()), isTrue);
    });
  });

  group('Runtime registration', () {
    test('a registered declaration clears an earlier qualified-name miss', () {
      const qualifiedName = 'cu_registration._CuLateRegistered';

      expect(
        () => Class.fromQualifiedName(qualifiedName),
        throwsA(isA<ClassNotFoundException>()),
      );

      final library = StandardLibraryDeclaration(
        uri: 'package:cu_registration/cu_registration.dart',
        name: 'cu_registration',
        isPublic: true,
        isSynthetic: true,
        parentPackage: const MaterialPackage(
          name: 'cu_registration',
          version: '1.0.0',
          isRootPackage: false,
          filePath: null,
          rootUri: null,
          dependencies: [],
          devDependencies: [],
          jetleafDependencies: [],
        ),
      );
      final declaration = StandardClassDeclaration(
        name: '_CuLateRegistered',
        type: _CuLateRegistered,
        library: library,
        qualifiedName: qualifiedName,
        isPublic: true,
        isSynthetic: false,
      );

      Runtime.registerClassDeclaration(declaration);

      final resolved = Class.fromQualifiedName(qualifiedName);
      expect(resolved.getType(), _CuLateRegistered);
    });

    test('hierarchy registered later is visible to a new class handle', () {
      // Note: under `vm:source` the scanned declaration may already expose
      // `_CuDog extends _CuAnimal`. The invariant under test is that runtime
      // registration is honoured by handles created afterwards (AOT mode has
      // no scanned hierarchy until `registerTypeHierarchy` runs).
      Runtime.registerTypeHierarchy(
        _CuDog,
        'cu_registration._CuDog',
        superClass: _CuAnimal,
      );

      final refreshed = Class<_CuDog>();
      expect(refreshed.isSubclassOf(Class<_CuAnimal>()), isTrue);
    });
  });
}