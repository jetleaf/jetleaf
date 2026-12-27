---
title: Type conversion
description: How Jetleaf converts values between types with ConversionService, converters, and the registry.
---

# Type conversion

Jetleaf receives most values as text: HTTP query parameters, path
segments, headers, and property files all arrive as strings. The rest of
the framework needs typed values instead: `int` ports, `Duration`
timeouts, enums, `DateTime`s, and your own domain objects. The type
conversion subsystem bridges the two.

The entry point is `ConversionService`. You meet it in three places: a
request parameter is converted before a controller method runs, a
configuration value is converted before it is assigned to a field, and
a serializer converts a value before writing it. This page explains the
contracts, the built-in converters, and how to register your own.

## Where conversion happens

A conversion is always the same shape: a source value, a declared source
type (often inferred), and a target type. The caller asks the service,
the service finds a converter, and the converter returns a value of the
target type.

```mermaid
flowchart LR
  A["HTTP query: String"] --> B["MethodArgumentResolver"]
  B --> C["PodFactory ConversionService"]
  C --> D["Converter lookup"]
  D --> E["Controller parameter: typed"]
```

The diagram shows one request parameter travelling from the wire to a
typed controller parameter.

Three framework paths route values through a conversion service:

- **Web requests.** A resolver produces a raw value, usually a
  `String`. `DefaultMethodArgumentResolverManager` then reads the
  parameter's declared type and calls
  `getPodFactory().getConversionService().convert(value, type)` when the
  value is not already an instance of that type. A failure is wrapped in
  `InvalidArgumentException`.
- **Configuration and injection.** `@Value` fields and parameters are
  resolved from the environment as strings, then converted to the
  declared field or parameter type by the autowired pod processor.
  `@ConfigurationProperty` classes are bound field by field, and each
  value is converted through the pod factory's service in
  `ConfigurationPropertiesBinder`.
- **Serialization.** Jetson's object mappers and (de)serialization
  contexts expose `getConversionService()` and use it for primitive and
  enum coercion while reading and writing JSON, XML and YAML.

## The services in an application

There is no single conversion service in a running application. Several
owners each construct one, and they are separate instances unless you
connect them.

| Accessor | What it is | Used by |
| --- | --- | --- |
| `context.getConversionService()` | A `DefaultConversionService` created by the `ApplicationContext` constructor | Jetson mappers, code that holds the context |
| `context.getPodFactory().getConversionService()` | A separate `DefaultConversionService` created by the pod factory | Web argument conversion, `@Value`, configuration binding, `ConversionServiceAware` |
| `context.getEnvironment().getConversionService()` | Created lazily by the environment's `AbstractPropertyResolver` | Placeholder and property resolution |
| Pod `jetleaf.internal.conversionService` | An `ApplicationConversionService`; runs every `ConversionServiceConfigurer` | Code that resolves that pod explicitly |
| `DefaultConversionService.getCommonInstance()` | A lazily created process-wide instance | `AbstractPropertyResolver` when no service is set, manual code |

The context and the pod factory each call `DefaultConversionService()`
during construction, so they hold two different objects even though both
contain the same built-in converters. Register a converter on the
instance the consumer you care about actually reads. For a web handler,
that is the pod factory's instance.

`ApplicationConversionService` is registered as an infrastructure pod
under `AbstractApplicationContext.JETLEAF_CONVERSION_SERVICE_POD_NAME`
(`"jetleaf.internal.conversionService"`). During pod factory
initialization, `completePodFactoryInitialization` checks for a pod
named `AbstractApplicationContext.CONVERSION_SERVICE_POD_NAME`
(`"conversionService"`) of type `ConversionService`; if one exists, the
pod factory replaces its own service with it. No such pod exists by
default, which is why the pod factory keeps its `DefaultConversionService`.

## API reference

Every type in this API reference is exported from
`package:jetleaf_core/convert.dart` except the `lang` types it builds on
(`Class`, `UriValidator`, `Comparator`, `PackageIdentifier`) and the
exceptions' base class, which come from `package:jetleaf_core/lang.dart`.

### ConversionService

```dart
abstract class ConversionService {
  bool canConvert(Class? sourceType, Class targetType);

  T? convert<T>(Object? source, Class<T> targetType, [String? qualifiedName]);

  Object? convertTo<T>(Object? source, Class targetType, [Class? sourceType]);
}
```

| Method | Behavior |
| --- | --- |
| `canConvert` | Returns `true` when `sourceType` is `null`. Otherwise reports whether a converter (or a no-op bypass) exists for the pair. |
| `convert` | Resolves the source type, delegates to `convertTo`, and casts the result to `T`. `qualifiedName`, when given, is parsed with `Class.fromQualifiedName` and wins over the runtime type of `source`. |
| `convertTo` | The untyped form. Accepts an explicit source type and returns `Object?`. The type parameter `T` is declared but not used to shape the return. |

