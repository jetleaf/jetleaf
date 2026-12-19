---
title: JTL templates
description: Render HTML and text with the Jetleaf Template Language — interpolation, escaping, conditions, loops, includes, filters, expression grammar, caching, and JtlFactory.
---

# JTL templates

**JTL** (Jetleaf Template Language) is a small server-side template engine for HTML pages, fragments, and text such as emails. It is used by view controllers and `@WebView` classes in `jetleaf_web`, and can also be used standalone.

JTL is intentionally simple. Its parser is regex-based, its expression language is a handful of operators, and it is not thread-safe. Knowing those limits up front saves a lot of debugging.

## How rendering works

1. `JtlTemplate(location, attributes)` pairs a template location with the model.
2. `JtlFactory.render` looks up the location in the `TemplateCache`. On a hit it returns the cached `SourceCode` immediately.
3. On a miss, the asset builder resolves the template source: an `AssetResource`, application resources, or your own store.
4. The renderer parses the source and processes it in a fixed order: includes, loops, conditions, filters, then variables.
5. Each pass recursively re-renders block bodies, so a loop body can contain a condition and `{{this}}`.
6. The variable resolver walks dotted paths across maps and objects for each `{{ ... }}`.
7. Escaped output is collected into a `SourceCode`, which is cached by location and returned by `render`.

The processing order has consequences. Includes are expanded first, so an include inside a `{{#each}}` renders once with the outer context, not once per item, and an include inside a false `{{#if}}` is still resolved. Later passes scan the output of earlier ones, so a filter that returns `{{secret}}` will be interpolated.

## Add and import

```yaml title="pubspec.yaml"
dependencies:
  jtl: ^2.1.0
```

```dart
import 'package:jtl/jtl.dart';
```

`jtl` does not re-export `jetleaf_core`. If you construct `AssetResource` or an `AssetBuilder`, also import `package:jetleaf_core/lang.dart`.

When `jetleaf_web` is present, its auto-configuration registers a `Jtl` pod (a `JtlFactory`) plus separate pods for `TemplateCache`, `AssetBuilder`, `TemplateFilterRegistry`, `TemplateExpressionEvaluator`, `TemplateVariableResolver` and `TemplateRenderer`. All are conditional on a missing pod, so your own definitions win.

## Rendering a template

```dart title="lib/welcome_renderer.dart"
import 'package:jetleaf_core/lang.dart';
import 'package:jtl/jtl.dart';

final jtl = JtlFactory();

const templateHtml = '''
<!DOCTYPE html>
<html>
<head><title>{{title}}</title></head>
<body>
  <h1>Welcome, {{user.name}}!</h1>
  <p>Email: {{user.email}}</p>
</body>
</html>''';

final template = JtlTemplate('views/welcome.html', {
  'title': 'JTL Showcase',
  'user': {
    'name': 'Alice Johnson',
    'email': 'alice@jetleaf.dev',
  },
});

final source = jtl.render(template, AssetResource(templateHtml));
print(source.getRenderedContent());
```

- `JtlTemplate(location, attributes)` pairs a template location/identifier with a map of model attributes. When you pass the source as the second `render` argument, the location is only the cache key; it is not read from disk.
- `JtlFactory.render(template, [built])` returns a `SourceCode` whose `getRenderedContent()` is the final string.
- `AssetResource(Object source)` wraps inline content or an `Asset`.

## Caching

The cache key is the template location and nothing else. That is a correctness hazard, not just a performance feature:

- Rendering the same location with different attributes returns the first result. The variable resolver is also not updated on a cache hit.
- A different `built` asset for the same location is ignored, and `SourceCode.getAsset()` returns the first asset.
- A missing template renders to an empty string and that empty result is cached.

Invalidate with `getCache().remove(location)`, `getCache().invalidateCache()`, or `InMemoryTemplateCache.evictMatchingAssets(paths)` for hot reload.

A related trap: `getRenderer()` is lazy and captures the filter registry and asset builder when it is first created. Calling `setFilterRegistry` or `setAssetBuilder` afterwards does not update an existing renderer; call `setTemplateRenderer` too, or configure before the first render. Changes to the variable resolver, expression evaluator and cache do take effect.

## Template syntax

| Feature | Syntax | Notes |
| --- | --- | --- |
| Variable | `{{name}}` | Resolves an attribute or dotted path such as `{{user.name}}`. Missing values render as an empty string. |
| Escaping | Automatic | Values are HTML-escaped. |
| Filter | `{{name \| uppercase}}` | Applies a registered filter; chain with more `\|`. Filters take no arguments. |
| Condition | `{{#if condition}}...{{/if}}` | Renders the block when the expression is truthy. |
| Loop | `{{#each items}}...{{/each}}` | Repeats the block for each element of a `List`. |
| Include | `{{> partialName}}` | Inlines another template. A missing include leaves `<!-- Include: name -->`. |

Supported: variables, dotted paths, `#if`, `#each`, includes, filters, `this`, `@index`, `@first`, `@last`.

