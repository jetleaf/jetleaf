<div align="center">

# jtl

**The Jetleaf Template Language: server-side HTML and text rendering.**

[![pub package](https://img.shields.io/pub/v/jtl.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jtl)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jtl` renders templates written in the Jetleaf Template Language: `{{variable}}` interpolation with HTML escaping, `{{#if}}` conditionals, `{{#each}}` loops, `{{> partial}}` includes, and pipe filters such as `{{name | uppercase}}`. A `JtlFactory` assembles the renderer, variable resolver, expression evaluator, filter registry, asset builder, and template cache.

## Features

- **Variable interpolation** — `{{name}}`, nested paths like `{{user.address.city}}`, and map or object property lookup.
- **Conditionals** — `{{#if expression}}...{{/if}}` with comparisons and logical operators.
- **Loops** — `{{#each items}}...{{/each}}` with `{{this}}`, `{{@index}}`, `{{@first}}`, and `{{@last}}`.
- **Includes** — `{{>header}}` resolved through an `AssetBuilder`.
- **Filters** — `{{name | uppercase | trim}}`; built-ins include `uppercase`, `lowercase`, `trim`, `capitalize`, `length`, `default`, and `htmlescape`, and custom filters are registered by name.
- **HTML escaping** — variable output is escaped by default (`&`, `<`, `>`, `"`, `'`).
- **Caching** — `InMemoryTemplateCache` stores rendered output by template location, with single-entry removal, full invalidation, and hot-reload eviction.
- **Composable engine** — `JtlFactory` accepts custom caches, asset builders, filter registries, expression evaluators, variable resolvers, and renderers.
- **Structured output** — rendering returns a `SourceCode` with `getRenderedContent()` and `getRawContent()`.

## Installation

```yaml
dependencies:
  jtl: ^2.1.0
```

```sh
dart pub get
```

```dart
import 'package:jtl/jtl.dart';
```

## Quick Start

```dart
import 'package:jetleaf_core/lang.dart';
import 'package:jtl/jtl.dart';

void main() {
  final jtl = JtlFactory();

  const html = '''
<h1>Welcome, {{user.name}}!</h1>
<p>Email: {{user.email}}</p>
<p>Escaped: {{unsafeHtml}}</p>
''';

  final template = JtlTemplate(
    'views/welcome.html',
    {
      'user': {'name': 'Alice', 'email': 'alice@jetleaf.dev'},
      'unsafeHtml': '<script>alert("XSS")</script>',
    },
  );

  final rendered = jtl.render(template, AssetResource(html));
  print(rendered.getRenderedContent());
}
```

`AssetResource` and `JtlTemplate` come from `jetleaf_core` and `jtl` respectively.

## Core Concepts

### Template

A `Template` is a location plus attributes:

```dart
abstract interface class Template {
  String getLocation();
  Map<String, Object?> getAttributes();
}
```

`JtlTemplate(location, attributes)` is the built-in implementation. The location is also the cache key.

### Engine

`Jtl` is the engine interface. `JtlFactory` implements `ConfigurableJtl` and exposes:

```dart
SourceCode render(Template template, [Asset? built]);
TemplateCache getCache();
TemplateRenderer getRenderer();
TemplateVariableResolver getVariableResolver();
TemplateExpressionEvaluator getExpressionEvaluator();
AssetBuilder getAssetBuilder();
TemplateFilterRegistry getFilterRegistry();
```

Setters on `JtlFactory` replace each component: `setTemplateCache`, `setAssetBuilder`, `setFilterRegistry`, `setExpressionEvaluator`, `setVariableResolver`, `setTemplateRenderer`.

### Rendering pipeline

```
Template (location + attributes)
  → JtlFactory.render
  → cache lookup by location
  → variable resolver receives attributes
  → DefaultTemplateRenderer
       includes {{> ...}}
       conditionals {{#if ...}}
       loops {{#each ...}}
       filters {{value | filter}}
       variables (HTML-escaped)
  → SourceCode stored in the cache
```

### Filters

`TemplateFilterRegistry.registerFilter(name, filter)` adds a filter; `getFilter(name)` returns it. A filter is `Object? Function(Object?)`.

```dart
final filters = jtl.getFilterRegistry();
filters.registerFilter('shout', (value) => '${value.toString().toUpperCase()}!!!');
print(filters.getFilter('shout')?.call('hello')); // HELLO!!!
```

## Examples

### Conditionals and loops

```dart
const html = '''
{{#if isAdmin}}
  <div>Admin access</div>
{{/if}}
<ul>
  {{#each users}}
    <li>{{@index}}: {{this.name}}</li>
  {{/each}}
</ul>
''';

final template = JtlTemplate('views/list.html', {
  'isAdmin': true,
  'users': [
    {'name': 'Alice'},
    {'name': 'Bob'},
  ],
});

print(JtlFactory().render(template, AssetResource(html)).getRenderedContent());
```

Expressions support comparisons and logical operators, for example `{{#if age >= 18}}` and `{{#if a && b}}`.

### Custom filters

```dart
final jtl = JtlFactory();
jtl.getFilterRegistry().registerFilter('money', (value) {
  final amount = (value as num).toStringAsFixed(2);
  return '\$$amount';
});

final template = JtlTemplate('views/price.html', {'price': 42.5});
print(jtl.render(template, AssetResource('Price: {{price | money}}')).getRenderedContent());
```

### Includes

```dart
const page = '<div>{{>header}}</div>';

final jtl = JtlFactory();
final template = JtlTemplate('views/page.html', {'user': 'Alice'});

print(jtl.render(template, AssetResource(page)).getRenderedContent());
```

The engine resolves `header` through the configured `AssetBuilder`; the default is `DefaultAssetBuilder`, which resolves paths in the Jetleaf asset system (falling back to file and package loading). Supply your own `AssetBuilder` when partials live elsewhere.

### Manage the cache

```dart
final jtl = JtlFactory();

jtl.render(JtlTemplate('views/home.html', {'title': 'Home'}), AssetResource('<h1>{{title}}</h1>'));

jtl.getCache().remove('views/home.html');
jtl.getCache().invalidateCache();

// Hot reload: evict the templates whose assets changed.
if (jtl.getCache() case InMemoryTemplateCache cache) {
  cache.evictMatchingAssets(['views/home.html']);
}
```

## Caveats and Limitations

- **The cache keys on template location only.** `JtlFactory.render` returns the cached `SourceCode` for a location before consulting the new attributes. Re-rendering the same location with different data returns the first output. Use a distinct location per data set, remove the entry, or supply a non-caching `TemplateCache`.
- **No raw-output syntax.** `{{value}}` is always HTML-escaped. The `htmlescape` filter marks a value as already escaped, but there is no `{{{value}}}` triple-brace form.
- **Includes need a resolving asset builder.** A prebuilt `Asset` covers the main template only; partials are looked up by name.
- **The parser is expression-oriented, not a full language.** `#if` supports the documented comparisons and logical operators; arbitrary function calls are not part of the grammar.
- **Blocks are resolved by regular expression passes.** Deeply nested blocks of the same kind are not a supported guarantee; keep templates shallow or split them into partials.
- **Rendering is synchronous.** `render` returns a `SourceCode` directly; asynchronous data loading must happen before the call.

## Testing

```sh
dart test
```

The suite covers the expression evaluator, filter registry, factory, source code, template cache, renderer, and variable resolver.

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| JTL documentation | [jetleaf.hapnium.com/docs/jtl](https://jetleaf.hapnium.com/docs/jtl) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
