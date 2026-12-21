import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/src/callback/default_entity_callbacks.dart';
import 'package:jetleaf_data/src/callback/entity_callbacks.dart';
import 'package:test/test.dart';

final class Person {
  final String name;
  final int age;

  const Person(this.name, this.age);

  Person copyWith({String? name, int? age}) =>
      Person(name ?? this.name, age ?? this.age);

  @override
  String toString() => 'Person($name, $age)';
}

final class Order {
  final String id;

  const Order(this.id);
}

final class PersonSaveCallback extends AbstractEntityCallback<Person>
    implements BeforeSaveCallback<Person> {
  final List<String> log;

  PersonSaveCallback(this.log);

  @override
  Person onBeforeSave(Person entity, Object aggregateChange) {
    log.add('person:before-save:${entity.name}');
    return entity.copyWith(name: entity.name.toUpperCase());
  }
}

final class EarlyPersonSaveCallback extends AbstractEntityCallback<Person>
    implements BeforeSaveCallback<Person>, Ordered {
  final List<String> log;

  EarlyPersonSaveCallback(this.log);

  @override
  int getOrder() => -10;

  @override
  Person onBeforeSave(Person entity, Object aggregateChange) {
    log.add('early:before-save:${entity.name}');
    return entity.copyWith(age: entity.age + 1);
  }
}

final class ObjectWideSaveCallback extends AbstractEntityCallback<Object>
    implements BeforeSaveCallback<Object> {
  final List<String> log;

  ObjectWideSaveCallback(this.log);

  @override
  Object onBeforeSave(Object entity, Object aggregateChange) {
    log.add('object:before-save:${entity.runtimeType}');
    return entity;
  }
}

final class MultiPhaseCallback extends AbstractEntityCallback<Person>
    implements
        BeforeSaveCallback<Person>,
        AfterSaveCallback<Person>,
        BeforeConvertCallback<Person>,
        AfterConvertCallback<Person>,
        AfterLoadCallback<Person> {
  final List<String> log;

  MultiPhaseCallback(this.log);

  @override
  Person onBeforeSave(Person entity, Object aggregateChange) {
    log.add('before-save');
    return entity;
  }

  @override
  Person onAfterSave(Person entity, Object aggregateChange) {
    log.add('after-save');
    return entity;
  }

  @override
  Person onBeforeConvert(Person aggregate) {
    log.add('before-convert');
    return aggregate;
  }

  @override
  Person onAfterConvert(Person entity) {
    log.add('after-convert');
    return entity;
  }

  @override
  Person onAfterLoad(Person entity) {
    log.add('after-load');
    return entity;
  }
}

void main() {
  group('EntityCallbacks', () {
    test('rejects objects that are not callbacks', () {
      final callbacks = DefaultEntityCallbacks();

      expect(
        () => callbacks.add('not a callback'),
        throwsA(isA<IllegalArgumentException>()),
      );
      expect(callbacks.callbacksOf<EntityCallback>(), isEmpty);
    });

    test('callbacksOf preserves registration order', () {
      final log = <String>[];
      final first = PersonSaveCallback(log);
      final second = ObjectWideSaveCallback(log);
      final callbacks = DefaultEntityCallbacks([first, second]);

      expect(callbacks.callbacksOf<BeforeSaveCallback>().toList(), [
        first,
        second,
      ]);
    });

    test('a callback for Object applies to every entity', () {
      final log = <String>[];
      final callbacks = DefaultEntityCallbacks([
        PersonSaveCallback(log),
        ObjectWideSaveCallback(log),
      ]);

      callbacks.invokeBeforeSave(const Order('o-1'), 'insert');

      expect(log, ['object:before-save:Order']);
    });

    test('a typed callback only applies to matching entities', () {
      final log = <String>[];
      final callbacks = DefaultEntityCallbacks([PersonSaveCallback(log)]);

      final order = callbacks.invokeBeforeSave(const Order('o-1'), 'insert');
      final person = callbacks.invokeBeforeSave(
        const Person('ada', 36),
        'insert',
      );

      expect(order.id, 'o-1');
      expect(person.name, 'ADA');
      expect(log, ['person:before-save:ada']);
    });

    test('callbacks chain and run in ascending order', () {
      final log = <String>[];
      final callbacks = DefaultEntityCallbacks([
        PersonSaveCallback(log),
        EarlyPersonSaveCallback(log),
      ]);

      final result = callbacks.invokeBeforeSave(
        const Person('ada', 36),
        'update',
      );

      expect(log, ['early:before-save:ada', 'person:before-save:ada']);
      expect(result.name, 'ADA');
      expect(result.age, 37);
    });

    test('each phase invokes its own callbacks', () {
      final log = <String>[];
      final callbacks = DefaultEntityCallbacks([MultiPhaseCallback(log)]);
      const person = Person('ada', 36);

      callbacks.invokeBeforeSave(person, 'insert');
      callbacks.invokeAfterSave(person, 'insert');
      callbacks.invokeBeforeConvert(person);
      callbacks.invokeAfterConvert(person);
      callbacks.invokeAfterLoad(person);

      expect(log, [
        'before-save',
        'after-save',
        'before-convert',
        'after-convert',
        'after-load',
      ]);
    });
  });
}
