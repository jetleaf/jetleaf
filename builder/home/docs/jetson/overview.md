---
title: Jetson object mapping
description: Serialize and deserialize JSON, XML, and YAML with Jetson's ObjectMapper, naming strategies, field annotations, and custom adapters.
---

# Jetson object mapping

**Jetson** is Jetleaf's object mapper. It converts Dart values and objects to JSON, XML, and YAML and back, and is the serializer behind `jetleaf_web` and the generated configuration/metadata tooling.

## How mapping works

`ObjectMapper` is a facade over a registry of adapters keyed by `Class`. Writing asks the registry for an adapter that handles the value's type, applies the naming strategy, and hands the result to a format generator. Reading does the reverse: the declared `Class<T>` selects the adapter, the parser produces a tree, and the adapter constructs the value.

The format is a parameter, not a different mapper. All three share the `ObjectMapper` contract and the generic serializer/deserializer bases, but each has its own adapter base, serialization context, parser, generator and node model. `XmlObjectMapper` and `YamlObjectMapper` are layered on the JSON mapper.

## Add and import

```yaml title="pubspec.yaml"
dependencies:
  jetson: ^2.1.1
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
| `package:jetson/mapper.dart` | The concrete mapper hierarchy: `JetsonObjectMapper`, the abstract JSON/XML/YAML mappers and `AbstractAwareObjectMapper`. |
| `package:jetson/naming_strategy.dart` | Naming strategies. |
| `package:jetson/serialization.dart` | Serialization/deserialization contracts, contexts, feature flags and `BaseSerializer`. |

`ObjectMapper` and `ObjectMapperType` are exported from `package:jetson/jetson.dart`, not from `mapper.dart`.

## The `ObjectMapper`

`ObjectMapper()` returns a `JetsonObjectMapper` that auto-registers standard adapters for primitives, collections, date/time values, `Uri` and `Url`. `JetsonObjectMapper(false)` skips that registration if you want to register everything yourself. The constructor enables `SerializationFeature.WRITE_NULL_MAP_VALUES`, so null values are written by default; disable that feature to omit them.

A `null` value writes as an empty string (`""`) or an empty map (`{}`). When the mapper is registered as a pod, it is context-aware: on initialization it discovers serializers, adapters, generators, the naming strategy and the serialization contexts from the application context.

```dart
final mapper = ObjectMapper();

// Map -> JSON string
final payload = {
  'userName': 'alex_rivers',
  'accountActive': true,
  'retryCount': 3,
};
print(mapper.writeValueAsString(payload));
// {"user_name":"alex_rivers","account_active":true,"retry_count":3}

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

`ObjectMapperType` has three values: `JSON`, `XML`, and `YAML`. XML output wraps the value in an element named after its runtime class. `readValueFromMap` ignores the format for XML and YAML: both read the map as JSON.

| Method | Purpose |
| --- | --- |
| `writeValueAsString(value, [type])` | Serialize to a string in the chosen format. |
| `writeValueAsMap(value, [type])` | Serialize to a map representation. |
| `readValue<T>(data, Class<T>, [type])` | Deserialize from a string. |
| `readValueFromMap<T>(map, Class<T>, [type])` | Deserialize from a map. For XML and YAML this ignores the format and reads JSON. |
| `setNamingStrategy(strategy)` / `getNamingStrategy()` | Change or read property naming. |
| `setSerializationContext(ctx)` / `setDeserializationContext(ctx)` | Replace the format contexts. |
| `enableFeature(name)` / `disableFeature(name)` / `isFeatureEnabled(name)` | Toggle feature flags by name. |
| `registerSerializer(Class, ObjectSerializer)` | Register a serializer for a type. |
| `registerDeserializer(Class, ObjectDeserializer)` | Register a deserializer for a type. |
| `registerAdapter(Class, ObjectSerializationAdapter)` | Register a bidirectional adapter. |
| `getConversionService()` / `getEnvironment()` | Access the mapper's conversion service and environment. |