`convert` casts with `as T`. A converter that returns an object of the
wrong type therefore raises a `TypeError` at the cast, not a
`ConversionException`.

### ConfigurableConversionService

```dart
abstract class ConfigurableConversionService
    implements ConversionService, ListableConverterRegistry {}
```

This is the type `SimpleConversionService` implements. It combines
"can perform conversions" with "can register converters".

### ConverterRegistry and ListableConverterRegistry

```dart
abstract interface class ConverterRegistry {
  const ConverterRegistry();

  void addConverter<S, T>(Converter<S, T> converter,
      {Class<S>? sourceType, Class<T>? targetType});

  void addPairedConverter(PairedConverter converter);

  void addConverterFactory(ConverterFactory<dynamic, dynamic> converterFactory);

  void addNullSourceConverter(GenericNullConverter converter);

  void addUriValidator(UriValidator validator);

  void remove(Class<dynamic> sourceType, Class<dynamic> targetType);

  void removeNullSourceConverter(GenericNullConverter converter);

  void removeUriValidator(UriValidator validator);
}

abstract class ListableConverterRegistry extends ConverterRegistry {
  const ListableConverterRegistry();

  List<UriValidator> getUriValidators();
}
```

| Method | Behavior |
| --- | --- |
| `addConverter` | With both `sourceType` and `targetType`, wraps the converter in an adapter for that pair. With neither, infers the pair from the converter's generic arguments. With exactly one, it registers nothing. |
| `addPairedConverter` | Registers a converter that may declare several pairs, or none when it is conditional. Invalidates the lookup cache. |
| `addConverterFactory` | Infers `S` and `R` from the factory's generic arguments and registers a factory adapter for `S -> R`. |
| `addNullSourceConverter` | Appends to the null-source list. See the caveat below. |
| `addUriValidator` | Appends to the registry's validator list, which the built-in `String -> Uri` converter reads. |
| `remove` | Removes all converters registered for the pair. `DefaultConversionService` overrides this to restore the built-ins instead. |
| `getUriValidators` | Returns the live validator list, not a copy. Adding to it affects the existing `StringToUriConverter`. |

Type inference for `addConverter` and `addConverterFactory` tries, in
order: superclass type arguments, the parameterized interface type
arguments, superclass type parameters, then the reified generic
arguments of the converter itself. When the runtime types are erased,
pass `sourceType` and `targetType` explicitly.

### Converter contracts

```dart
abstract interface class Converter<S, T> implements PackageIdentifier {
  T convert(S source);
}

abstract interface class ConverterFactory<S, R> implements PackageIdentifier {
  Converter<S, T>? getConverter<T>(Class<T> targetType);
}

abstract interface class PairedConverter implements PackageIdentifier {
  Set<ConvertiblePair>? getConvertibleTypes();

  Object? convert<T>(Object? source, Class sourceType, Class targetType);
}

abstract interface class ConditionalConverter {
  bool matches(Class sourceType, Class targetType);
}

abstract interface class GenericNullConverter extends ConditionalConverter {
  Object? convert(Class? sourceType, Class targetType);
}

abstract class PairedConditionalConverter
    extends PairedConverter implements ConditionalConverter {}
```

| Contract | Use it when |
| --- | --- |
| `Converter<S, T>` | One source type, one target type. The usual choice. |
| `ConverterFactory<S, R>` | One source type and a family of targets under `R`. The registry asks `getConverter` for the requested target at conversion time. |
| `PairedConverter` | One object handles several fixed pairs, or matches pairs at runtime. `getConvertibleTypes` may return `null` only if the converter is also conditional. |
| `ConditionalConverter` | You want to decide applicability at runtime from the source and target `Class`es. |
| `GenericNullConverter` | You want to control what `null` becomes for a pair. |

`Converter`, `ConverterFactory` and `PairedConverter` implement
`PackageIdentifier`, so each needs `String getPackageName()`. The
internal `CommonConverter` base classes supply `PackageNames.CONVERT`,
but they live in `helpers/_commons.dart`, which the public barrel does
not export. Implement the interface directly and return your own package
name.

`PairedConditionalConverter.matches` defaults to
`getConvertibleTypes()?.contains(ConvertiblePair(sourceType, targetType)) ?? false`.

`GenericNullConverter` overrides `==` and `hashCode` so two instances of
the same runtime type compare equal. That is what lets
`removeNullSourceConverter` find an equivalent instance.

### ConversionServiceFactory

```dart
final class ConversionServiceFactory {
  static void registerConverters(
      Set<dynamic>? converters, ConverterRegistry registry);
}
```

Bulk registration. Each object is tested in this order: `PairedConverter`,
`Converter`, `ConverterFactory`. The first match wins, so an object that
implements both `PairedConverter` and `Converter` is registered as paired.
Anything else raises `IllegalArgumentException`. A `null` set is a no-op.

