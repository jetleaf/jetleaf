---
title: Components and scanning
description: Stereotype annotations, custom meta-annotations, component scanning, profiles, and conditional registration.
---

# Components and scanning

During startup Jetleaf scans your application package for classes that should become pods. This page explains which annotations make a class discoverable, how to shape the scan, and how to register pods conditionally.

## How scanning works

1. `jl build` analyzes the package and records every class, annotation, constructor, field and method in the generated registries.
2. At startup the scanner reads `lib/_jetleaf/main/` instead of inspecting classes at runtime.
3. Stereotype annotations and their meta-annotations produce candidate pod definitions.
4. Include and exclude filters narrow the set.
5. Conditions are evaluated against the environment and the definitions registered so far.
6. Surviving definitions are instantiated by the container.

The order matters. A condition sees only what has already been registered, and a class that is filtered out never reaches condition evaluation.

## Stereotype annotations

Stereotypes are annotations that mark a class as a component. They are semantically specialized but share the same registration behavior.

| Annotation | Intended layer | Typical responsibility |
| --- | --- | --- |
| `@Component` | Any layer | Generic managed component. |
| `@Service` | Service layer | Business logic and orchestration. |
| `@Repository` | Persistence layer | Data access components and repositories. |
| `@Controller` | Presentation layer | View controllers that return view names. |
| `@RestController` | Presentation layer | REST controllers whose return values are serialized. |
| `@Configuration` | Configuration | Declares `@Pod` factory methods and configuration. |
| `@ConfigurationProperty` | Configuration | Binds a group of environment properties to typed fields. |

Every stereotype accepts an optional pod name:

```dart title="lib/user_service.dart"
@Service('userService')
class UserService { /* ... */ }
```

If you omit the name, the decapitalized class name is used: `UserService` becomes `userService`.

## Scanning your package

Annotating the root application class with `@JetleafApplicationStarter()` enables component scanning for the package and its subpackages, and activates auto-configuration:

```dart title="lib/app.dart"
@JetleafApplicationStarter()
class MyApplication {}
```

You can fine-tune scanning with `@ComponentScan` on a configuration class or the starter:

```dart title="lib/app_scan_config.dart"
@ComponentScan(
  basePackages: ['package:my_api/src/services', 'package:my_api/src/controllers'],
  includeFilters: [
    ComponentScanFilter(FilterType.REGEX, pattern: '.*Controller\$'),
  ],
  excludeFilters: [
    ComponentScanFilter(FilterType.REGEX, pattern: '.*Internal.*'),
  ],
  useDefaultFilters: true,
)
@Configuration()
class AppScanConfig {}
```

`ComponentScan` supports:

- `basePackages` / `basePackageClasses` — where to scan.
- `includeFilters` / `excludeFilters` — regex, annotation, assignable type, or custom type filters.
- `useDefaultFilters` — whether the standard stereotypes are detected automatically (default `true`).
- `scopeResolver` and `nameGenerator` — plug in custom scope and naming strategies.

## Custom stereotype annotations

An annotation annotated with `@Component` (or another stereotype) becomes a stereotype itself. Components carrying it are discovered and carry the meta-annotations of the base stereotype. This is the foundation of Jetleaf's built-in annotations and is available to your own domain.

```dart title="lib/integration_adapter.dart"
@Target({TargetKind.classType})
@Component()
class IntegrationAdapter extends ReflectableAnnotation {
  const IntegrationAdapter();

  @override
  Type get annotationType => IntegrationAdapter;
}

@IntegrationAdapter()
class StripeGateway {
  // Discovered and registered as a singleton pod, named "stripeGateway".
}
```

You can also compose lifecycle or conditional annotations into your own annotations. For example, an annotation meta-annotated with `@OnApplicationReady()` will be executed during the ready phase for every component carrying it.

## Conditional components

Conditions control whether a component, configuration, or `@Pod` method is registered. All conditions are evaluated at startup before instantiation.