The format-specific mapper interfaces add `writeValueAsJson`/`Xml`/`Yaml`, `readJsonValue`/`readXmlValue`/`readYamlValue`, `readContentTree`, `readTree`, and generator/parser accessors.

## Naming strategies

The default `ObjectMapper` uses `SnakeCaseNamingStrategy`. Switch to another strategy from `package:jetson/naming_strategy.dart`:

```dart
final mapper = ObjectMapper()..setNamingStrategy(KebabCaseNamingStrategy());

// userName -> user-name
```

| Strategy | `userName` becomes |
| --- | --- |
| `CamelCaseNamingStrategy` | `userName` |
| `SnakeCaseNamingStrategy` | `user_name` |
| `KebabCaseNamingStrategy` | `user-name` |

Snake and kebab case put a separator before every uppercase letter, so acronyms split per letter (`XMLParser` becomes `x_m_l_parser`) and a leading separator is stripped. The reverse transform only folds a separator followed by a lowercase letter, so names like `user__name` do not round-trip perfectly. Naming applies to map keys as well as object fields.

Use the same strategy for both writing and reading; it is applied consistently through mapper configuration.

## Annotating model classes

Jetson annotations customize fields and, for `@FromJson`/`@ToJson`, whole classes without changing the mapper globally:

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

| Annotation | Target and purpose |
| --- | --- |
| `@JsonField({name, ignore, required, defaultValue})` | Field. `name` renames on write only; reads use the naming strategy. `required` rejects a present `null`, not a missing key, and `defaultValue` takes precedence over it. `ignore` excludes the field. |
| `@JsonIgnore()` | Field. Excludes it from serialization and deserialization. |
| `@FromJson(creator)` | Class. Registers `T Function(Map<String, Object>)` to construct instances. |
| `@ToJson(converter)` | Class. Registers `Map<String, Object> Function(Object)` to convert instances. |
| `@JsonCreator()` | Constructor. Marks it as the creation path. |
| `@JsonOutput()` | Method. Marks a zero-argument method as a serialized property. Getters are not targeted. |
| `@JsonConverter({converter, type})` | Field/getter/setter. Per-field custom serializer or deserializer; honored by the JSON adapter only. |

Annotations are read at runtime from reflected metadata (`ReflectableAnnotation` plus `Class.getDirectAnnotation`), not generated at build time. The JSON adapter honors `@JsonField`, `@JsonIgnore`, `@ToJson`, `@JsonOutput` and `@JsonConverter`; the XML and YAML adapters do not read field annotations.

### `fromJson` and `toJson` conventions

For classes that manage their own mapping, define static `fromJson`/`toJson` helpers and point `@FromJson`/`@ToJson` at them from the class:

```dart
@FromJson(Store.from)
@ToJson(Store.to)
class Store {
  final String id;
  final String name;

  const Store({required this.id, required this.name});

  static Store from(Map<String, Object> json) => Store(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
      );

  static Map<String, Object> to(Object value) {
    final store = value as Store;
    return {'id': store.id, 'name': store.name};
  }
}
```

The signatures are fixed: the creator is `T Function(Map<String, Object>)` and the converter is `Map<String, Object> Function(Object)`. Without the annotations, Jetson still uses an instance `toJson()` method and a static `fromJson(Map)` method when they exist. A class implementing `ToJsonFactory` with a `toJson()` method is also serialized through it.

When constructing an instance, `JetsonUtils.construct` tries, in order: `@FromJson`, a `@JsonCreator` constructor, a static `fromJson`, any static factory that accepts one map, then an annotated or default constructor, filling absent parameters with their defaults.

## Custom serializers and adapters

For types that need logic beyond fields and naming, register a serializer, deserializer or adapter on the mapper. The contracts live in `package:jetson/serialization.dart`; `JsonGenerator` and `JsonParser` come from `package:jetson/json.dart`.