### ConvertiblePair

```dart
final class ConvertiblePair {
  final Class sourceType;
  final Class targetType;

  ConvertiblePair(this.sourceType, this.targetType);

  Class getSourceType();
  Class getTargetType();
  ConvertiblePair reverse();
}
```

Equality compares the base type names with generic arguments stripped, so
`Class<List<int>>` and `Class<List>` are the same pair key.
`hashCode` is `Object.hash` of those base names. `toString` prints
`Pair[(source:Type) -> (target:Type)]`.

### ConversionUtils

```dart
abstract class ConversionUtils {
  static Object? invoke<T>(PairedConverter converter, Object? source,
      Class sourceType, Class targetType);

  static bool canConvert(Class? source, Class? target,
      ConversionService conversionService);

  static Class getEnumType(Class? targetType);
}
```

| Method | Behavior |
| --- | --- |
| `invoke` | Calls `converter.convert<T>`. A `ConversionFailedException` or `ConversionException` is rethrown. Any other `Exception` or `Error` becomes a `ConversionFailedException` carrying the original as `point`. |
| `canConvert` | Returns `true` when target or source is `null`, when the service can convert, or when `source.isInstance(target)` returns `true`. |
| `getEnumType` | Walks the superclass chain until it finds an enum. It relies on an `assert`, so a non-enum input fails with an assertion in checked mode and a null-check error in production. |

### ConversionAdapterUtils

```dart
final class ConversionAdapterUtils {
  static Object getMapResult(Class targetType, Map<Object, Object> targetMap);
  static Object getSetResult(Class targetType, Set<Object> targetSet);
  static Object getListResult(Class targetType, List<Object> targetList);
}
```

These adapt a loosely typed collection to the requested target type by
reading `keyType()` and `componentType()` from the `Class` and calling the
matching `AdaptableMap`, `AdaptableSet` or `AdaptableList` adapter. They
cover Dart core types, Jetleaf `lang` types and time types. When the
element type is a user type, they fall back to
`MaterializedLibrary.lookupTypeReifier`. For maps they also special-case
`HashMap` and `LinkedHashMap` targets. They are used by the collection and
map converters, and you can call them directly when you build collection
values yourself.

### ConvertingComparator

```dart
class ConvertingComparator<S, T> extends Comparator<S> {
  ConvertingComparator(Comparator<T> comparator, Converter<S, T> converter);
  ConvertingComparator.converter(Converter<S, T> converter);
  ConvertingComparator.withConverter(
      Comparator<T> comparator,
      ConversionService conversionService,
      Class<T> targetType);

  int compare(S a, S b);

  static ConvertingComparator<MapEntry<K, V>, K> mapEntryKeys<K, V>(
      Comparator<K> comparator);
  static ConvertingComparator<MapEntry<K, V>, V> mapEntryValues<K, V>(
      Comparator<V> comparator);
}
```

Sorts values of `S` by converting each to `T` and comparing the results.
`.converter` uses `Comparator.naturalOrder()` for `T`. `.withConverter`
wraps the service in a `ConversionServiceConverter`, which throws
`ConversionFailedException` when the service returns `null`.

### UriValidator

```dart
abstract interface class UriValidator {
  bool isValid(Uri uri);
  String get errorMessage;
}
```

`StringToUriConverter` rejects a `Uri` when any validator returns
`false`, joining the `errorMessage` of every failing validator with
`, `.

### Exception hierarchy

All conversion exceptions extend `ConversionException`, which extends
`RuntimeException` from `package:jetleaf_core/lang.dart`.

| Exception | Constructor | Thrown when |
| --- | --- | --- |
| `ConversionException` | `ConversionException(String message)` | The source is not an instance of the declared source type; converter registration cannot determine its types; a converter rejects an unsupported pair. |
| `ConversionFailedException` | `ConversionFailedException({Class? sourceType, required Class targetType, Object? value, Object? point})` | A converter matched but failed, or produced `null` for a primitive target other than `String`. |
| `ConverterNotFoundException` | `ConverterNotFoundException({Class? sourceType, required Class targetType})` | No converter matches and the source is not already an instance of the target. |

`ConversionFailedException` exposes `sourceType`, `targetType`, `value`
and `point`. `point` is the cause, and it is also embedded in the
generated message. `ConverterNotFoundException` exposes `sourceType` and
`targetType`. Each subclass prefixes its `toString` with its own name.

## How a conversion request is resolved

`SimpleConversionService.convertTo` runs this sequence:

1. If `sourceType` was not supplied, infer it from `source` through
   `source.getClass()`. A `Class` value is used as its own source type.
2. If both are `null`, delegate to the null-source path and return its
   result after the primitive check.
3. If `source` is not `null` and not an instance of `sourceType`, throw
   `ConversionException`.
4. Look up a converter in the cache, then in the registry, then fall back
   to a no-op converter when the source type is assignable to the target.
