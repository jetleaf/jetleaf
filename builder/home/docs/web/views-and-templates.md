---
title: Views and templates
description: Render server-side HTML with view controllers, @WebView, RenderableView, RenderableWebView, PageView, and the JTL template engine.
---

# Views and templates

Jetleaf supports server-rendered HTML alongside REST APIs. A view is an object that renders request data to a string or template path. Views are discovered either from `@WebView` classes or from `@Controller` methods, and templates are rendered with the **JTL** (Jetleaf Template Language) engine.

## How a view is rendered

A handler that returns a view does not write HTML itself. The return value handler recognises the view type, and rendering happens in two stages:

1. **Resolve the descriptor.** For `PageView`, that means the template path plus model attributes. For `RenderableView`, it is the HTML string the view built.
2. **Render.** The JTL engine loads the template and evaluates it against the model.

The result is written as the response body with the negotiated content type, usually `text/html`. If the template cannot be resolved, the `PageView` fallback is used when configured. Otherwise the failure reaches exception resolution.

Views and REST responses share the dispatcher, the filter chain and content negotiation. Only the return value handler differs.

## Ways to render HTML

| Approach | Base | Best for |
| --- | --- | --- |
| `RenderableView` | `@WebView('/route')` class implementing `render(ViewContext)` returning HTML | Small, self-contained pages built with Dart string interpolation. |
| `RenderableWebView` | `@WebView('/route')` class returning a `PageView` | Pages backed by a reusable template and model attributes. |
| `@Controller` method | Class annotated `@Controller` returning a view name or `PageView` | Traditional controllers that choose views dynamically. |
| `PageView` | Returned from any view or controller | Template path plus attributes, status, and redirect fallback. |

## `@WebView` with `RenderableView`

Extend `RenderableView` and implement `render(ViewContext context)` returning a full HTML string:

```dart title="lib/welcome_view.dart"
@WebView('/welcome')
final class WelcomeView extends RenderableView {
  @override
  Future<String> render(ViewContext context) async {
    final name = context.getQueryParam('name') ?? 'Guest';
    return '''
<!DOCTYPE html>
<html lang="en">
<head><meta charset="UTF-8"><title>Welcome</title></head>
<body>
  <h1>Welcome, $name!</h1>
</body>
</html>
''';
  }
}
```

The route is mapped with `GET` by default. Set a different method with the second/third arguments:

```dart title="lib/subscribe_view.dart"
@WebView('/subscribe', false, HttpMethod.POST)
final class SubscribeView extends RenderableView { /* ... */ }
```

`ignoreContextPath` (default `false`) controls whether the global context path prefixes the route.

## `@WebView` with `RenderableWebView`

Extend `RenderableWebView` to render a JTL template and populate its model:

```dart title="lib/forgot_password_view.dart"
@WebView('/forgot-password/{email}')
final class ForgotPasswordView extends RenderableWebView {
  @override
  Future<PageView> render(ViewContext context) async {
    final email = context.getPathVariable('email') ?? '';
    return PageView('templates/forgot-password')
      ..addAttribute('email', email)
      ..addAttribute('message', email.isEmpty
          ? 'Enter your email to reset your password.'
          : 'A reset link has been sent to $email.');
  }
}
```

`PageView` is a fluent view descriptor:

```dart title="lib/profile_controller.dart"
PageView('templates/users/profile')
  ..addAttribute('user', user)
  ..addAttribute('isEditable', canEdit)
  ..setStatus(HttpStatus.OK)
  ..setRedirectPath('templates/errors/access-denied')
  ..setRedirectStatus(HttpStatus.FORBIDDEN);
```

- The first argument is the template path (file name without extension or with `.html`/`.jtl`, resolved by the template engine).
- `addAttribute(name, value)` adds a model entry.
- `setStatus` sets the HTTP status on success.
- `setRedirectPath` / `setRedirectStatus` configure a fallback template when the primary cannot be resolved.

## The `ViewContext`

`ViewContext` exposes request data to views:

| Method | Returns |
| --- | --- |
| `getPathVariable(name)` | Path variable value or `null`. |
| `getQueryParam(name)` | Query parameter value or `null`. |
| `getHeader(name)` | Request header value or `null`. |
| `getSessionAttribute(name)` | Session attribute or `null`. |
| `getAttribute(name)` | Request attribute. |
| `setViewAttribute(name, value)` | Add a model attribute to propagate to the template. |
| `setViewAttributes(Map)` | Add several attributes at once. |
| `getRequest()` | The underlying `ServerHttpRequest`. |
| `getResponse()` | The underlying `ServerHttpResponse`. |

