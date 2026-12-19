---
title: Jetson object mapping
description: Serialize and deserialize JSON, XML, and YAML with Jetson's ObjectMapper, naming strategies, field annotations, and custom adapters.
---

# Jetson object mapping

**Jetson** is Jetleaf's object mapper. It converts Dart values and objects to JSON, XML, and YAML and back, and is the serializer behind `jetleaf_web`, JWT claims, and the generated configuration/metadata tooling.

## How mapping works

`ObjectMapper` is a facade over a registry of adapters keyed by `Class<T>`. Writing asks the registry for an adapter that handles the value's type, applies the naming strategy, and hands the result to a format generator. Reading does the reverse: the declared `Class<T>` selects the adapter, the parser produces a tree, and the adapter constructs the value.

The format is a parameter, not a different mapper. JSON, XML and YAML share the adapter model and differ in the parser and generator.

## Add and import

```yaml title="pubspec.yaml"
dependencies:
  jetson: ^2.1.2
```

```dart
import 'package:jetson/jetson.dart';
```

The main library re-exports sub-libraries for targeted imports:

| Import | Contents |
| --- | --- |
| `package:jetson/jetson.dart` | Full API. |
| `package:jetson/json.dart` | JSON types, parser, generator, adapters. |
| `package:jetson/xml.dart` | XML mapper and parser/generator. |
| `package:jetson/yaml.dart` | YAML mapper and parser/generator. |
| `package:jetson/mapper.dart` | `ObjectMapper` and `ObjectMapperType`. |
| `package:jetson/naming_strategy.dart` | Naming strategies. |
| `package:jetson/serialization.dart` | Serialization/deserialization contracts and adapters. |

## The `ObjectMapper`

`ObjectMapper()` returns a `JetsonObjectMapper` that auto-registers standard adapters for primitives, collections, dates, and DOM-like values.

```dart
final mapper = ObjectMapper();

// Map -> JSON string
final payload = {
  'userName': 'alex_rivers',
  'accountActive': true,
  'retryCount': 3,
};
print(mapper.writeValueAsString(payload));
// {"userName":"alex_rivers","accountActive":true,"retryCount":3}

// JSON string -> Map
final decoded = mapper.readValue<Map<String, dynamic>>(
  '{"name":"Ada","age":36}',
  Class<Map<String, dynamic>>(),
);

// Object -> Map
final valueMap = mapper.writeValueAsMap(payload);

// Map -> Object
final restored = mapper.readValueFromMap<Map<String, dynamic>>(
  valueMap,
  Class<Map<String, dynamic>>(),
);
```

### Why `Class<T>`

Dart does not need mirrors here, because the caller already knows the type. `readValue` takes a `Class<T>` because the target type cannot be recovered from a JSON string. Jetleaf's generated type metadata provides `Class<T>` without reflection, which is the same reason the container asks for explicit types.

### Choosing a format

Serialization methods accept an optional `ObjectMapperType`:

```dart
final mapper = ObjectMapper();

final json = mapper.writeValueAsString(order, ObjectMapperType.JSON);
final xml = mapper.writeValueAsString(order, ObjectMapperType.XML);
final yaml = mapper.writeValueAsString(order, ObjectMapperType.YAML);

final fromXml = mapper.readValue<Order>(xml, Class<Order>(), ObjectMapperType.XML);
final fromYaml = mapper.readValue<Order>(yaml, Class<Order>(), ObjectMapperType.YAML);
```

`ObjectMapperType` has three values: `JSON`, `XML`, and `YAML`.

| Method | Purpose |
| --- | --- |
| `writeValueAsString(value, [type])` | Serialize to a string in the chosen format. |
| `writeValueAsMap(value, [type])` | Serialize to a map representation. |
| `readValue<T>(data, Class<T>, [type])` | Deserialize from a string. |
| `readValueFromMap<T>(map, Class<T>, [type])` | Deserialize from a map. |
| `setNamingStrategy(strategy)` | Change property naming for subsequent writes and reads. |

## Naming strategies

By default field names are preserved. Switch to a strategy in `package:jetson/naming_strategy.dart`:

```dart
final mapper = ObjectMapper()..setNamingStrategy(SnakeCaseNamingStrategy());

// userName -> user_name
```