Not supported:

- `{{else}}` or inverted sections.
- Nesting the same block type. Nested `#if` inside `#if`, or `#each` inside `#each`, produces broken output.
- Triple-brace unescaped output (`{{{name}}}` is parsed as a variable named `{name`).
- Comments (`{{! ...}}` is treated as a variable).
- Filter arguments (`{{x | substring 3}}` looks for a filter literally named `substring 3`).
- Whitespace control, `{{#with}}`, or partial arguments.
- `{{#each}}` over anything but a `List`.

## Conditions and expressions

```html title="templates/nav.jtl"
{{#if user.isAdmin}}
  <a href="/admin">Admin</a>
{{/if}}
```

`DefaultExpressionEvaluator` supports:

- Operators: `&&`, `||`, `==`, `!=`, `>`, `<`, `>=`, `<=`, `??`.
- Literals: single- or double-quoted strings, integers, doubles, `true`, `false`, `null`.
- Variables and dotted paths through the template context.

The semantics are not Dart's:

- Truthiness: `null` is false, `bool` is itself, a non-empty `String` is true, a non-zero number is true, a non-empty `List`/`Map` is true, anything else is true. The strings `"false"` and `"0"` are truthy.
- There is no unary `!`, no parentheses, no arithmetic and no function calls.
- `&&` is split before `||`, so `a || b && c` evaluates as `(a || b) && c`, not the usual precedence.
- `??` is evaluated after comparisons, so `a ?? b == c` is parsed surprisingly.
- Ordering comparisons coerce non-numeric operands to `0`; `'21' > 18` is false. `==`/`!=` compare raw values, so `25` and `'25'` differ.
- A missing variable or malformed expression evaluates to `false`; exceptions are swallowed.

## Loops

Inside a loop these context variables are available:

| Variable | Value |
| --- | --- |
| `this` | The current item. Access nested or object fields with `{{this.name}}`. |
| `@index` | Zero-based index of the item. |
| `@first` | `true` for the first item. |
| `@last` | `true` for the last item. |

```html title="templates/users.jtl"
<ul>
{{#each users}}
  <li class="{{#if @first}}first{{/if}}">
    {{@index}}. {{this.name}} — {{this.email}}
  </li>
{{/each}}
</ul>
```

A value that is not a `List` renders nothing: `Set`, `Map`, `Iterable` and single objects are all skipped.

## Variable resolution and escaping

Dotted paths are split on `.` and trimmed. Each step navigates a `Map`, then falls back to an object property: a field, then a zero-argument method named `property` or `getProperty`. Object property access uses Jetleaf's runtime reflection, so it works for classes known to the generated registry (inside a built Jetleaf app), not for arbitrary classes in a standalone script. Maps always work.

Value rendering: `null` becomes `''`, booleans become `true`/`false`, a `List` joins its elements with `, `, a `Map` uses `toString()`, and everything else uses `toString()`.

Escaping replaces `&`, `<`, `>`, `"` and `'` (in that order) with HTML entities. It applies to `{{variable}}` output and to filtered output. It is skipped only when the filter chain contains a filter named exactly `htmlescape`; registering your own filter under that name disables escaping regardless of what it returns. There is no raw-output syntax.

## Filters

Register filters on the `TemplateFilterRegistry`:

```dart title="lib/filters.dart"
final jtl = JtlFactory();
final filters = jtl.getFilterRegistry();

filters.registerFilter('upper', (value) => value?.toString().toUpperCase() ?? '');
filters.registerFilter('money', (value) {
  final cents = value is int ? value : int.tryParse('$value') ?? 0;
  return '\$${(cents / 100).toStringAsFixed(2)}';
});
```

Use them in templates:

```html title="templates/product.jtl"
<p>{{user.name | upper}}</p>
<p>Total: {{order.totalCents | money}}</p>
```

`TemplateFilter` is `Object? Function(Object? value)`: one argument, no filter arguments. `getFilter(name)` returns a filter or `null`, and an unknown filter is silently skipped.

Built-in filters are `uppercase`, `lowercase`, `trim`, `capitalize`, `titlecase`, `length`, `reverse`, `substring`, `abs`, `round`, `ceil`, `floor`, `toFixed`, `default`, `emptycheck`, `first`, `last`, `join`, `size`, `urlencode` and `htmlescape`. Some behave narrowly:

- `default` returns `''` for null or empty values; it does not take a fallback.
- `emptycheck` returns `N/A` for null or empty.
- `substring` truncates strings longer than 10 characters to 10 plus `...`.
- `round`, `ceil`, `floor` and `toFixed` only act on `double`.
- `first` and `last` return the input unchanged unless it is a non-empty `List`.
- `size` returns `0` for strings.

`TemplateFilterRegistry(false)` starts with no built-in filters.

## Custom components

`JtlFactory` exposes its collaborators for customization:

