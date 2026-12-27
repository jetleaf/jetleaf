---
title: Internationalization and messages
description: Resolve localized text with Locale, MessageSource, loaders and the context fallback chain.
---

# Internationalization and messages

When text depends on the user's language, you do not print a fixed string. You
ask a message source for a message code in a locale, and it returns the best
match.

A **locale** is a language plus an optional country and variant (`en-US`). A
**message code** is the stable key you look up, like `checkout.total`, and a
**message** is the text for it in one locale. **Fallback** is the search used
when the exact locale misses, and a **message source** resolves codes.

## How a message is resolved

A request arrives with an `Accept-Language` header, a background job carries a
stored user locale, or a CLI command uses a configured language. Your code turns
that input into a `Locale` and asks for a code.

1. The caller has a `Locale` and a code such as `checkout.total`.
2. `ApplicationContext.getMessage` forwards to the configured `MessageSource`.
3. The source tries the locale's fallback chain, most specific first.
4. The first non-null template wins. If none exists, the source uses
   `defaultMessage`, then the code itself.
5. If arguments were passed, `{0}`, `{1}` and so on are replaced with values.
6. The resulting string is returned to the caller.

Every component that asks the context reads the same source, so a controller, a
template renderer and an email builder see the same messages for the same code
and locale. The source is a singleton pod registered under a reserved name.

## Locales

`Locale` represents `language[-country[-variant]]` and comes from
`package:jetleaf_core/lang.dart`.

### Creating and normalizing

The constructor is `Locale(String language, [String? country, String? variant])`.
It validates each part and stores normalized values:

| Part | Input | Stored as | Rule |
| --- | --- | --- | --- |
| language | any case | lowercase | `^[a-z]{2,3}$` |
| country | any case | uppercase | `^[A-Z]{2}$` when present |
| variant | as given | as given | `^[\w-]+$` when present |

The variant keeps the case you passed. `getNormalizedVariant()` uppercases it on
demand. An invalid part throws `InvalidFormatException`.

### Parsing and converting

`Locale.parse('fr-CA-Quebec')` splits on `-`, accepts at most three parts, and
rejects an empty string or a fourth part. `Locale.fromMap` reads the
`language`, `country` and `variant` keys and throws when `language` is missing.
`toJson()` returns the same three keys, and `toString()` returns the language
tag.

### Matching, equality and the default

`matches(other)` compares normalized language and country. It compares the
variant only when `ignoreVariant: false`. Because the country must match
exactly, `Locale('en').matches(Locale('en', 'US'))` is `false`.

`==` compares the stored components, so variant case matters:
`Locale('en', 'US', 'posix') != Locale('en', 'US', 'POSIX')`, while
`matches(..., ignoreVariant: false)` treats them as equal.

`Locale.DEFAULT_LOCALE` is a mutable static field, initialized to `en-US`.
`isDefault()` compares against its current value, so reassigning the field
changes the answer for every locale.

### Locale API reference

| Member | Signature | Behavior |
| --- | --- | --- |
| constructor | `Locale(String language, [String? country, String? variant])` | Validates and normalizes, or throws `InvalidFormatException`. |
| `Locale.parse` | `static Locale parse(String localeString)` | Splits on `-`, at most 3 parts. |
| `Locale.fromMap` | `factory Locale.fromMap(Map<String, String?> map)` | Requires a non-null `language`. |
| `DEFAULT_LOCALE` | `static Locale DEFAULT_LOCALE` | Mutable, starts as `en-US`. |
| `getLanguageTag` | `String` | `language[-country[-variant]]`. |
| `getLanguage` | `String` | Stored lowercase language. |
| `getCountry` | `String?` | Stored uppercase country, or null. |
| `getVariant` | `String?` | Stored variant in its original case. |
| `getNormalizedLanguage` | `String` | Lowercase language. |
| `getNormalizedCountry` | `String?` | Uppercase country. |
| `getNormalizedVariant` | `String?` | Uppercase variant. |
| `hasCountry` / `hasVariant` | `bool` | True when the part is non-null and non-empty. |
| `isDefault` | `bool` | `this == Locale.DEFAULT_LOCALE`. |
| `copyWith` | `Locale copyWith({String? language, String? country, String? variant})` | A null argument keeps the current value. |
| `compareTo` | `int compareTo(Locale other)` | Language, then country, then variant. |
| `matches` | `bool matches(Locale other, {bool ignoreVariant = true})` | Normalized language and country must be equal. |
| `toJson` | `Map<String, String?> toJson()` | `language`, `country`, `variant`. |
| `toString` | `String` | Same as `getLanguageTag()`. |

### Language ranges for Accept-Language