| Strategy | `userName` becomes |
| --- | --- |
| `CamelCaseNamingStrategy` | `userName` |
| `SnakeCaseNamingStrategy` | `user_name` |
| `KebabCaseNamingStrategy` | `user-name` |

Use the same strategy for both writing and reading; it is applied consistently through mapper configuration.

## Annotating model classes

Jetson annotations customize fields without changing the mapper globally:

```dart
import 'package:jetson/jetson.dart';

class User {
  @JsonField(name: 'user_name')
  final String userName;

  @JsonField(required: true)
  final String email;

  @JsonIgnore()
  final String passwordHash;

  @JsonField(defaultValue: 'member')
  final String role;

  const User({
    required this.userName,
    required this.email,
    required this.passwordHash,
    this.role = 'member',
  });
}
```

| Annotation | Options and purpose |
| --- | --- |
| `@JsonField({name, ignore, required, defaultValue})` | Renames a field, marks required fields, supplies a default, or ignores it. |
| `@JsonIgnore()` | Excludes a field from serialization and deserialization. |
| `@FromJson(creator)` | Registers a factory function `T Function(Map<String, Object>)` used to construct instances. |
| `@ToJson(converter)` | Registers a function that converts an instance to a map. |
| `@JsonCreator()` | Marks a constructor or factory as the creation path. |
| `@JsonOutput()` | Marks a method or getter as a serialized property. |

### `fromJson` and `toJson` conventions

For classes that manage their own mapping, define a `fromJson` factory or a `toJson` method. Use `@FromJson` and `@ToJson` to tell Jetson which functions to call:

```dart
class Store {
  final String id;
  final String name;

  const Store({required this.id, required this.name});

  @FromJson(Store.from)
  factory Store.from(Map<String, Object> json) => Store(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
      );

  @ToJson(Store.to)
  Map<String, Object?> toJsonValue() => {'id': id, 'name': name};
}
```

Jetleaf's generated SDK and configuration registries already expose this pattern. `Store.from` and `Store.to` are static methods referenced by the annotations.

## Custom serializers and adapters

For types that need logic beyond fields and naming, register an adapter on the mapper. Serialization contracts use `JsonGenerator`, `JsonParser`, and the serialization contexts defined in `package:jetson/serialization.dart`.

```dart
final class MoneySerializer extends JsonSerializer<Money> {
  const MoneySerializer();

  @override
  void serialize(
    Money value,
    JsonGenerator generator,
    JsonSerializationContext context,
  ) {
    generator.writeNumber(value.cents);
  }
}
```

Adapters typically extend `JsonSerializationAdapter<T>` (or implement `JsonSerializer<T>` / `JsonDeserializer<T>`), and are registered for the target `Class<T>`. Standard adapters already handle:

- `String`, `int`, `double`, `bool`, `num`
- `List`, `Set`, `Map`
- `DateTime` and time values
- `Enum` values
- Dart objects with `toJson`/`fromJson` conventions or annotated fields

Use custom serializers/deserializers (or a bidirectional adapter) for domain types, and register them with the mapper for the target type.

## Using Jetson as a web serializer

When `jetleaf_web` is on the classpath, its `Jetson2HttpMessageConverter` uses Jetson to serialize controller return values for `application/json`. You usually do not construct a mapper manually in controllers. To customize JSON output globally, register your own `ObjectMapper` pod or configure the converter through `WebConfigurer.configureMessageRegistry`.

## Handling errors

Malformed input raises Jetson mapping exceptions. Let them propagate in service code, or catch and wrap them into a domain exception:

```dart
try {
  final draft = mapper.readValue<CreateUser>(body, Class<CreateUser>());
} on Exception catch (error) {
  throw BadRequestException('Malformed payload: ${error.message}');
}
```

Do not include raw parser output or stack traces in user-facing errors.

## When mapping fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| A mapping exception on valid JSON | The target type does not match the payload | Align the model and the payload |
| Fields are missing after reading | The naming strategy differs between write and read | Use the same strategy on both |
| An enum fails to parse | The name is unknown | Handle unknown values explicitly |
| A date is shifted | Format or timezone | Serialize ISO-8601 in UTC |
| A custom adapter is ignored | It is not registered for the target `Class<T>` | Register it on the mapper |
| A stack trace reaches the client | The raw exception was returned | Wrap it in a `BadRequestException` |
| Serialization loops forever | A circular object graph | Break the cycle or use a DTO |
