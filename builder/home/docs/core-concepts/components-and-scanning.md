---
title: Components and scanning
description: Stereotype annotations, custom meta-annotations, component scanning, profiles, and conditional registration.
---

# Components and scanning

During startup Jetleaf scans your application package for classes that should become pods. This page explains which annotations make a class discoverable, how to shape the scan, and how to register pods conditionally.

## How scanning works

The runtime scan follows this order:

1. Classes of the target Dart package are enumerated from the generated materialized-library metadata (`jl build` records every class, annotation, constructor, field and method).
2. Conditions are evaluated for the class.
3. Exclude filters are applied.
4. Include filters are applied.
5. Survivors become pod definitions and are instantiated by the container.

Conditions run *before* filters, and each condition sees the definitions registered so far. A separate configuration-class phase runs first: it parses `@Configuration` classes, collects `@ComponentScan` filters from all of them, registers `@AutoConfiguration` imports directly, adds imported packages to the scan set, scans, and then registers surviving definitions after condition checks.

In an AOT build, `registry_pods.g.dart` also registers pods directly at startup, so scanning and pre-registration are two paths to the same registry.

## Stereotype annotations

Stereotypes are annotations that mark a class as a component. They are semantically specialized but share the same registration behavior.

| Annotation | Intended layer | Typical responsibility |
| --- | --- | --- |
| `@Component` | Any layer | Generic managed component. |
| `@Service` | Service layer | Business logic and orchestration. |
| `@Repository` | Persistence layer | Data access components and repositories. |
| `@Controller` | Presentation layer (web module) | View controllers that return view names. |
| `@RestController` | Presentation layer (web module) | REST controllers whose return values are serialized. |
| `@Configuration` | Configuration | Declares `@Pod` factory methods and configuration. |
| `@ConfigurationProperty` | Configuration | Binds a group of environment properties to typed fields. |

Most stereotypes accept an optional pod name:

```dart title="lib/user_service.dart"
@Service('userService')
class UserService { /* ... */ }
```

`@ConfigurationProperty` is the exception: it has no name parameter. For `@Controller`/`@RestController` the positional value is the base route path, not a pod name.

If you omit the name, the class name is decapitalized but leading acronyms are preserved: `UserService` becomes `userService` and `URLService` stays `URLService`. `@Named` overrides every other naming source.

Only `@Component`, `@Service` and `@Configuration` are core default scan filters. `@Repository` is added by `jetleaf_data`, and `@Controller`/`@RestController` by `jetleaf_web`.

## Scanning your package

Annotating the root application class with `@JetleafApplicationStarter()` enables component scanning for the Dart package and activates auto-configuration:

```dart title="lib/app.dart"
@JetleafApplicationStarter()
class MyApplication {}
```

You can fine-tune scanning with `@ComponentScan` on a configuration class or the starter:

```dart title="lib/app_scan_config.dart"
@ComponentScan(
  basePackages: ['my_api'],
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

- `basePackages` / `basePackageClasses` - where to scan. `basePackages` are **Dart package names** such as `my_api`, not directory paths; every library in a package shares that name, so the whole package (all subdirectories) is covered. The declaring configuration class's package is always added.
- `includeFilters` / `excludeFilters` - regex, annotation, assignable type, or custom type filters. Filters declared by one `@ComponentScan` are accumulated and applied to every scan.
- `useDefaultFilters` - whether the core stereotypes (`@Component`, `@Service`, `@Configuration`) are detected automatically (default `true`).
- `scopeResolver` and `nameGenerator` - plug in custom scope and naming strategies.

## Custom stereotype annotations

An annotation meta-annotated with `@Component` (or another stereotype) can act as a stereotype. In AOT builds the writer resolves stereotypes through superclasses, interfaces and meta-annotations, so components carrying it are discovered. The runtime `AnnotationTypeFilter` matches the declaring annotation exactly and does not expand meta-annotations, which is why build-time registration matters.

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
  // Registered as a singleton pod, named "stripeGateway".
}
```

Conditional annotations can be composed: a custom annotation meta-annotated with `@ConditionalOnProperty` participates in condition evaluation, because `ConditionEvaluator` searches meta-annotations recursively. Lifecycle hooks cannot be composed this way: `@OnApplicationReady` targets methods only.