5. Invoke the converter through `ConversionUtils.invoke`.
6. Apply the result check, then either return the value or handle
   "converter not found".

The registry lookup itself has three stages:

1. **Exact pair.** The `ConvertiblePair` map is consulted. For each pair a
   queue of converters is kept, most recently registered first. The first
   converter that is not conditional, or whose `matches` returns `true`,
   wins. A second pass then offers adapters a `matchesFallback` chance.
2. **Class hierarchy.** Every source supertype is combined with every
   target supertype and looked up the same way.
3. **Global conditional converters.** Converters registered with `null`
   convertible types, such as `ObjectToObjectConverter`, are asked
   `matches` in insertion order.

Lookup results, including misses, are cached per pair. Registering or
removing a converter clears the cache.

## Built-in converters

`DefaultConversionService` registers these groups in its constructor:
`addScalarConverters`, `addTimeConverters`, `addMapConverters`,
`addJetleafConverters`, `addOtherDartConverters`, the two object
converters, then `addCollectionConverters`. Each method is public and
static, so you can call one on your own registry. Within one pair the
most recent registration is tried first.

### Scalar and enum (`addScalarConverters`)

`NumberGenericConverter`, `BoolGenericConverter`,
`BigIntGenericConverter`, `IntegerGenericConverter`,
`LongGenericConverter`, `FloatGenericConverter`,
`BigIntegerGenericConverter`, `BigDecimalGenericConverter`,
`ShortGenericConverter`, `DoubledGenericConverter`,
`BooleanGenericConverter`, `CharacterGenericConverter`, plus
`StringToRunesConverter`, `RunesToStringConverter`,
`IterableIntToStringConverter`, `StringToEnumConverterFactory`,
`EnumToStringConverter`, `IntToEnumConverterFactory`,
`EnumToIntConverter`, `StringToSymbolConverter` and
`SymbolToStringConverter`.

The `*GenericConverter` classes are paired and conditional: each one
declares its source type (`num`, `int`, `double`, `bool`, `BigInt`,
`Integer`, `Long`, `Float`, `BigInteger`, `BigDecimal`, `Short`,
`Double`, `Boolean`, `Character`) against every numeric wrapper, `String`,
`bool` and `BigInt` target, and switches on `targetType.getType()`.

Notable details:

- `String -> bool` accepts only `TRUE`, `FALSE`, `1` and `0`, case
  insensitively. Anything else throws `ConversionFailedException`.
- `String -> int`, `double` and `num` use `int.parse`, `double.parse` and
  `num.parse`, so a malformed string surfaces as a wrapped
  `ConversionFailedException`.
- `double -> int` truncates with `toInt()`. `num -> int` rounds with
  `round()`.
- `StringToEnumConverterFactory` matches an enum by its `name`.
  `IntToEnumConverterFactory` matches by `getPosition()`, the enum's
  index, and throws when the target is not an enum.

### Time and duration (`addTimeConverters`)

String to temporal: `StringToDateTimeConverter`,
`StringToLocalDateTimeConverter`, `StringToLocalDateConverter`,
`StringToLocalTimeConverter`, `StringToZoneIdConverter`,
`StringToZonedDateTimeConverter`, `StringToDurationConverter`.

Temporal to string: `DateTimeToStringConverter`,
`LocalDateTimeToStringConverter`, `LocalDateToStringConverter`,
`LocalTimeToStringConverter`, `ZonedDateTimeToStringConverter`,
`DurationToStringConverter`.

Cross conversions: `DateTimeToLocalDateTimeConverter`,
`LocalDateTimeToDateTimeConverter`, `DateTimeToLocalDateConverter`,
`LocalDateToDateTimeConverter`, `DateTimeToLocalTimeConverter`,
`DateTimeToZonedDateTimeConverter`, `ZonedDateTimeToDateTimeConverter`,
`LocalDateTimeToLocalDateConverter`, `LocalDateTimeToLocalTimeConverter`,
`LocalDateAndLocalTimeToLocalDateTimeConverter`,
`LocalDateTimeToZonedDateTimeConverter`, `ZonedDateTimeToLocalDateTimeConverter`,
`ZonedDateTimeToLocalDateConverter`, `ZonedDateTimeToLocalTimeConverter`,
`ZonedDateTimeToZoneIdConverter`.

Epoch milliseconds: `IntToDateTimeConverter`, `DateTimeToIntConverter`,
`IntToZonedDateTimeConverter`, `ZonedDateTimeToIntConverter`,
`IntToDurationConverter`, `DurationToIntConverter`.

`StringToDurationConverter` is the most flexible parser. It accepts a
clock form (`2:30:15.500`, `30:15`, `15.5`), a suffix form (`500ms`,
`30s`, `10m`, `2h`, `1d`, fractional such as `1.5h`), a bare number read
as seconds, and ISO-8601 (`PT30S`, `P1D`, `P1DT2H30M`, with optional sign
and weeks).