| Accessor | Returns |
| --- | --- |
| `getRenderer()` | `TemplateRenderer`; `DefaultTemplateRenderer` unless you supplied another. |
| `getFilterRegistry()` | Filter registry for `{{value \| filter}}` transforms. |
| `getCache()` | `TemplateCache` keyed by template location. |
| `getVariableResolver()` | Resolves dotted paths across maps and objects. |
| `getExpressionEvaluator()` | Evaluates `{{#if ...}}` conditions. |
| `getAssetBuilder()` | Resolves template assets before rendering. |

The constructor accepts replacements: `JtlFactory({templateCache, assetBuilder, filterRegistry, expressionEvaluator, variableResolver, renderer})`. `ConfigurableJtl` adds the matching setters (`setTemplateCache`, `setAssetBuilder`, `setFilterRegistry`, `setExpressionEvaluator`, `setVariableResolver`, `setTemplateRenderer`).

## API reference

| Type | Key members |
| --- | --- |
| `Jtl` | `getCache()`, `render(Template, [Asset? built])`, `getRenderer()`, `getVariableResolver()`, `getExpressionEvaluator()`, `getAssetBuilder()`, `getFilterRegistry()` |
| `ConfigurableJtl` | The six setters above |
| `JtlFactory` | Constructor, all getters, `render`, all setters |
| `TemplateCache` | `get(location)`, `put(location, sourceCode)`, `remove(location)`, `invalidateCache()` |
| `InMemoryTemplateCache` | Adds `evictMatchingAssets(paths)` |
| `SourceCode` | `getAsset()`, `getCodeStructure()`, `getRenderedContent()`, `getRawContent()` |
| `CodeStructure` | `getElements()`, `getType()` |
| `CodeElement` | `getOpeningTag()`, `getClosingTag()`, `getTagName()`, `getLine()`, `getContent()`, `getChildren()` |

The code structure also exposes statement types (`ConditionalStatement`, `ForEachStatement`, `IncludeStatement`) and is metadata only: it is produced by a separate regex pass and does not drive rendering. `SourceCodeBuilder` and `CodeStructureBuilder` assemble them.

## Using templates in the web layer

### With `PageView`

```dart title="lib/home_controller.dart"
@Controller()
class HomeController {
  @GetMapping(path: '/')
  PageView home() => PageView('templates/home')
    ..addAttribute('title', 'Jetleaf')
    ..addAttribute('features', featureList);
}
```

The model is more than the `PageView` attributes: the handler merges the `PageView` attributes, the `ViewContext` attributes and `contextPath`. It resolves the path through the `AssetBuilder`, requires the asset to exist, renders it, and falls back to the redirect template when configured. A missing template becomes a `ViewResolutionException` (500) here, unlike standalone rendering. The [views guide](../web/views-and-templates.md) covers `PageView`, `RenderableView` and `RenderableWebView`.

### Email templates

Render a template to a string and pass it to your mail transport:

```dart title="lib/email_service.dart"
Future<String> resetEmail(String name, String resetUrl) async {
  final jtl = JtlFactory();
  final template = JtlTemplate('templates/email/reset', {
    'name': name,
    'resetUrl': resetUrl,
  });
  final source = jtl.render(template, AssetResource(await _loadTemplate('reset')));
  return source.getRenderedContent();
}
```

## Concurrency

Nothing in JTL is synchronized. `JtlFactory` has mutable fields, `render` mutates the shared variable resolver, and `InMemoryTemplateCache` and `DefaultVariableResolver` are not thread-safe. Use one factory (or at least one resolver and cache) per isolation domain, and do not share them across isolates.

## Security

- Keep automatic HTML escaping on for all user-controlled data. The only bypass is a filter named `htmlescape`, so never register that name for untrusted markup.
- Render URLs and attributes through variables rather than concatenating untrusted input into the template source.
- When CSRF protection is enabled, expose the request's CSRF token as an attribute and include it in forms.
- Treat templates as presentation only; enforce authorization in controllers or method security.

## When a template misbehaves

| Symptom | Cause | Fix |
| --- | --- | --- |
| Values render as empty | The attribute is missing or the path is wrong | Check the model shape and the path |
| Object fields are empty | The class is not in the runtime reflection registry | Use a map or a registered class |
| HTML tags appear as text | Escaping did the right thing | Only skip it for trusted markup |
| A condition is never true | The expression grammar or truthiness differs from Dart | Check operators and precedence |
| A loop renders nothing | The value is not a `List` | Pass a `List` |
| A filter is not applied | It is not registered, or you passed arguments | Register it; filters take one argument only |
| Template not found | Wrong location or template root | Check the asset builder; standalone rendering returns an empty string |
| Output is stale after an edit | Cached by location | Remove the entry or invalidate the cache |
| New attributes are ignored | The location was already cached | Invalidate before re-rendering |
| A user can inject HTML | A filter named `htmlescape` was registered for user input | Keep escaping on |

For the web return-value side see [Views and templates](../web/views-and-templates.md), and for standalone email rendering see the example above.
