---
title: JTL templates
description: Render HTML and text with the Jetleaf Template Language — interpolation, escaping, conditions, loops, filters, caching, and JtlFactory.
---

# JTL templates

**JTL** (Jetleaf Template Language) is a small server-side template engine for HTML pages, fragments, and text such as emails. It is used by view controllers and `@WebView` classes in `jetleaf_web`, and can also be used standalone.

## Add and import

```yaml title="pubspec.yaml"
dependencies:
  jtl: ^2.1.2
```

```dart
import 'package:jtl/jtl.dart';
```

When `jetleaf_web` is present, its auto-configuration registers JTL components (`JtlFactory`, template cache, asset builder, filter registry) as pods and integrates rendering with view return values.

## Rendering a template

```dart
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

- `JtlTemplate(location, attributes)` pairs a template location/identifier with a map of model attributes. In the web layer the location is a template path; for standalone rendering pass the source via `AssetResource(...)` as the second `render` argument or build the template from your template store.
- `JtlFactory.render(template, [built])` returns a `SourceCode` whose `getRenderedContent()` is the final string.
- Rendered output is cached by template location in the `TemplateCache`, avoiding repeated parsing for the same template.

## Template syntax

| Feature | Syntax | Notes |
| --- | --- | --- |
| Variable | `{{name}}` | Resolves an attribute or dotted path such as `{{user.name}}`. Missing values render as an empty string. |
| Escaping | Automatic | Values are HTML-escaped (`&`, `<`, `>`, `"`, `'`) to prevent XSS. |
| Filter | `{{name \| upper}}` | Applies a registered filter; chain filters with additional `\|`. |
| Condition | `{{#if condition}}...{{/if}}` | Renders the block when the condition evaluates truthy. |
| Loop | `{{#each items}}...{{/each}}` | Repeats the block for each item in a list. |

### Conditions

```html
{{#if user.isAdmin}}
  <a href="/admin">Admin</a>
{{/if}}
```

The condition is evaluated by the template engine's expression evaluator against the template's attributes. See [Custom expression evaluation](#custom-components) below.

### Loops

Inside a loop these context variables are available:

| Variable | Value |
| --- | --- |
| `this` | The current item. Access nested or object fields with `{{this.name}}`. |
| `@index` | Zero-based index of the item. |
| `@first` | `true` for the first item. |
| `@last` | `true` for the last item. |

```html
<ul>
{{#each users}}
  <li class="{{#if @first}}first{{/if}}">
    {{@index}}. {{this.name}} — {{this.email}}
  </li>
{{/each}}
</ul>
```

### Filters

Register filters on the `TemplateFilterRegistry`:

```dart
final jtl = JtlFactory();
final filters = jtl.getFilterRegistry();

filters.registerFilter('upper', (value) => value?.toString().toUpperCase() ?? '');
filters.registerFilter('money', (value) {
  final cents = value is int ? value : int.tryParse('$value') ?? 0;
  return '\$${(cents / 100).toStringAsFixed(2)}';
});
```

Use them in templates:

```html
<p>{{user.name | upper}}</p>
<p>Total: {{order.totalCents | money}}</p>
```

`getFilter(name)` returns a registered filter or `null`. Filters receive the raw resolved value (for example `int` or `List`) and return the value inserted into the output. Output is HTML-escaped unless the filter is registered as `htmlescape`.

## Custom components

`JtlFactory` exposes its collaborators for customization:

| Accessor | Returns |
| --- | --- |
| `getRenderer()` | `DefaultTemplateRenderer` that parses and renders templates. |
| `getFilterRegistry()` | Filter registry for `{{value \| filter}}` transforms. |
| `getCache()` | `TemplateCache` keyed by template location. |
| `getVariableResolver()` | Resolves dotted paths across maps and objects. |
| `getExpressionEvaluator()` | Evaluates `{{#if ...}}` conditions. |
| `getAssetBuilder()` | Resolves template assets before rendering. |

Implement the template contracts (`TemplateRenderer`, `TemplateCache`, `TemplateVariableResolver`, `TemplateExpressionEvaluator`) or pass replacements to the `JtlFactory` constructor when you need custom behavior. Filters are registered in `TemplateFilterRegistry` and evaluated in order.

## Using templates in the web layer

### With `PageView`

```dart
@Controller()
class HomeController {
  @GetMapping(path: '/')
  PageView home() => PageView('templates/home')
    ..addAttribute('title', 'Jetleaf')
    ..addAttribute('features', featureList);
}
```

The template path is resolved by JTL's asset resolution (from application resources) and rendered with the `PageView` attributes as the model. The [views guide](../web/views-and-templates.md) covers `PageView`, `RenderableView`, and `RenderableWebView`.

### Email templates

Render a template to a string and pass it to your mail transport:

```dart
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

## Security

- Keep automatic HTML escaping on for all user-controlled data. Do not bypass it with filters that return raw markup unless the value is trusted and sanitized.
- Render URLs and attributes through variables rather than concatenating untrusted input into the template source.
- When CSRF protection is enabled, expose the request's CSRF token as an attribute and include it in forms.
- Treat templates as presentation only; enforce authorization in controllers or method security.

## Next steps

- [Views and templates in the web layer](../web/views-and-templates.md)
- [Jetson object mapping](./jetson.md)
- [Web overview](../web/overview.md)