```dart
final class MoneySerializer implements JsonSerializer<Money> {
  const MoneySerializer();

  @override
  bool canSerialize(Class type) => type == Class<Money>();

  @override
  Class<Money> toClass() => Class<Money>();

  @override
  void serialize(
    Money value,
    JsonGenerator generator,
    JsonSerializationContext context,
  ) {
    generator.writeNumber(value.cents);
  }
}

final mapper = ObjectMapper()
  ..registerSerializer(Class<Money>(), const MoneySerializer());
```

`JsonSerializer` is an interface, so implement it, and implement the `canSerialize`/`toClass` members it inherits as well as `serialize`.

### Contracts

| Type | Key members |
| --- | --- |
| `ObjectSerializer<T, G, C>` | `canSerialize(Class)`, `supportsContext(SerializationContext)`, `serialize(value, generator, context)` |
| `ObjectDeserializer<T, P, C>` | `canDeserialize(Class)`, `supports(DeserializationContext)`, `T? deserialize(parser, context, Class toClass)` |
| `ObjectSerializationAdapter<T, G, P, DC, SC>` | Both sides in one type |
| `BaseSerializer` | `getNamingStrategy()`, `getConversionService()`, `getEnvironment()` |
| `SerializationContext<G>` | `findSerializerForType(Class)`, `getObjectMapper()`, `serialize(object, generator)` |
| `DeserializationContext<P>` | `findDeserializerForType(Class)`, `getObjectMapper()`, `deserialize<T>(parser, Class<T>)` |

Each format specializes these: `JsonSerializer` / `JsonDeserializer` / `JsonSerializationAdapter` with `JsonSerializationContext` / `JsonDeserializationContext`, and the equivalent `Xml*` and `Yaml*` types.

Register on the mapper with `registerSerializer(Class, ObjectSerializer)`, `registerDeserializer(Class, ObjectDeserializer)` or `registerAdapter(Class, ObjectSerializationAdapter)`. When resolving, the context checks a direct type match first, then each registered serializer's `canSerialize`, then type equivalence, and finally falls back to a generated Dart adapter.

Standard adapters already handle:

- `String`, `int`, `double`, `bool`, `num`
- `List`, `Set`, `Map`
- `DateTime`, `ZonedDateTime`, `LocalDateTime`, `LocalDate`, `Duration`
- `Uri` and `Url`
- Dart objects with `toJson`/`fromJson` conventions or annotated fields

There is no built-in enum adapter; enums go through the generic Dart adapter.

### Feature flags

`SerializationFeature` (`INDENT_OUTPUT`, `WRITE_NULL_MAP_VALUES`, `FAIL_ON_EMPTY`, `ORDER_MAP_ENTRIES_BY_KEYS`, `WRITE_DATES_AS_TIMESTAMPS`, `WRAP_ROOT_VALUE`) and `DeserializationFeature` (`FAIL_ON_UNKNOWN_PROPERTIES`, `ALLOW_COMMENTS`, `ALLOW_SINGLE_QUOTES`, `FAIL_ON_MISSING_CREATOR_PROPERTIES`, `ACCEPT_EMPTY_STRINGS_AS_NULL`, `ADJUST_DATES_TO_CONTEXT_TIME_ZONE`) are toggled by name:

```dart
mapper.enableFeature(SerializationFeature.INDENT_OUTPUT.name);
mapper.disableFeature(DeserializationFeature.FAIL_ON_UNKNOWN_PROPERTIES.name);
mapper.isFeatureEnabled(SerializationFeature.WRITE_NULL_MAP_VALUES.name);
```

`WRITE_NULL_MAP_VALUES` is enabled by default. Timezone and indentation are configured through `ObjectMapper.TIMEZONE_PROPERTY` (`jetson.timezone`) and `ObjectMapper.INDENT_SIZE` (`jetson.pretty-print.indent-size`).

## Format layers

The mapper is the high-level API. Under it, each format has a parser, a generator and its own node tree.