The `int -> ZonedDateTime` and `LocalDateTime -> ZonedDateTime`
converters are constructed with `DefaultConversionService.defaultZone`,
a mutable static initialized to `ZoneId.systemDefault()`. They capture it
when the service is constructed, so set it before creating a service if
you need a different zone. `ZoneIdToStringConverter` exists in
the source but is not registered by `addTimeConverters`.

### Maps (`addMapConverters`)

`StringToMapGenericConverter`, `MapToStringGenericConverter`,
`MapToMapGenericConverter`.

- `String -> Map` parses `key=value` pairs separated by commas, for
  example `name=John, age=30`. Keys and values are converted to the target
  map's key and value types when those are known.
- `Map -> String` produces the same `key=value, key=value` form.
- `Map -> Map` converts keys and values element by element.

### Jetleaf types (`addJetleafConverters`)

`StringToUuidConverter`, `UuidToStringConverter`,
`StringToCurrencyConverter`, `CurrencyToStringConverter`,
`StringToLocaleConverter`, `LocaleToStringConverter`,
`ByteMultiConverter`.

`StringToLocaleConverter` accepts `en`, `en_US` and `en-US`.
`StringToCurrencyConverter` accepts an ISO 4217 code, then falls back to a
locale lookup. `ByteMultiConverter` handles `Byte` against `String`,
`List<int>` and `Uint8List` in both directions.

### Other Dart types (`addOtherDartConverters`)

`StringToRunesConverter`, `RunesToStringConverter`,
`IterableIntToStringConverter`, `StringToSymbolConverter`,
`SymbolToStringConverter`, `StringToUriConverter`, `UriToStringConverter`,
`StringToRegExpConverter`, `RegExpToStringConverter`,
`StringToPatternConverter`, `PatternToStringConverter`.

`StringToUriConverter` is constructed with the registry's validators and
only when the registry is a `ListableConverterRegistry`. It uses
`Uri.tryParse`, so a relative string still parses; validators are what
reject it.

### Objects

`ObjectToObjectConverter` and `FallbackObjectToStringConverter` are added
directly by `addDefaultConverters` rather than through a group method.

- `ObjectToObjectConverter` is a global conditional converter. It matches
  when the target is map-like, when the source is a map and the target is
  a non-map object, or when the target has a conversion method or
  constructor: an instance `to<Target>()` method on the source, a static
  `valueOf`, `of` or `from` on the target, or a single-argument constructor
  taking the source type. It also passes proxy classes through when one is
  a supertype of the other. Results are cached in the public static
  `conversionExecutableCache`.
- `FallbackObjectToStringConverter` matches any source when the target is
  `String` and returns `source?.toString()`.

### Collections (`addCollectionConverters`)

`StringGenericConverter`, `DoubleGenericConverter`,
`IntGenericConverter`, `ObjectToListConverter`, `ObjectToSetConverter`,
`ListToObjectConverter`, `SetToObjectConverter`, and one converter per
collection family: `SetToCollectionGenericConverter`,
`QueueToCollectionGenericConverter`,
`IterableToCollectionGenericConverter`,
`ArrayListToCollectionGenericConverter`,
`SetBaseToCollectionGenericConverter`, `ListBaseToCollectionConverter`,
`LinkedQueueToCollectionGenericConverter`,
`LinkedListToCollectionGenericConverter`,
`LinkedHashSetToCollectionGenericConverter`,
`HashSetToCollectionGenericConverter`, `StackToCollectionGenericConverter`,
`LinkedStackToCollectionGenericConverter`, `ListToCollectionConverter`.

Each `CollectionToCollectionConverter` subclass declares its source
collection and can target `List`, `Set`, `Queue`, `Iterable`, `ArrayList`,
`HashSet`, `LinkedQueue`, `LinkedList`, `LinkedStack`, `Stack`,
`LinkedHashSet`, `ListBase`, `SetBase` and `Queue`. Elements are converted
with the service when element types are known. A single object converts to
a one-element list or set, and a one-element list or set converts back to
the object.

### Public but not covered in depth here

The individual built-in converter classes are only summarized above. Each
is a short class with one `convert` method in
`libraries/jetleaf_core/lib/src/convert/types/`; read the source file when
you need a specific mapping. Not exported from the barrel and therefore
not public API: `CommonConverter`, `CommonPairedConverter`,
`CommonPairedConditionalConverter`, `CommonConverterFactory` and the
private `_Converters`, `_ConvertersForPair`, `_NoOpConverter`,
`_PairedConverterAdapter`, `_PairedConverterFactoryAdapter` and
`_DefaultNullConverter`.

## Examples

All examples are files of one billing application. The entry point below
is the baseline. Each example shows the files it adds; examples that need
extra startup code repeat `main`.

