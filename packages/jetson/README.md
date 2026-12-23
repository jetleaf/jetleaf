<div align="center">

# jetson

**Object mapping and serialization for Jetleaf: JSON, XML, and YAML.**

[![pub package](https://img.shields.io/pub/v/jetson.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetson)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetson` converts Dart objects and collections to and from JSON, XML, and YAML. It provides a single `ObjectMapper` entry point, naming strategies, field annotations, streaming generators and parsers, a JSON node tree, and strict JSON validation. It targets AOT compilation and uses compiled constructors and field extractors instead of runtime reflection.

## Features

- **Three formats** — JSON, XML, and YAML through `ObjectMapperType.JSON` / `XML` / `YAML`.
- **Object mapping** — `writeValueAsString`, `writeValueAsMap`, `readValue<T>`, and `readValueFromMap<T>` with `Class<T>` type tokens.
- **Format-specific APIs** — `JsonObjectMapper`, `XmlObjectMapper`, and `YamlObjectMapper` expose `writeValueAsJson`, `readJsonValue`, `writeValueAsXml`, `readXmlValue`, `writeValueAsYaml`, `readYamlValue`, and content-tree readers.
- **Naming strategies** — `SnakeCaseNamingStrategy` (the default), `KebabCaseNamingStrategy`, and `CamelCaseNamingStrategy`, settable with `setNamingStrategy`.
- **Field annotations** — `@JsonField`, `@JsonIgnore`, `@JsonCreator`, `@JsonOutput`, `@JsonConverter`, `@FromJson`, and `@ToJson`.
- **Features** — `SerializationFeature` and `DeserializationFeature` toggled by name with `enableFeature` / `disableFeature`.
- **JSON tree** — `JsonNode` implementations (`JsonMapNode`, `JsonArrayNode`, `JsonTextNode`, `JsonNumberNode`, `JsonBooleanNode`, `JsonNullNode`).
- **Validation** — `JsonValidator.validateJsonString` and `validateJsonMap` reject malformed or non-JSON-compatible data.
- **Streaming** — `StringJsonGenerator` / `StringJsonParser`, with XML and YAML counterparts.

## Installation

```yaml
dependencies:
  jetson: ^2.1.1
```

```sh
dart pub get
```

```dart
import 'package:jetson/jetson.dart';
```

Import `package:jetson/json.dart`, `xml.dart`, `yaml.dart`, `mapper.dart`, `serialization.dart`, or `naming_strategy.dart` for a scoped surface.

## Quick Start

```dart
import 'package:jetson/jetson.dart';

void main() {
  final mapper = ObjectMapper(); // JetsonObjectMapper

  final payload = {
    'userName': 'alex_rivers',
    'accountActive': true,
    'retryCount': 3,
  };

  final json = mapper.writeValueAsString(payload);
  print(json);

  final decoded = mapper.readValue(
    '{"email":"ada@example.dev","address":{"city":"Denver"}}',
    Class<Map<String, dynamic>>(),
  );
  print(decoded['address']['city']); // Denver
}
```

`Class<T>` comes from `jetleaf_core`. For plain `Map` targets no DTO registry is involved.

## Core Concepts

### Mapper

`ObjectMapper()` is a factory that returns `JetsonObjectMapper`. The interface also defines:

```dart
String writeValueAsString(Object? value, [ObjectMapperType mapWith = ObjectMapperType.JSON]);
Map<String, dynamic> writeValueAsMap(Object? value, [ObjectMapperType mapWith = ObjectMapperType.JSON]);
T readValue<T>(String data, Class<T> type, [ObjectMapperType mapWith = ObjectMapperType.JSON]);
T readValueFromMap<T>(Map<String, dynamic> map, Class<T> type, [ObjectMapperType mapWith = ObjectMapperType.JSON]);
void setNamingStrategy(NamingStrategy strategy);
void enableFeature(String featureName);
void disableFeature(String featureName);
bool isFeatureEnabled(String featureName);
```

`JetsonObjectMapper` also offers `getNamingStrategy()`, `writeValueAsJson`, `readJsonValue`, `writeValueAsXml`, `readXmlValue`, `writeValueAsYaml`, `readYamlValue`, and content-tree readers.

### Naming strategies

A `NamingStrategy` maps Dart names to output names and back (`toJsonName`, `toDartName`). The default is snake case.

```dart
final mapper = ObjectMapper();

mapper.setNamingStrategy(SnakeCaseNamingStrategy()); // userName → user_name (default)
mapper.setNamingStrategy(KebabCaseNamingStrategy()); // userName → user-name
mapper.setNamingStrategy(CamelCaseNamingStrategy()); // userName → userName
```

### Annotations

| Annotation | Target | Purpose |
|:---|:---|:---|
| `@JsonField({name, ignore, required, defaultValue})` | Field | Rename, ignore, require, or default a field |
| `@JsonIgnore()` | Field, getter, setter | Exclude from both directions |
| `@JsonCreator()` | Constructor | Mark the deserialization constructor |
| `@JsonOutput()` | Method | Mark a serialization method |
| `@JsonConverter({type, converter})` | Type | Attach a converter |
| `@FromJson<T>()` / `@ToJson()` | Members | Custom conversion hooks |

### JSON nodes

`readContentTree(content)` parses a JSON document into a `JsonNode`. Nodes expose `isObject()`, `isArray()`, `isTextual()`, `isNumber()`, `isBoolean()`, `isNull()`, and `toObject()`.

## Examples

### Format-specific mapping

```dart
final mapper = ObjectMapper();

final yaml = mapper.writeValueAsString(
  {'title': 'Dart Guide', 'year': 2024},
  ObjectMapperType.YAML,
);

final back = mapper.readValue(
  yaml,
  Class<Map<String, dynamic>>(),
  ObjectMapperType.YAML,
);

final xml = mapper.writeValueAsString(
  {'title': 'Dart Guide'},
  ObjectMapperType.XML,
);
```

Use `writeValueAsXml` / `readXmlValue` and `writeValueAsYaml` / `readYamlValue` when you want the format-specific methods.

### Inspect a JSON tree

```dart
final mapper = JetsonObjectMapper();
final node = mapper.readContentTree('{"users":[{"id":1,"name":"Alice"}]}');

print(node.isObject()); // true
final map = node.toObject() as Map<String, dynamic>;
final users = map['users'] as List<dynamic>;
print(users.first['name']); // Alice
```

### Validate JSON before parsing

```dart
import 'package:jetson/jetson.dart';

JsonValidator.validateJsonString('{"name":"Alice","age":30}'); // OK

try {
  JsonValidator.validateJsonString('{"name":"Alice""age":30}');
} on MalformedJsonException {
  print('malformed JSON');
}

JsonValidator.validateJsonMap({'key': 'value', 'number': 42});
```

### Configure features

```dart
final mapper = ObjectMapper();

mapper.enableFeature(SerializationFeature.INDENT_OUTPUT.name);
mapper.enableFeature(DeserializationFeature.FAIL_ON_UNKNOWN_PROPERTIES.name);

if (mapper.isFeatureEnabled(SerializationFeature.WRITE_NULL_MAP_VALUES.name)) {
  mapper.disableFeature(SerializationFeature.WRITE_NULL_MAP_VALUES.name);
}
```

### DTO annotations

```dart
class Employee {
  @JsonField(name: 'emp_id')
  final String id;

  final String name;

  @JsonIgnore()
  final String? internalNotes;

  Employee({required this.id, required this.name, this.internalNotes});
}
```

## Caveats and Limitations

- **Default naming strategy is snake case.** Call `setNamingStrategy(CamelCaseNamingStrategy())` if you want field names unchanged.
- **Rich DTO mapping needs the generated registry.** Round-tripping into custom classes relies on `jetleaf_tools` (`jl build`) to supply constructor and field metadata in AOT builds. Plain maps, lists, and scalars work without it.
- **Null fields are written by default.** `SerializationFeature.WRITE_NULL_MAP_VALUES` is enabled by default since 2.1.0; disable it to omit nulls.
- **The JSON node API is a tree of values, not a path query language.** There is no `get('key')` navigation on `JsonNode`; call `toObject()` or navigate the resulting map/list.
- **Field annotations are metadata.** They affect mapping only when the mapper processes the class through the registry.
- **XML and YAML have their own shape.** XML maps keys to child elements and YAML supports multi-document input, so output is not byte-for-byte identical to the JSON form. Round-trip the format you deploy.
- **Feature names are strings.** `enableFeature` / `disableFeature` take the enum's `.name`; an unknown name is not applied.

## Testing

```sh
dart test
```

The suite covers exceptions, the mapper, JSON nodes and validation, naming strategies, string JSON generation and parsing, YAML parsing, and XML.

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Jetson documentation | [jetleaf.hapnium.com/docs/jetson](https://jetleaf.hapnium.com/docs/jetson) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