## Conditional components

Conditions control whether a component, configuration, or `@Pod` method is registered. All conditions on one source are ANDed and evaluated before instantiation.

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

Every listed name is checked (AND across names). A missing name fails unless `matchIfMissing` is true. A present value must equal `havingValue` case-insensitively, or must not be `"false"` when `havingValue` is omitted.

### Profile conditions

```dart title="lib/database_services.dart"
@Service()
@Profile(['dev'])
class DevDatabaseService implements DatabaseService { /* ... */ }

@Service()
@Profile.not(['prod'])
class DebugProbeService { /* ... */ }
```

The semantics differ between the annotations:

- `@Profile(['a', 'b'])` requires **all** listed profiles to be active.
- `@Profile.not([...])` requires **none** of them to be active.
- `@ConditionalOnProfile(['a', 'b'])` requires **any** of them.

Only direct annotations are considered for `@Profile`. The `!`, `&`, `|` expression syntax belongs to `Environment.matchesProfiles`/`Profiles.of`, not to `@Profile`.

### Pod and class presence

```dart title="lib/messaging_auto_configuration.dart"
@Configuration()
@ConditionalOnClass([ClassType<MessageBroker>()])
class MessagingAutoConfiguration { /* ... */ }

@Configuration()
@ConditionalOnMissingPod(values: [ClassType<CacheManager>()])
class DefaultCacheConfiguration { /* ... */ }
```

Other conditions include `@ConditionalOnMissingClass`, `@ConditionalOnPod`, `@ConditionalOnDart` (version ranges), `@ConditionalOnAsset` (resource existence) and `@ConditionalOnExpression`.

### Conditional reference

| Annotation | Constructor | Passes when |
| --- | --- | --- |
| `@Conditional(...)` | List of `Condition` instances | Every condition returns true. |
| `@ConditionalOnProperty` | `prefix`, `names`, `havingValue`, `matchIfMissing` | See above; AND across names. |
| `@ConditionalOnClass` | positional list | All resolve. |
| `@ConditionalOnMissingClass` | positional list | All are absent. |
| `@ConditionalOnPod` | positional list | All type and name references exist. |
| `@ConditionalOnMissingPod` | `values:`, `ignoredTypes:` | Intended as "all absent", but with both lists non-empty it passes if *one* referenced pod is missing. |
| `@Profile` | positional list, `negate` | ALL active (or ALL inactive with negation). |
| `@ConditionalOnProfile` | positional list | ANY active. |
| `@ConditionalOnDart` | `version`, optional `range` | Exact version or range containment. |
| `@ConditionalOnAsset` | `asset` | The asset exists. |
| `@ConditionalOnExpression` | `expression` | The resolved value is non-null - a boolean `false` still passes. |

### Custom conditions

Implement `Condition`:

```dart
abstract interface class Condition {
  Future<bool> matches(ConditionalContext context, Annotation annotation, Source source);
}
```

To create a custom conditional *annotation*, extend `WhenConditional` and meta-annotate it with `@Conditional([MyCondition()])`. `@Conditional` takes condition instances, not classes. Conditions run with access to the environment and the annotation source being evaluated.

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

Component scanning at runtime is driven by metadata produced at build time. The scanner enumerates classes from the generated registries under `lib/_jetleaf/main/` rather than reflecting over arbitrary source, and the AOT pod registry registers components directly. When you add or rename classes, rerun `jl build` (or let `jl dev` rebuild).

If a component is unexpectedly missing, check:

1. The class carries a stereotype or is declared by a `@Pod` method.
2. It is inside the scanned Dart package or imported by `@Import`.
3. Its condition evaluates to true for the active profiles and properties.
4. The generated registry is up to date (`jl build`).

## Ordering components

`@Order(n)` controls ordering for components that participate in ordered pipelines - interceptors, ordered collections of injected candidates, exit code generators - and for direct listener objects. Lower values have higher precedence. It does not order `@EventListener` methods or runners (runners use `getOrder()`).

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
| Two pods have the same name | Duplicate definitions | Rename one; `@Primary` does not resolve name collisions |
| A custom annotation does nothing | It is not meta-annotated with a stereotype | Annotate it with `@Component()` |