```dart title="lib/main.dart"
import 'package:jetleaf/jetleaf.dart';

void main(List<String> args) async {
  final context = await JetleafApplication.run(BillingApplication(), args);
  await context?.close();
}

@JetleafApplicationStarter()
class BillingApplication {}
```

### A custom scalar converter on a local service

`StringToMoneyConverter` is a plain `Converter<String, Money>`. The
service owns a private `DefaultConversionService` and registers the
converter there, so nothing outside the service sees it.

```dart title="lib/money.dart"
import 'package:jetleaf_core/convert.dart';

final class Money {
  final int cents;
  const Money(this.cents);

  @override
  String toString() => '\$${(cents / 100).toStringAsFixed(2)}';
}

class StringToMoneyConverter implements Converter<String, Money> {
  @override
  String getPackageName() => 'billing_app';

  @override
  Money convert(String source) {
    final cleaned = source.replaceAll(RegExp(r'[^0-9.]'), '');
    return Money((double.parse(cleaned) * 100).round());
  }
}
```

```dart title="lib/billing_configuration.dart"
import 'package:jetleaf_core/annotation.dart';

import 'money.dart';

@Configuration()
class BillingConfiguration {
  @Pod()
  StringToMoneyConverter moneyConverter() => StringToMoneyConverter();
}
```

```dart title="lib/invoice_service.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/lang.dart';

import 'money.dart';

@Service()
class InvoiceService {
  final DefaultConversionService _conversion = DefaultConversionService();

  InvoiceService(StringToMoneyConverter converter) {
    _conversion.addConverter(
      converter,
      sourceType: Class<String>(),
      targetType: Class<Money>(),
    );
  }

  Money amount(String raw) =>
      _conversion.convert<Money>(raw, Class<Money>()) ?? const Money(0);
}
```

The container injects the converter pod into the service constructor. The
conversion itself uses only the service's private registry.

### A converter factory

Choose `ConverterFactory` when one source type can produce several target
types and the converter must be selected from the requested target.
`PairedConverter` is the better fit when one object handles a fixed set of
pairs, or when matching depends on runtime conditions rather than the
target type alone.

```dart title="lib/log_level.dart"
final class LogLevel {
  final String name;
  final int severity;
  const LogLevel(this.name, this.severity);

  @override
  String toString() => '$name($severity)';
}
```

```dart title="lib/log_level_converter_factory.dart"
import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/lang.dart';

import 'log_level.dart';

class StringToLogLevelConverterFactory
    implements ConverterFactory<String, LogLevel> {
  @override
  String getPackageName() => 'billing_app';

  @override
  Converter<String, T>? getConverter<T>(Class<T> targetType) {
    if (targetType.getType() != LogLevel) {
      return null;
    }
    return _StringToLogLevelConverter() as Converter<String, T>;
  }
}

class _StringToLogLevelConverter implements Converter<String, LogLevel> {
  @override
  String getPackageName() => 'billing_app';

  @override
  LogLevel convert(String source) => switch (source.toLowerCase()) {
        'warn' => const LogLevel('warn', 2),
        'error' => const LogLevel('error', 3),
        _ => const LogLevel('info', 1),
      };
}
```

```dart title="lib/billing_configuration.dart"
import 'package:jetleaf_core/annotation.dart';

import 'log_level_converter_factory.dart';
import 'money.dart';

@Configuration()
class BillingConfiguration {
  @Pod()
  StringToMoneyConverter moneyConverter() => StringToMoneyConverter();

  @Pod()
  StringToLogLevelConverterFactory logLevelConverterFactory() =>
      StringToLogLevelConverterFactory();
}
```

```dart title="lib/audit_service.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/lang.dart';

import 'log_level.dart';
import 'log_level_converter_factory.dart';

@Service()
class AuditService {
  final DefaultConversionService _conversion = DefaultConversionService();

  AuditService(StringToLogLevelConverterFactory factory) {
    _conversion.addConverterFactory(factory);
  }

  LogLevel level(String raw) =>
      _conversion.convert<LogLevel>(raw, Class<LogLevel>()) ??
      const LogLevel('info', 1);
}
```

### A ConversionServiceConfigurer pod

A configurer contributes to the `ApplicationConversionService` pod. The
pod is instantiated by the framework and every configurer is called after
singletons are ready, sorted with `AnnotationAwareOrderComparator`.

```dart title="lib/billing_conversion_configuration.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/lang.dart';

import 'money.dart';

@Configuration()
class BillingConversionConfiguration {
  @Pod()
  ConversionServiceConfigurer moneyConverters() =>
      MoneyConversionConfigurer();
}

@Order(0)
class MoneyConversionConfigurer implements ConversionServiceConfigurer {
  @override
  void configure(ConverterRegistry registry) {
    registry.addConverter(
      StringToMoneyConverter(),
      sourceType: Class<String>(),
      targetType: Class<Money>(),
    );
    registry.addUriValidator(_HttpsOnlyValidator());
  }
}

class _HttpsOnlyValidator implements UriValidator {
  @override
  bool isValid(Uri uri) => uri.scheme == 'https';

  @override
  String get errorMessage => 'Only https URIs are accepted';
}
```