### Property-based conditions

```dart title="lib/billing_service.dart"
@Service()
@ConditionalOnProperty(
  prefix: 'features',
  names: ['billing.enabled'],
  havingValue: 'true',
)
class BillingService { /* registered only when features.billing.enabled=true */ }
```

### Profile conditions

```dart title="lib/database_services.dart"
@Service()
@Profile(['dev'])
class DevDatabaseService implements DatabaseService { /* ... */ }

@Service()
@Profile.not(['prod'])
class DebugProbeService { /* ... */ }
```

`@Profile(['a', 'b'])` matches when either profile is active; use `@Profile.not([...])` to invert. You can also use the more explicit `@ConditionalOnProfile(['dev'])` form.

### Pod and class presence

```dart title="lib/messaging_auto_configuration.dart"
@Configuration()
@ConditionalOnClass([ClassType<MessageBroker>()])
class MessagingAutoConfiguration { /* ... */ }

@Configuration()
@ConditionalOnMissingPod([ClassType<CacheManager>()])
class DefaultCacheConfiguration { /* ... */ }
```

Other available conditions include `@ConditionalOnMissingClass`, `@ConditionalOnPod`, `@ConditionalOnDart` (version ranges), `@ConditionalOnAsset` (resource existence), and `@ConditionalOnExpression`.

### Custom conditions

Extend `WhenConditional` and implement the evaluation logic, or use `@Conditional` with a condition class for more complex cases. Conditions run with access to the environment and the pod metadata being evaluated.

## Why conditions exist

A library cannot assume every application has a message broker, a cache manager or a database driver. Conditions let a package contribute configuration only when its prerequisites are present, and let you replace a default by registering your own pod first.

That is also why `@ConditionalOnMissingPod` is so common in auto-configuration: it makes the library's default a fallback, not a mandate.

## Importing configurations

`@Import` pulls in configuration classes explicitly. This is useful for library configuration that should be activated by an application:

```dart title="lib/app_config.dart"
@Configuration()
@Import([ClassType<MetricsAutoConfiguration>()])
class AppConfig { /* ... */ }
```

Auto-configurations use `@AutoConfiguration` and are contributed by packages through `@Import` on their `@Enable*` annotations. For example, adding `@EnableScheduling()` to the application imports `SchedulingConfiguration`.

## Generated registry interplay

Component scanning at runtime is driven by metadata produced at build time. The scanner does not reflectively inspect arbitrary classes; it reads the generated registries under `lib/_jetleaf/main/` that describe every class, annotation, constructor, field, and method in the scan graph. When you add or rename classes, rerun `jl build` (or let `jl dev` rebuild) so the registries stay current.

If a component is unexpectedly missing, check:

1. The class carries a stereotype or is declared by a `@Pod` method.
2. It is inside the scanned package or imported by `@Import`.
3. Its condition evaluates to true for the active profiles and properties.
4. The generated registry is up to date (`jl build`).

## Ordering components

`@Order(n)` controls ordering for components that participate in ordered pipelines — interceptors, event listeners, exit code generators, and collections of injected candidates. Lower values have higher precedence.

```dart title="lib/auth_interceptor.dart"
@Service()
@Order(10)
class AuthenticationInterceptor implements HandlerInterceptor { /* ... */ }
```

## When a component is missing

| Symptom | Cause | Fix |
| --- | --- | --- |
| The class is not discovered | No stereotype or meta-annotation | Add one |
| It is outside the scan | Another package | Add `@ComponentScan` or `@Import` |
| The condition is false | Active profile or property | Check the environment |
| The registry is stale | The class was added or renamed | Run `jl build` |
| The qualifier does not match | The pod name differs | Check the name or the qualifier |
| Two pods have the same name | Duplicate definitions | Rename one or mark a `@Primary` |
| A custom annotation does nothing | It is not meta-annotated with a stereotype | Annotate it with `@Component()` |