| Format | Parser | Generator | Node root |
| --- | --- | --- | --- |
| JSON | `StringJsonParser(String json)` | `StringJsonGenerator({pretty = false, indentSize = 2})` | `JsonNode` (`JsonMapNode`, `JsonArrayNode`, `JsonTextNode`, `JsonNumberNode`, `JsonBooleanNode`, `JsonNullNode`) |
| XML | `StringXmlParser(content)` | `StringXmlGenerator({pretty = false, indentSize = 2})` | `XmlNode` (`XmlElementNode`, `XmlTextNode`) |
| YAML | `StringYamlParser(input)` | `StringYamlGenerator({indentSize = 2})` | `YamlNode` (`YamlMappingNode`, `YamlSequenceNode`, `YamlScalarNode`) |

The three node hierarchies are separate; the shared contract is `Node<T>.toObject()`. Format-specific mapper interfaces (`JsonObjectMapper`, `XmlObjectMapper`, `YamlObjectMapper`) add methods such as `writeValueAsJson`, `readJsonValue`, `readContentTree` and `readTree`.

### Validation and errors

`JsonValidator` has static helpers only and cannot be instantiated:

```dart
JsonValidator.validateJsonString(text);
JsonValidator.validateJsonMap(map);
JsonValidator.isHtml(text);
JsonValidator.isPlainText(text);
```

`StringJsonParser` validates before decoding, so malformed JSON throws `MalformedJsonException`. JSON errors do not expose a line or column. YAML is the opposite: `YamlException` carries a `YamlPosition` with a line and column, and syntax problems throw `YamlSyntaxException`. XML parsing does not report errors; an unexpected token throws `IllegalObjectTokenException` when the tree is built.

Generators throw `ObjectGeneratorException` if you call `toString()` with an unclosed object or array, and calling it twice returns an empty second result.

### XML specifics

`XmlElementNode.toObject()` emits attributes under `@attributes` and text under `#text`, collapses a single text child, and turns repeated child names into a `List`. `readXmlTree` reads only the first root element. The parser is intentionally simple: it does not decode entities, does not support self-closing tags, and does not validate matching tags or a single root.

### YAML specifics

The YAML parser supports block and flow collections, anchors and aliases, tags, block scalars with chomping, and multi-document token streams. Two limits matter:

- The tree builder does not handle document markers or `ALIAS`, so anchors work at the token level but not through `readYamlTree`.
- Every scalar comes out as a `String`, so `age: 30` becomes `"30"`, not the number `30`.

## Using Jetson as a web serializer

When `jetleaf_web` is on the classpath, its `Jetson2HttpMessageConverter` uses Jetson to serialize controller return values for `application/json`. You usually do not construct a mapper manually in controllers. To customize JSON output globally, register your own `ObjectMapper` pod or configure the converter through `WebConfigurer.configureMessageRegistry`.

## Handling errors

Malformed input raises Jetson mapping exceptions. Let them propagate in service code, or catch and wrap them into a domain exception:

```dart
try {
  final draft = mapper.readValue<CreateUser>(body, Class<CreateUser>());
} on RuntimeException catch (error) {
  // BadRequestException comes from jetleaf_web.
  throw BadRequestException('Malformed payload: ${error.message}');
}
```

Do not include raw parser output or stack traces in user-facing errors.

## When mapping fails

| Symptom | Cause | Fix |
| --- | --- | --- |
| A mapping exception on valid JSON | The target type does not match the payload | Align the model and the payload |
| Fields are missing after reading | The naming strategy differs between write and read | Use the same strategy on both |
| An enum is not converted as expected | There is no built-in enum adapter | Serialize it as a string or register a custom adapter |
| A date is shifted | Format or timezone | Serialize ISO-8601 in UTC |
| A custom adapter is ignored | It is not registered for the target `Class<T>` | Register it on the mapper |
| A stack trace reaches the client | The raw exception was returned | Wrap it in a `BadRequestException` |
| Serialization loops forever | A circular object graph | Break the cycle or use a DTO |