`@Order` on the configurer class sets its position. A lower value runs
first. You can also implement `Ordered` on the configurer.

The configured service is the pod named
`jetleaf.internal.conversionService`. To use it, resolve it by name:

```dart title="lib/main.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/lang.dart';

import 'money.dart';

void main(List<String> args) async {
  final context = await JetleafApplication.run(BillingApplication(), args);
  if (context == null) {
    return;
  }

  final service = await context.getPodFactory().getPod<ConversionService>(
    AbstractApplicationContext.JETLEAF_CONVERSION_SERVICE_POD_NAME,
    null,
    Class<ConversionService>(),
  );

  print(service.convert<Money>('12.50', Class<Money>()));

  await context.close();
}

@JetleafApplicationStarter()
class BillingApplication {}
```

If the rest of the framework should use that same instance, hand it to the
pod factory after resolving it:

```dart title="lib/main.dart (continued)"
context.getPodFactory().setConversionService(service);
```

Do this after `JetleafApplication.run` returns and before the code that
depends on it runs. Web handlers and `@Value` use the pod factory's
service, not the pod directly.

### Reading the service in a component

Two interfaces deliver a service to a pod. `ConversionServiceAware`
receives the pod factory's instance. `ApplicationContextAware` gives you
the context, from which you can call `getConversionService()`.

```dart title="lib/typed_settings.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';

@Service()
class TypedSettings implements ConversionServiceAware {
  ConversionService? _conversion;

  @override
  void setConversionService(ConversionService conversionService) {
    _conversion = conversionService;
  }

  int port(String raw, {int fallback = 8080}) =>
      _conversion?.convert<int>(raw, Class<int>()) ?? fallback;
}
```

```dart title="lib/report_service.dart"
import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';

@Service()
class ReportService implements ApplicationContextAware {
  ApplicationContext? _context;

  @override
  void setApplicationContext(ApplicationContext applicationContext) {
    _context = applicationContext;
  }

  DateTime? generatedAt(String raw) => _context
      ?.getConversionService()
      .convert<DateTime>(raw, Class<DateTime>());
}
```

`TypedSettings` reads the pod factory's service; `ReportService` reads the
context's. In a default application those are two different
`DefaultConversionService` objects, so a converter added to one is not
visible in the other.

### `@Value` binding and a web request parameter

`@Value` resolves a placeholder to a string and then converts it to the
field type. A request parameter takes the same route: the resolver yields
a string and the argument manager converts it to the declared parameter
type.

```dart title="lib/port_settings.dart"
import 'package:jetleaf_core/annotation.dart';

@Service()
class PortSettings {
  @Value('#{server.port}')
  late int port;

  @Value('#{server.timeout:30s}')
  late Duration timeout;
}
```

```yaml title="application.yaml"
server:
  port: 8080
  timeout: 45s
```

`server.port` arrives as the string `"8080"` and the field receives the
`int` `8080`. `server.timeout` arrives as `"45s"` and the field receives
`Duration(seconds: 45)`. The `:30s` part is the placeholder default, used
when the key is absent. Placeholders may be written `${...}` or `#{...}`.

```dart title="lib/invoice_controller.dart"
import 'package:jetleaf_web/jetleaf_web.dart';

@RestController('/api/invoices')
class InvoiceController {
  @GetMapping(path: '/convert')
  Future<ResponseBody<Map<String, Object>>> convert(
    @RequestParam(value: 'amount') double amount,
    @RequestParam(value: 'since') DateTime since,
  ) async {
    return ResponseBody.ok(<String, Object>{
      'amount': amount,
      'since': since.toIso8601String(),
    });
  }
}
```

For `GET /api/invoices/convert?amount=12.50&since=2025-10-27T15:00:00Z`,
`amount` arrives as `"12.50"` and the handler receives the `double`
`12.5`. `since` arrives as a string and the handler receives a `DateTime`.
Both conversions come from converters already registered on the pod
factory's `DefaultConversionService`. If a conversion fails, the argument
manager throws `InvalidArgumentException` with a message naming the
parameter and value. `InvalidArgumentException` is not among the
exception types the stock REST handler maps to a status, so add an
exception advice if you need a `400` response.

## Configuring and extending

- **Add a converter.** Use `addConverter` with explicit types when
  inference is unreliable, `addPairedConverter` for multi-pair or
  conditional converters, and `addConverterFactory` for target-driven
  families.
- **Remove a converter.** `remove(sourceType, targetType)` clears the pair.
  On `DefaultConversionService` it restores the built-ins for that pair,
  so `String -> int` still works afterwards. On `SimpleConversionService`
  it removes them.