`LanguageRange` (same library) implements RFC 4647 matching and is the piece
you use when a header, not a `Locale`, is your input:

| Member | Signature | Behavior |
| --- | --- | --- |
| constructor | `LanguageRange(String range, {double weight = 1.0})` | Weight must be `0.0`-`1.0` (asserted); a bad range string throws `InvalidFormatException`. |
| `LanguageRange.parse` | `static LanguageRange parse(String rangeString)` | Accepts `range;q=weight`. |
| `LanguageRange.parseList` | `static List<LanguageRange> parseList(String rangeListString)` | Splits a comma-separated header and sorts by weight, descending. |
| `matches` | `bool matches(dynamic languageTag)` | Accepts a `String` or a `Locale`; throws `ArgumentError` otherwise. |
| `lookup` | `String? lookup(List<String> availableTags, {String? defaultLocale})` | Best single match, then shorter prefixes. |
| `filter` | `List<String> filter(List<String> availableTags)` | All matches, in input order. |
| `toLocale` | `Locale toLocale()` | First subtag is the language, second the country. |

`jetleaf_core` has no binding from an HTTP request to a `Locale`.
`jetleaf_web` exposes the header and parses it into ranges or locales (see
[In a web request](#in-a-web-request)); you still choose which locale to pass
to `getMessage`.

### Example: locales in an application

```dart title="lib/i18n/locale_demo.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/lang.dart';

@JetleafApplicationStarter()
class LocaleApplication {}

class PriceCatalog {
  final Map<String, String> _currencyByCountry = {
    'US': 'USD',
    'CA': 'CAD',
    'FR': 'EUR',
  };

  String currencyFor(Locale locale) =>
      _currencyByCountry[locale.getCountry()] ?? 'USD';
}

@Configuration()
class LocaleConfiguration {
  @Pod()
  PriceCatalog priceCatalog() => PriceCatalog();
}

@Service()
class LocaleReporter {
  final PriceCatalog _catalog;

  const LocaleReporter(this._catalog);

  void report() {
    final parsed = Locale.parse('fr-ca-Quebec');
    print(parsed.getLanguageTag()); // fr-CA-Quebec
    print(parsed.getLanguage()); // fr
    print(parsed.getCountry()); // CA
    print(parsed.getVariant()); // Quebec
    print(parsed.getNormalizedVariant()); // QUEBEC

    final bare = Locale('EN', 'us');
    print(bare.getLanguageTag()); // en-US
    print(bare == Locale('en', 'US')); // true

    print(parsed.matches(Locale('fr', 'CA'))); // true
    print(parsed.matches(Locale('fr', 'CA'),
        ignoreVariant: false)); // false
    print(Locale('en').matches(Locale('en', 'US'))); // false

    final swiss = parsed.copyWith(country: 'CH');
    print(swiss.getLanguageTag()); // fr-CH-Quebec
    // A null argument keeps the old value, so the variant survives.
    print(swiss.copyWith(variant: null).getLanguageTag()); // fr-CH-Quebec
    print(_catalog.currencyFor(parsed)); // CAD
  }
}

@JetleafEntry()
void main(List<String> args) async {
  final context = await JetleafApplication.run(LocaleApplication(), args);
  if (context == null) return;
  final reporter = await context.getPod<LocaleReporter>('localeReporter');
  reporter.report();
}
```

## Message sources

### The MessageSource contract

`MessageSource` is an abstract class with one method:

```dart
abstract class MessageSource {
  String getMessage(
    String code, {
    List<Object>? args,
    Locale? locale,
    String? defaultMessage,
  });
}
```

| Parameter | Type | Default | Effect |
| --- | --- | --- | --- |
| `code` | `String` | required | The message code to look up. |
| `args` | `List<Object>?` | `null` | Values for `{0}`, `{1}` placeholders. |
| `locale` | `Locale?` | source default | Target locale for resolution. |
| `defaultMessage` | `String?` | `null` | Used when no template resolves; otherwise the code is returned. |

`AbstractMessageSource` returns `defaultMessage` or the code on a miss.
`DelegatingMessageSource` can throw instead when every delegate fails and no
default is given.

### AbstractMessageSource

`AbstractMessageSource` implements `getMessage` and leaves one method to you:

| Member | Signature | Behavior |
| --- | --- | --- |
| constructor | `AbstractMessageSource({Locale? defaultLocale})` | Defaults to `Locale.DEFAULT_LOCALE`. |
| `getDefaultLocale` | `Locale getDefaultLocale()` | The locale used when the caller passes none. |
| `resolveMessage` | `String? resolveMessage(String code, Locale locale)` | Abstract; return null on a miss. |
| `getFallbackLocales` | `List<Locale> getFallbackLocales(Locale locale)` | Describes the chain for a locale. |
| `formatMessage` | `@protected String formatMessage(String template, List<Object> args)` | Replaces numbered placeholders. |

`getMessage` runs these steps:

1. Use `locale`, or the default locale when it is null.
2. Try the fallback chain and keep the first non-null template.
3. If nothing matched, use `defaultMessage`, then the code.
4. If `args` is non-null and non-empty, format the chosen text.
5. Return it.

The resolution chain is:

1. The exact locale, `language-country-variant`.
2. If a variant is present, `language-country`.
3. If a country is present, `language`.
4. The default locale, if the target does not match it.

For `Locale('fr', 'CA', 'Quebec')` with a default of `en-US`:

| Step | Locale tried |
| --- | --- |
| 1 | `fr-CA-Quebec` |
| 2 | `fr-CA` |
| 3 | `fr` |
| 4 | `en-US` |

`getFallbackLocales` returns the same list in the common case, but it is a
description, not the code path used by `getMessage`. When the target matches
the default (ignoring variant), it returns only the target. `getMessage` still
tries the language-only step before it skips the default. For the default
`en-US`, `getFallbackLocales` returns `[en-US]`, while resolution tries `en-US`
and then `en`.

`formatMessage` loops over the argument indexes and calls
`replaceAll('{$i}', args[i].toString())` for each. It runs only when arguments
are present.

### ConfigurableMessageSource

`ConfigurableMessageSource` extends `AbstractMessageSource` and stores messages
in memory, grouped by locale.

| Member | Signature | Behavior |
| --- | --- | --- |
| constructor | `ConfigurableMessageSource({Locale? defaultLocale})` | Same default as the parent. |
| `loadMessages` | `Future<void> loadMessages(Locale locale, AssetPathResource resource, MessageSourceLoader loader)` | Parses a resource and merges the result into the locale. |
| `addMessage` | `void addMessage(Locale locale, String code, String message)` | Sets one entry, creating the locale map. |
| `addMessages` | `void addMessages(Locale locale, Map<String, String> messages)` | Merges a batch, creating the locale map. |
| `removeMessages` | `void removeMessages(Locale locale)` | Drops the locale; a no-op when absent. |
| `clear` | `void clear()` | Drops every locale and message. |
| `getLoadedLocales` | `Set<Locale> getLoadedLocales()` | A new set of the locale keys. |
| `hasMessages` | `bool hasMessages(Locale locale)` | True when the locale exists and is non-empty. |
| `getMessageCount` | `int getMessageCount(Locale locale)` | Entry count, or 0. |
| `resolveMessage` | `String? resolveMessage(String code, Locale locale)` | Looks up `_messages[locale]?[code]`. |
| `toString` | `String` | `ConfigurableMessageSource[default: en-US, locales: en(1), fr(2)]`. |

Notes on behavior:

- Loading the same locale twice merges the maps; later entries override earlier
  ones.
- `addMessages(locale, {})` still creates an empty locale entry, so the locale
  appears in `getLoadedLocales()` while `hasMessages` stays false and
  `getMessageCount` is 0.
- `loadMessages` catches every error from the loader and throws
  `MessageSourceException` with the language tag as `code`, the `locale` and
  the resource path. The original error is not attached as `cause`.
- The maps are plain mutable collections with no locking.

### DelegatingMessageSource

`DelegatingMessageSource` extends `ConfigurableMessageSource` but overrides
`getMessage`. It is not exported from `message.dart`; the context uses it
internally, and you import it from
`package:jetleaf_core/src/core/message/delegating_message_source.dart` when you
want it directly.

| Member | Signature | Behavior |
| --- | --- | --- |
| constructor | `DelegatingMessageSource([List<MessageSource>? delegates])` | Null becomes an empty list. |
| `addDelegate` | `void addDelegate(MessageSource source)` | Appends to the chain. |
| `getMessage` | inherited signature | First delegate result wins. |

It asks each delegate in order, catches `MessageSourceException`, and moves on.
If every delegate fails, it returns `defaultMessage` when given. Otherwise it
throws `MessageSourceException` with the code, the locale and
`runtimeType.toString()` as the resource.

Two behaviors follow from that loop:

- A delegate built on `AbstractMessageSource` returns the code on a miss. That
  string counts as success and stops the chain, so later delegates never run.
  Only delegates that throw let the search continue.
- The `defaultMessage` branch returns the string without formatting. It is also
  passed to each delegate, so a delegate based on `AbstractMessageSource` can
  return a formatted default before the final branch is reached.

Messages added directly to a `DelegatingMessageSource` with `addMessage` are
never read, because the overridden `getMessage` consults only the delegates.

### Example: a delegating source

```dart title="lib/i18n/delegating_demo.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/message.dart';
import 'package:jetleaf_core/src/core/message/delegating_message_source.dart';

@JetleafApplicationStarter()
class DelegatingApplication {}

@Configuration()
class DelegatingConfiguration {
  @Pod(value: 'jetleaf.internal.messageSource')
  DelegatingMessageSource delegatingMessageSource() {
    final defaults = ConfigurableMessageSource();
    defaults.addMessage(Locale('en'), 'app.name', 'Jetleaf');
    defaults.addMessage(Locale('en'), 'nav.home', 'Home');

    final overrides = ConfigurableMessageSource();
    overrides.addMessage(Locale('en'), 'app.name', 'Jetleaf Override');
    overrides.addMessage(Locale('en'), 'nav.help', 'Help');

    return DelegatingMessageSource(<MessageSource>[defaults, overrides]);
  }
}

@Service()
class NavigationService {
  final ApplicationContext _context;

  const NavigationService(this._context);

  void printLabels() {
    print(_context.getMessage('app.name')); // Jetleaf
    // The first delegate returns the code, so the override is never used.
    print(_context.getMessage('nav.help')); // nav.help
    print(_context.getMessage('nav.help',
        defaultMessage: 'Help?')); // Help?
  }
}

@JetleafEntry()
void main(List<String> args) async {
  final context = await JetleafApplication.run(DelegatingApplication(), args);
  if (context == null) return;
  final nav = await context.getPod<NavigationService>('navigationService');
  nav.printLabels();
}
```

### Loading messages from files

`MessageSourceLoader` is the extension point for file formats:

| Member | Signature | Behavior |
| --- | --- | --- |
| `load` | `Future<Map<String, String>> load(AssetPathResource resource)` | Parse a resource into flat code-to-template entries. |
| `flattenMap` | `Map<String, String> flattenMap(Map<String, dynamic> nested, {String prefix = ''})` | Turns nested data into flat keys. |

`flattenMap` handles these shapes:

| Input value | Result |
| --- | --- |
| nested `Map<String, dynamic>` | Recurses with a dot prefix: `user.profile.name`. |
| `List` of scalars | Indexed keys: `users[0]`, `users[1]`. |
| `List` of maps | Indexed prefix then recursion: `users[0].name`. |
| Scalar | `value.toString()`, so numbers, booleans and null become text. |
| Empty list | Contributes no keys. |

The library ships three concrete loaders. They are not exported from
`package:jetleaf_core/message.dart`, so you import them from their source file.

| Loader | Format | Parser |
| --- | --- | --- |
| `PropertiesMessageLoader` | `.properties` | `PropertiesParser` |
| `JsonMessageLoader` | `.json` | `JsonParser` |
| `YamlMessageLoader` | `.yaml` | `YamlParser` |

Each reads `resource.getContentAsString()`, parses it, calls `flattenMap`, and
throws `InvalidArgumentException` when parsing fails. A missing asset returns an
empty string from `AssetPathResource`, so a missing file gives you a parse
failure or an empty message map rather than a file-not-found error.

:::note
`package:jetleaf_core/message.dart` exports the `MessageSourceLoader` interface
but not the concrete loaders, so the example imports them from their source
file. That path is not part of the public API and can change between releases.
If you need a stable import, implement `MessageSourceLoader` yourself or add
messages with `addMessage`/`addMessages`.
:::

### Example: loading properties, JSON and YAML

```dart title="lib/i18n/message_files_demo.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/message.dart';
// Not exported from message.dart; see the note above.
import 'package:jetleaf_core/src/core/message/message_source_loaders.dart';

@JetleafApplicationStarter()
class MessageFilesApplication {}

@Configuration()
class MessageFilesConfiguration {
  @Pod(value: 'jetleaf.internal.messageSource')
  ConfigurableMessageSource messageSource() => ConfigurableMessageSource(
        defaultLocale: Locale('en', 'US'),
      );
}

@Service()
class GreetingService {
  final ApplicationContext _context;

  const GreetingService(this._context);

  String greet(Locale locale, String name) =>
      _context.getMessage('greeting', args: [name], locale: locale);
}

@JetleafEntry()
void main(List<String> args) async {
  final context =
      await JetleafApplication.run(MessageFilesApplication(), args);
  if (context == null) return;

  final source = await context
      .getPod<ConfigurableMessageSource>('jetleaf.internal.messageSource');

  // greeting=Hello {0}!
  await source.loadMessages(
    Locale('en'),
    AssetPathResource('assets/messages_en.properties'),
    PropertiesMessageLoader(),
  );
  // {"greeting": "Hello {0}!", "user": {"name": "Name: {0}"}}
  await source.loadMessages(
    Locale('en'),
    AssetPathResource('assets/messages_en.json'),
    JsonMessageLoader(),
  );
  // greeting: "Bonjour {0} !"
  await source.loadMessages(
    Locale('fr'),
    AssetPathResource('assets/messages_fr.yaml'),
    YamlMessageLoader(),
  );

  final greeter = await context.getPod<GreetingService>('greetingService');
  print(greeter.greet(Locale('fr'), 'Ada')); // Bonjour Ada !
  print(source.getLoadedLocales().map((l) => l.getLanguageTag()));
  // (en, fr)
}
```

### MessageSourceException

`MessageSourceException` extends `RuntimeException` and carries context about a
failed lookup or load:

| Field | Type | Meaning |
| --- | --- | --- |
| `code` | `String?` | The message code that failed. |
| `locale` | `Locale?` | The locale that was requested. |
| `resource` | `String?` | The file, bundle or source involved. |
| `cause` | `Object?` | The original error, when one was attached. |

Its `toString()` prints `MessageSourceException: <message>` followed by
`[code=...]`, `[locale=...]`, `[resource=...]` and `(cause=...)` for each field
that is set. It is exported from `package:jetleaf_core/core.dart`.

### Writing your own message source

Extend `AbstractMessageSource` when you want the fallback chain and placeholder
formatting for free. Implement `MessageSource` directly when you need a
different resolution strategy, and you then own both behaviors.

```dart title="lib/i18n/custom_message_source.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/message.dart';

@JetleafApplicationStarter()
class CustomSourceApplication {}

class DatabaseMessageSource extends AbstractMessageSource {
  final Map<Locale, Map<String, String>> _rows;

  DatabaseMessageSource(this._rows, {super.defaultLocale});

  @override
  String? resolveMessage(String code, Locale locale) => _rows[locale]?[code];
}

@Configuration()
class CustomSourceConfiguration {
  @Pod()
  DatabaseMessageSource databaseMessageSource() {
    return DatabaseMessageSource(
      {
        Locale('en', 'US'): {'checkout.total': 'Total: {0}'},
        Locale('fr'): {'checkout.total': 'Total : {0}'},
      },
      defaultLocale: Locale('en', 'US'),
    );
  }
}

@Service()
class CheckoutService {
  final DatabaseMessageSource _messages;

  const CheckoutService(this._messages);

  String total(int cents, Locale locale) => _messages.getMessage(
        'checkout.total',
        args: [cents],
        locale: locale,
      );
}

@JetleafEntry()
void main(List<String> args) async {
  final context =
      await JetleafApplication.run(CustomSourceApplication(), args);
  if (context == null) return;
  final checkout = await context.getPod<CheckoutService>('checkoutService');
  print(checkout.total(1999, Locale('fr'))); // Total : 1999
  print(checkout.total(1999, Locale('de'))); // Total: 1999 (en-US fallback)
}
```

## Formatting messages

`formatMessage` replaces `{0}`, `{1}` and so on with `args[i].toString()`. The
rules, verified by the message source tests:

- Every occurrence is replaced, including duplicates.
- Placeholders may be out of order: `{1} comes before {0}` works as written.
- Extra arguments with no placeholder are ignored.
- Missing arguments leave their placeholders untouched.
- Other brace text, such as `{curly}`, is left alone.
- An empty argument list skips formatting entirely.

:::caution
Placeholders are numbered from zero. A template written for one-based
arguments (`{1}` for the first value) prints the wrong argument or leaves `{0}`
in place. Two further traps come from the same loop: `{1}` also matches the
start of `{10}`, and a replacement value that contains `{1}` is rewritten when
index 1 is processed.
:::

### Example: placeholders

```dart title="lib/i18n/placeholder_demo.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/message.dart';

@JetleafApplicationStarter()
class PlaceholderApplication {}

@Configuration()
class PlaceholderConfiguration {
  @Pod(value: 'jetleaf.internal.messageSource')
  ConfigurableMessageSource messageSource() {
    final source = ConfigurableMessageSource(defaultLocale: Locale('en'));
    source.addMessage(Locale('en'), 'dup', 'Hello {0}, again {0}');
    source.addMessage(Locale('en'), 'order', '{1} before {0}');
    source.addMessage(Locale('en'), 'pair', 'A={0} B={1}');
    source.addMessage(Locale('en'), 'ten', 'Arg ten is {10}');
    return source;
  }
}

@Service()
class PlaceholderService {
  final ApplicationContext _context;

  const PlaceholderService(this._context);

  void printAll() {
    print(_context.getMessage('dup', args: ['Ada']));
    // Hello Ada, again Ada
    print(_context.getMessage('order', args: ['first', 'second']));
    // second before first
    print(_context.getMessage('pair', args: ['only']));
    // A=only B={1}
    print(_context.getMessage('pair', args: ['x', 'y', 'ignored']));
    // A=x B=y
    print(_context.getMessage('ten', args: List.filled(11, 'X')));
    // Arg ten is X0 -- the {1} pass rewrote the start of {10}
  }
}

@JetleafEntry()
void main(List<String> args) async {
  final context = await JetleafApplication.run(PlaceholderApplication(), args);
  if (context == null) return;
  final service = await context.getPod<PlaceholderService>(
    'placeholderService',
  );
  service.printAll();
}
```

### DateTimeFormatter

`DateTimeFormatter` is the date and time primitive next to `Locale`, exported
from the same library. It formats and parses with pattern letters such as
`yyyy`, `MM`, `dd`, `HH`, `mm`, `ss` and `Z`. Use it when a message placeholder
receives a date argument.

Building block, no context needed:

```dart title="lib/i18n/date_format.dart"
import 'package:jetleaf_core/lang.dart';

void printDates(DateTime now) {
  final formatter =
      DateTimeFormatter.ofPattern('dd/MM/yyyy HH:mm', Locale('fr', 'FR'));
  print(formatter.getFormattedDate(
    LocalDateTime.of(now.year, now.month, now.day, now.hour, now.minute),
  ));
  print(formatter.getLocale().getLanguageTag()); // fr-FR
}
```

`DateTimeFormatter.ofPattern(pattern, [locale, zone])` defaults the locale to a
new `Locale('en', 'US')` and the zone to null. The formatter stores the locale
and exposes it through `getLocale()`, but month and day names are fixed English
constants in this implementation, so the locale does not translate the output.

## Context integration

`AbstractApplicationContext` owns the source:

| Member | Signature | Behavior |
| --- | --- | --- |
| `MESSAGE_SOURCE_POD_NAME` | `static final String` | `"jetleaf.internal.messageSource"`. |
| `initializeMessageSource` | `@protected @mustCallSuper Future<void> initializeMessageSource()` | Runs during setup. |
| `getMessageSource` | `MessageSource getMessageSource()` | Throws `IllegalStateException` before setup. |
| `setMessageSource` | `void setMessageSource(MessageSource messageSource)` | Replaces the source. |
| `getMessage` | `String getMessage(String code, {List<Object>? args, Locale? locale, String? defaultMessage})` | Throws `InvalidArgumentException` before setup, else delegates. |

`ApplicationContext` implements `MessageSource` itself, so `getMessage` is the
same method name whether you hold the context or a source.

During setup, `initializeMessageSource` runs after pod factory post-processors
and before the event bus, `doSetup` and listener registration:

1. If a local pod named `jetleaf.internal.messageSource` exists, it uses that
   instance.
2. Otherwise it finds invokable subclasses of `MessageSource`, creates each
   with a no-arg, best empty-argument or default constructor, skips classes that
   fail, wraps the list in `DelegatingMessageSource`, and registers it under the
   reserved name.

Because the discovered sources are instantiated with no arguments, a source
that needs constructor data is not picked up this way. Register it as a pod
instead. Discovery order is not specified, and a discovered
`AbstractMessageSource` returns the code on a miss, which stops the delegate
chain.

### Registering a source under the reserved name

```dart title="lib/i18n/context_messages.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/message.dart';

@JetleafApplicationStarter()
class ContextMessageApplication {}

@Configuration()
class ContextMessageConfiguration {
  @Pod(value: 'jetleaf.internal.messageSource')
  MessageSource messageSource() {
    final source = ConfigurableMessageSource(defaultLocale: Locale('en', 'US'));
    source.addMessage(Locale('en', 'US'), 'app.name', 'Jetleaf');
    source.addMessage(Locale('fr'), 'app.name', 'Jetleaf France');
    return source;
  }
}

@Service()
class AboutService {
  final ApplicationContext _context;

  const AboutService(this._context);

  String name(Locale locale) => _context.getMessage('app.name', locale: locale);
}

@JetleafEntry()
void main(List<String> args) async {
  final context =
      await JetleafApplication.run(ContextMessageApplication(), args);
  if (context == null) return;

  print(context.getMessage('app.name')); // Jetleaf
  print(context.getMessage('app.name', locale: Locale('fr')));
  // Jetleaf France
  print(context.getMessageSource().runtimeType);
  // ConfigurableMessageSource

  final about = await context.getPod<AboutService>('aboutService');
  print(about.name(Locale('fr'))); // Jetleaf France
}
```

The annotation needs the string literal because `MESSAGE_SOURCE_POD_NAME` is
`static final`, not `const`. Use the constant in runtime code:
`context.getPod<MessageSource>(AbstractApplicationContext.MESSAGE_SOURCE_POD_NAME)`.

### MessageSourceAware

`MessageSourceAware` is an alternative to reading the context yourself:

| Member | Signature | Behavior |
| --- | --- | --- |
| `setMessageSource` | `void setMessageSource(MessageSource messageSource)` | Called during pod initialization. |

The parameter is non-null in the interface, despite nullable examples in its
inline documentation. `DefaultAwareProcessor` calls it only when the context is
a `ConfigurableApplicationContext`, and it passes `getMessageSource()`, which
throws when no source is initialized. The interface is registered as an ignored
dependency, so it is filled by the processor rather than by constructor
injection.

```dart title="lib/i18n/aware_demo.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/core.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/message.dart';

@JetleafApplicationStarter()
class AwareApplication {}

@Configuration()
class AwareConfiguration {
  @Pod(value: 'jetleaf.internal.messageSource')
  MessageSource messageSource() {
    final source = ConfigurableMessageSource(defaultLocale: Locale('en', 'US'));
    source.addMessage(Locale('en', 'US'), 'welcome', 'Welcome, {0}!');
    return source;
  }
}

@Service()
class WelcomeService implements MessageSourceAware {
  MessageSource? _messages;

  @override
  void setMessageSource(MessageSource messageSource) {
    _messages = messageSource;
  }

  String welcome(String name, Locale locale) => _messages?.getMessage(
        'welcome',
        args: [name],
        locale: locale,
        defaultMessage: 'Welcome, $name!',
      ) ??
      'Welcome, $name!';
}

@JetleafEntry()
void main(List<String> args) async {
  final context = await JetleafApplication.run(AwareApplication(), args);
  if (context == null) return;
  final welcome = await context.getPod<WelcomeService>('welcomeService');
  print(welcome.welcome('Ada', Locale('en', 'US'))); // Welcome, Ada!
}
```

Prefer constructor injection of `ApplicationContext` in application code. It is
a registered resolvable dependency, and it keeps the dependency visible in the
class signature.

## Configuration and extension points

| Goal | How |
| --- | --- |
| Change the default locale | `ConfigurableMessageSource(defaultLocale: ...)`, or set `Locale.DEFAULT_LOCALE` before sources are built. |
| Replace the source | Register a `MessageSource` pod under `jetleaf.internal.messageSource`, or call `context.setMessageSource`. |
| Add a file format | Implement `MessageSourceLoader`, or extend `MessageSourceLoader` and reuse `flattenMap`. |
| Merge bundles | Call `loadMessages` again for the same locale, or use `addMessages`. |
| Remove one locale | `removeMessages(locale)`. |
| Remove everything | `clear()`. |
| Inspect loaded data | `getLoadedLocales()`, `hasMessages(locale)`, `getMessageCount(locale)`, `toString()`. |
| Read the source | `context.getMessageSource()`, or `context.getMessage(...)` directly. |

No configuration property feeds the message source. The default locale and the
source itself are configured by constructing a source or registering a pod, not
by an environment key. Setting `Locale.DEFAULT_LOCALE` is a global change that
affects every source created afterward.

## Interactions with other subsystems

- **Application context.** The source is a singleton in the container, created
  during context setup. Reading it before setup finishes throws.
- **Components and scanning.** `@Configuration` classes contribute `@Pod`
  methods, `@Service` classes are discovered, and `MessageSourceAware`
  implementations are processed during initialization. `MessageSourceAware` is
  excluded from ordinary dependency matching.
- **Configuration.** The reserved pod name is the integration point. A
  configuration class can supply the source, and no environment property does.
- **Web.** `jetleaf_web` exposes `Accept-Language` through `HttpHeaders` and
  `@RequestHeader`, but it does not negotiate a locale for messages. The next
  subsection shows what is available.

### In a web request

`HttpHeaders` from `package:jetleaf_web/jetleaf_web.dart` provides the header
plumbing:

| Member | Signature | Behavior |
| --- | --- | --- |
| `ACCEPT_LANGUAGE` | `static const String` | `"Accept-Language"`. |
| `getAcceptLanguage` | `List<LanguageRange> getAcceptLanguage()` | Parses the header; empty when absent. |
| `getAcceptLanguageAsLocales` | `List<Locale> getAcceptLanguageAsLocales()` | Maps each range to `Locale.parse(range.getRange())`. |
| `setAcceptLanguage` | `void setAcceptLanguage(List<LanguageRange> languages)` | Writes ranges, adding `;q=` when the weight is below `1.0`. |
| `setAcceptLanguageAsLocales` | `void setAcceptLanguageAsLocales(List<Locale> locales)` | Writes each locale as a range with weight `1.0`. |
| builder method | `B acceptLanguage(List<Locale> locales)` | Same as the locale setter, on the header builder. |

A controller binds the raw header with `@RequestHeader`:

```dart
@RequestHeader(value: 'Accept-Language', required: false) String? acceptLanguage
```

The constructor takes named parameters only. The `@RequestHeader('Accept-Language')`
form shown in some inline documentation does not compile.

No component in `jetleaf_web` calls the accept-language getters to select
messages, and no locale resolver is registered. The framework gives you the
header and its parser. You choose the locale and pass it to `getMessage`.

```dart title="lib/i18n/locale_controller.dart"
import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/message.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

@JetleafApplicationStarter()
class WebLocaleApplication {}

@Configuration()
class WebLocaleConfiguration {
  @Pod(value: 'jetleaf.internal.messageSource')
  ConfigurableMessageSource messageSource() {
    final source = ConfigurableMessageSource(defaultLocale: Locale('en', 'US'));
    source.addMessage(Locale('en', 'US'), 'greeting', 'Hello');
    source.addMessage(Locale('fr'), 'greeting', 'Bonjour');
    return source;
  }
}

@RestController('/i18n')
class LocaleController {
  final ApplicationContext _context;

  const LocaleController(this._context);

  @GetMapping(path: '/greeting')
  String greeting(
    @RequestHeader(value: 'Accept-Language', required: false)
    String? acceptLanguage,
  ) {
    // parseList sorts by q-value, highest first.
    final ranges = acceptLanguage == null
        ? <LanguageRange>[]
        : LanguageRange.parseList(acceptLanguage);
    final locale =
        ranges.isEmpty ? Locale.DEFAULT_LOCALE : ranges.first.toLocale();
    return _context.getMessage('greeting', locale: locale);
  }
}

@JetleafEntry()
void main(List<String> args) async {
  await JetleafApplication.run(WebLocaleApplication(), args);
}
```

Invalid ranges, such as `en_US`, make `LanguageRange.parseList` throw
`InvalidFormatException`, so wrap the parse when the header is untrusted.

## Caveats and limitations

| Symptom | Cause | Fix |
| --- | --- | --- |
| `{0}` still appears | No argument at that index | Pass every argument used |
| Wrong value in the message | One-based placeholders | Number from `{0}` |
| `{1}` corrupted `{10}` | Prefix replacement | Avoid two-digit indexes, or format yourself |
| Translation not used | Locale not loaded, or fallback matched first | Load the exact locale |
| Older text wins | Later loads merge over earlier entries | Load the most specific file last |
| A later source is ignored | An earlier delegate returned the code | Make it throw on a miss, or reorder |
| `MessageSourceException` | Every delegate failed, no default | Provide `defaultMessage` |
| `IllegalStateException` | `getMessageSource` before setup | Read it after context setup |
| `InvalidArgumentException` | `getMessage` before setup | Same |
| Missing file is not reported | Empty asset content | Check the path and the parse error |

Some of these deserve more detail:

- **Mutable default.** `Locale.DEFAULT_LOCALE` is a static field, not a
  constant. Reassigning it changes `isDefault`, the default of new sources, and
  any fallback that reads it. Set it once at startup.
- **Unexported helpers.** `DelegatingMessageSource` and the three concrete
  loaders live under `src/`. Import them directly only if you accept that the
  path can move.
- **Delegate shadowing.** `DelegatingMessageSource` treats any returned string
  as a hit. Since `AbstractMessageSource` returns the code on a miss, an early
  source can hide every later one.
- **`copyWith` cannot clear.** Passing null keeps the current part, contrary to
  some inline examples. Build a new `Locale` to drop a part.
- **Variant case.** Map keys and equality use the stored variant case, while
  `matches` compares normalized values. Loading under `fr-CA-Quebec` and
  looking up `fr-CA-quebec` does not hit the exact entry.
- **Concurrency.** A `ConfigurableMessageSource` is a pair of mutable maps with
  no synchronization. Load messages before serving requests, not while other
  code reads them.

For where the source lives in the container, see
[Application context](./application-context.md); for configuration classes and
properties, see [Configuration](./configuration.md); for pod discovery, see
[Components and scanning](./components-and-scanning.md).