## View controllers

Annotate a class with `@Controller` and return a view name or `PageView`:

```dart title="lib/home_controller.dart"
@Controller()
class HomeController {
  final ArticleService _articles;

  HomeController(this._articles);

  @GetMapping(path: '/')
  Future<PageView> home() async {
    final latest = await _articles.latest(limit: 5);
    return PageView('templates/home')
      ..addAttribute('articles', latest);
  }
}
```

`@Controller` classes can mix view-returning and data-returning handlers when using `ResponseBody` or `@RestController` for the API portion. Keeping APIs in `@RestController` and pages in views or `@Controller` is the common separation.

## Template syntax (JTL)

Templates use `{{ expression }}` for escaped interpolation and blocks for control flow. A minimal template:

```html title="resources/templates/home.jtl"
<!DOCTYPE html>
<html>
<head><title>{{title}}</title></head>
<body>
  <h1>{{heading}}</h1>
  <ul>
  {{#each articles}}
    <li><a href="/articles/{{id}}">{{title}}</a></li>
  {{/each}}
  </ul>
</body>
</html>
```

- `{{ variable }}` HTML-escapes values by default, protecting against cross-site scripting when rendering user input.
- Dotted paths such as `{{user.name}}` traverse maps and objects.
- Filters transform values with `{{ value | filter }}`; register custom filters in the template engine's filter registry.
- Includes and conditionals compose layouts and partials. See the [JTL guide](../ecosystem/jtl.md) for the full template language and programmatic API.

## Standalone template rendering

For emails, reports, or previews, render JTL outside the web layer:

```dart title="lib/email_renderer.dart"
final jtl = JtlFactory();
final template = JtlTemplate('templates/email.jtl', {
  'name': 'Ada',
  'resetUrl': 'https://app.example.com/reset/abc',
});
final html = jtl.render(template, AssetResource(templateSource)).getRenderedContent();
```

## Control flow in JTL

```html title="resources/templates/articles.jtl"
{{#if articles}}
  <ul>
  {{#each articles}}
    <li>{{@index}}. <a href="/articles/{{slug}}">{{title}}</a></li>
  {{/each}}
  </ul>
{{/if}}
```

`@index`, `@first` and `@last` are available inside `{{#each}}`. `{{#if}}` renders its block when the value is present and truthy. Partials and includes compose layouts.

## When a template is missing

`PageView` can carry a fallback path and status:

```dart title="lib/profile_controller.dart"
PageView('templates/users/profile')
  ..addAttribute('user', user)
  ..setRedirectPath('templates/errors/access-denied')
  ..setRedirectStatus(HttpStatus.FORBIDDEN);
```

Without a fallback, a typo in a template path surfaces through the exception resolvers, which can look like a `500` rather than a `404`. Check the path before you check the controller.

## Static assets

Serve CSS, images, and client scripts from your resources or through a dedicated controller or reverse proxy. Static files do not need a view; map a path prefix with a resource handler or let the deployment proxy serve them from `resources/static/`.

## Security considerations

- Rely on JTL's default HTML escaping for every untrusted value. Do not bypass it with raw output unless the value is trusted markup.
- Embed the CSRF token from the request attribute in forms when CSRF protection is enabled.
- Keep view templates free of business rules; prepare data in the controller or service and pass it as attributes.

## Common mistakes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `500` for a page | Template path is wrong or the template is missing | Check the path and its extension |
| Blank value in the page | Attribute was never added | Add it with `addAttribute` in the controller |
| Markup appears as text | The value was escaped, correctly | Do not bypass escaping for user input |
| XSS in a page | Raw output used on untrusted data | Escape by default and sanitize trusted markup |
| Logic creeping into templates | Decisions made in JTL | Compute in the controller and pass the result |
| JSON instead of HTML | Handler is in a `@RestController` | Use `@Controller` or a view class |

## Related documentation

- [Web overview](./overview.md)
- [Controllers](./controllers.md)
- [Responses](./responses.md)
- [Error handling](./error-handling.md)
- [JTL](../ecosystem/jtl.md)