- **Register several at once.** `ConversionServiceFactory.registerConverters`
  accepts a mixed set and dispatches each object to the right registration
  method.
- **Customize nulls.** `addNullSourceConverter` and
  `removeNullSourceConverter` exist, but the built-in default null
  converter matches every pair and is first in the list, so an added
  converter is never reached. Use a target type that a converter handles,
  or convert `null` in your own code.
- **Validate URIs.** `addUriValidator` and `removeUriValidator`. Removal
  drops the instance and any validator with the same `errorMessage`.
- **Order configurers.** `AnnotationAwareOrderComparator` sorts them by
  `@Order`, `Ordered` or `PriorityOrdered`. Lower values run first.
- **Change the zone.** Set `DefaultConversionService.defaultZone` before
  constructing the service whose time converters should use it.
- **Replace a service.** `context.setConversionService` and
  `context.getPodFactory().setConversionService` each replace one owner's
  instance. Register a pod named `conversionService` to replace the pod
  factory's instance during startup.
- **Snapshot converters.** `SimpleConversionService.snapshotConverters`
  returns the per-pair queues, and `restoreConverters` puts a snapshot
  back. `DefaultConversionService` uses these to reset a pair.
- **Sort with conversion.** `ConvertingComparator` lets a `Comparator` on
  one type drive sorting of another.

## Interaction with other features

- **Environment and property binding.** `AbstractPropertyResolver.convertValueIfNecessary`
  converts a property to the requested type, passing the source's
  qualified name. It has one special case: an `Iterable` converted to
  `String` is joined with commas instead of using the converter. If no
  service is set, it falls back to `DefaultConversionService.getCommonInstance()`,
  but only after an instance check.
- **Configuration properties.** `ConfigurationPropertiesBinder` converts
  every field value, then converts the finished object to its declared
  type once more. A `null` conversion result is a validation error when
  `validate` is `true` and is otherwise skipped.
- **Web argument resolution.** Conversion runs only when the resolved
  value is not already an instance of the parameter type. `null` values
  pass through unchanged.
- **Jetson.** The aware object mapper receives the context's service
  through `ConversionServiceAware`, and contexts expose it to
  serializers and deserializers. Without an injected service,
  `AbstractAwareObjectMapper.getConversionService()` returns a fresh
  `SimpleConversionService` with no built-ins.

## Caveats and limitations

- `convert` returns `null` for a `null` source and a non-primitive target.
  A `null` source with a primitive target other than `String` throws
  `ConversionFailedException`. `String` is the exception because it is
  primitive but nullable.
- A converter that returns `null` for a primitive target is treated the
  same way: `ConversionFailedException`, not `null`.
- When no converter matches, `convert` returns the source unchanged if the
  target is assignable from the source type and the source is already an
  instance of the target. Otherwise it throws `ConverterNotFoundException`.
- Only `Exception` and `Error` thrown inside a converter are wrapped.
  `ConversionException` and `ConversionFailedException` pass through
  unchanged.
- `addConverter` with exactly one of `sourceType` or `targetType`
  registers nothing, silently.
- Generic inference depends on runtime metadata. Under AOT, types can be
  erased; pass explicit `sourceType` and `targetType`.
- `canConvert(null, target)` is always `true`, because the null path is
  handled separately. It says nothing about whether a null source can
  become that target.
- Source type inference uses the runtime type. When a value was declared
  as a supertype but should convert as a subtype, pass `qualifiedName` to
  `convert` or `sourceType` to `convertTo`.
- `StringToUriConverter` uses `Uri.tryParse`, which accepts relative
  references. Add a `UriValidator` if you need an absolute or scheme-bound
  URI.
- `getUriValidators()` returns the internal list. Mutating it bypasses the
  registry methods.
- The converter cache is a plain map and the converter lists are plain
  lists. Only the shared instance's creation is synchronized. Treat one
  service instance as confined to one isolate and do not register
  converters while conversions are in flight.
- `DefaultConversionService.getCommonInstance()` is typed as
  `ConversionService`. Cast it to `ConfigurableConversionService` if you
  must register on the shared instance.
- `ApplicationConversionService` swallows errors raised while loading its
  default converters, so a broken default setup fails later, at
  conversion time.
- `ObjectToObjectConverter.conversionExecutableCache` is global and holds
  one executable per target class.
- No public `@Env` annotation is exported from `jetleaf_core`: `Env<T>` in
  `package:jetleaf_core/env.dart` is a configuration-source accessor with a
  `value()` method, not a reflectable annotation. Use `@Value` for
  annotation-driven injection.

[Configuration](./configuration.md) covers `@Value` and
`@ConfigurationProperty`, [Application context](./application-context.md)
explains where the conversion services live,
[Dependency injection](./dependency-injection.md) covers injecting
services into pods, [Request handling](../web/request-handling.md) covers
parameter conversion for controllers, and [Jetson](../jetson/overview.md)
covers serialization.
