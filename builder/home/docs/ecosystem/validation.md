---
title: Validation
description: Declare constraints on DTO fields and method parameters with jetleaf_validation — built-in constraints, groups, @Valid, custom validators, and reports.
---

# Validation

`jetleaf_validation` provides annotation-driven validation for method parameters, return values, and arbitrary objects. Parameter constraints are applied before the intercepted method executes and return-value constraints after it returns; a violation in the interception layer raises a `ConstraintViolationException` carrying a full `ValidationReport`.

## Add and import

```yaml title="pubspec.yaml"
dependencies:
  jetleaf: ^2.1.2
  jetleaf_validation: ^2.1.0
```

```dart
import 'package:jetleaf_validation/jetleaf_validation.dart';
```

`ValidationAutoConfiguration` registers the `ValidationFactory` pod and activates interception for methods and parameters that carry `@Validated` or constraint annotations. Run `jl build` after changing annotations so generated metadata includes them.

## Three ways validation runs

- **On an intercepted method.** `@Validated()` on a method or parameter is handled by a generated proxy through `ValidationFactory`. This is the only automatic path, and it covers any proxied pod, including a controller if the controller itself is proxied.
- **On a return value.** Constraints on the return type are validated after the method returns, when the method or return class is marked `@Validated`.
- **Programmatically.** `ValidationFactory().validate(...)` returns a report you can inspect.

`jetleaf_web` does not depend on `jetleaf_validation`, so there is no web-boundary validation during argument resolution: a `@RequestBody` parameter is deserialized but not validated unless the controller method is intercepted by the validation proxy.

All three use the same constraints and produce the same report.

## How the pieces fit

Constraint annotations become metadata during `jl build`. At runtime the validator reads that metadata, runs each constraint's `ConstraintValidator`, and collects violations into a `ValidationReport`. The `Validator` API returns the report; only the interception layer throws `ConstraintViolationException`.

Groups filter which constraints run. `@Valid` decides whether nested objects are visited. A constraint with no group belongs to `DefaultGroup`.

Because the metadata is generated, a newly added constraint needs a rebuild before it is enforced.

## Constraints

| Annotation | Applies to | Passes when |
| --- | --- | --- |
| `@NotNull()` | Any nullable value | Value is not `null`. |
| `@NotEmpty()` | `String`, `Iterable`, `Map` | Value is non-null and has at least one element or character. |
| `@NotBlank()` | `String` | Value is non-null and contains non-whitespace characters. |
| `@Email({pattern})` | `String` | Value is a valid email; `null` is ignored unless combined with `@NotNull`. |
| `@Size({min, max})` | `String`, collections, maps, `num` | Length, element count, or numeric value is within the inclusive range. |
| `@Min(value)` | `num` | Value is greater than or equal to `value`. |
| `@Max(value)` | `num` | Value is less than or equal to `value`. |
| `@Positive()` | `num` | Value is greater than `0`. |
| `@Negative()` | `num` | Value is less than `0`. |
| `@Pattern(regexp)` | `String` | Value matches the regular expression. |
| `@InFuture()` | `DateTime` | Date is in the future. |
| `@InPast()` | `DateTime` | Date is in the past. |

Every constraint accepts `message:` to override its default message and `groups:` to assign validation groups:

```dart title="lib/create_user.dart"
class CreateUser {
  @NotBlank()
  String name;

  @Email(message: 'Enter a valid work email')
  String email;

  @Size(min: 8, max: 72)
  String password;

  @Min(18)
  int age;

  @Pattern(r'^[a-z0-9-]+$', message: 'Username may only contain lowercase letters, digits, and dashes')
  String username;

  CreateUser({
    required this.name,
    required this.email,
    required this.password,
    required this.age,
    required this.username,
  });
}
```

`null` values pass `@Email`, `@Size`, `@Min`, `@Max`, `@Positive`, `@Negative`, `@Pattern`, `@InFuture` and `@InPast`; they fail `@NotNull`, `@NotEmpty` and `@NotBlank`. Combine `@NotNull()` with another constraint when a field is mandatory.

`@NotEmpty` only checks `String`, `Iterable` and `Map`; other non-null objects pass. `@Pattern` uses `RegExp.hasMatch`, so it matches a substring unless the pattern is anchored with `^` and `$`.

## Validating method parameters

`@Validated` marks a method or parameter for interception:

```dart title="lib/user_service.dart"
@Service()
class UserService {
  @Validated()
  Future<User> register(@Validated() CreateUser draft) async {
    return _users.save(User()..name = draft.name..email = draft.email);
  }

  Future<void> updateEmail(
    @Validated() @NotNull() String userId,
    @Validated() @Email() String email,
  ) async {
    // runs only when both parameters satisfy their constraints
  }
}
```

- On a **method**, `@Validated()` validates parameters that carry constraints or `@Validated()`.
- On a **parameter**, `@Validated()` triggers validation of that parameter.
- No `@Validated()` is needed on a constraint annotation itself; constraints attach to a parameter or field.

`jetleaf_web` does not validate request bodies during argument resolution, and there is no default web mapping for `ConstraintViolationException`: it is a plain runtime exception, so an unhandled one becomes a `500`. If a controller is intercepted by the validation proxy, or you validate explicitly, add an `@ExceptionHandler` in your `@RestControllerAdvice` to return a structured `422` or `400` payload.

## Nested objects with `@Valid`

By default validation does not recurse into nested objects. Annotate a field with `@Valid()` to cascade validation to the nested object's constraints. `@Valid` targets fields only; on a parameter, cascading is triggered by `@Validated` when the parameter type itself has constraints. Collection elements are not traversed: `@Valid List<Address>` validates the list, not each address.

```dart title="lib/order_request.dart"
class OrderRequest {
  @Valid()
  @NotNull()
  ShippingAddress address;

  @Size(min: 1)
  List<OrderLine> lines;

  OrderRequest({required this.address, required this.lines});
}

class ShippingAddress {
  @NotBlank()
  String street;

  @NotBlank()
  String city;

  @Pattern(r'^\d{5}$')
  String postalCode;

  ShippingAddress({
    required this.street,
    required this.city,
    required this.postalCode,
  });
}
```

`@Valid` accepts group types, for example `@Valid([ClassType<AdminGroup>()])`, but they are currently ignored. Group selection comes from a programmatic override or from `@Validated`.

## Validation groups

Groups let one model carry different rules for different operations. Pass group classes to `@Validated` or set `groups:` on a constraint:

```dart title="lib/account.dart"
final class CreateGroup {}
final class UpdateGroup {}

class Account {
  @NotNull(groups: [ClassType<CreateGroup>()])
  String? id;

  @NotBlank(groups: [ClassType<CreateGroup>(), ClassType<UpdateGroup>()])
  String name;

  @Email(groups: [ClassType<CreateGroup>()])
  String email;

  Account({this.id, required this.name, required this.email});
}

@Service()
class AccountService {
  @Validated([ClassType<CreateGroup>()])
  Future<Account> create(
    @Validated([ClassType<CreateGroup>()]) Account draft,
  ) async {
    return _accounts.save(draft);
  }
}
```

Constraints without explicit groups belong to `DefaultGroup`. When a validation call specifies groups, only constraints whose groups intersect the active set are evaluated, and ungrouped constraints are excluded unless `DefaultGroup` is included explicitly.

Note the two different types: annotations take `List<ClassType>` (`groups:` or `@Validated([...])`), while the programmatic API takes `Set<Class>`.

Group resolution, in order: a programmatic override, `@Valid` on the primary target, `@Validated` on the fallback class, `@Validated` on the primary target, then `DefaultGroup`.

## Validation reports and exceptions

`ValidationFactory` is the validator pod (`jetleaf.validation.factory`). You can validate programmatically:

```dart title="lib/account_validator.dart"
final validator = context.getPod<ValidationFactory>(); // jetleaf.validation.factory
final report = validator.validate(user, Class<User>(), {ClassType<CreateGroup>().toClass()});

if (!report.isValid()) {
  for (final violation in report.getViolations()) {
    print('${violation.getPropertyPath()}: ${violation.getMessage()}');
  }
}

final emailErrors = report.getViolationsForProperty('email');
```

When a `@Validated` method is intercepted, a failed report is thrown as `ConstraintViolationException` with the `report` property. In a service or advice handler:

```dart title="lib/user_service.dart"
try {
  await _users.register(draft);
} on ConstraintViolationException catch (e) {
  final violations = e.report.getViolations();
  // map to API error fields
}
```

`Validator` also offers `validateProperty(target, targetClass, propertyName, [groups])` and `forExecutables()` for `validateParameters` / `validateReturnValue`. To check a single value against one annotation, call `ConstraintValidator.isValid(value, annotation, context)`, where `context` is a `ValidationContext` such as `SimpleValidationContext(environment)`.

`ValidationFactory()` has an application-context dependency (`getEnvironment()` reads it), so resolve the pod instead of constructing it in application code.

## Custom constraints

Define an annotation by extending `WhenValidating`, then implement a `ConstraintValidator<Annotation, ValueType>` and attach it with `@Constraint([...])`:

```dart title="lib/strong_password.dart"
@Target({TargetKind.field, TargetKind.parameter})
@Constraint([StrongPasswordConstraintValidator()])
final class StrongPassword extends WhenValidating {
  const StrongPassword({super.message = 'Password is too weak', super.groups, super.payloads});
}

final class StrongPasswordConstraintValidator
    implements ConstraintValidator<StrongPassword, String> {
  const StrongPasswordConstraintValidator();

  @override
  bool isValid(String? value, StrongPassword annotation, ValidationContext context) {
    if (value == null || value.length < 12) return false;
    return RegExp(r'[A-Z]').hasMatch(value) && RegExp(r'[0-9]').hasMatch(value);
  }
}
```

Use `@StrongPassword()` on fields or method parameters like any built-in constraint. Validators should be stateless, thread-safe and const-constructible. `@Constraint` must sit directly on the annotation class.

`getMessage(properties)` interpolates `{key}` placeholders from the map you pass. The engine currently supplies the `@Constraint` meta-annotation's fields, not the concrete constraint's, so default messages containing `{min}`, `{max}`, `{value}` or `{regexp}` are emitted literally. Compose the message yourself if you need those values.

`@Constraint` takes a list of validators. Built-in constraints and custom annotations can each carry multiple validators when one rule needs several checks.

## API reference

| Type | Key members |
| --- | --- |
| `Validator` | `validate(target, targetClass, [groups])`, `validateProperty(target, targetClass, propertyName, [groups])`, `forExecutables()` |
| `ExecutableValidator` | `validateParameters(...)`, `validateReturnValue(...)` |
| `ValidationReport` | `isValid()`, `getViolations()`, `getViolationsForProperty(name)`, `getFirstViolationMessage()` |
| `ConstraintViolation` | `getMessage()`, `getPropertyPath()`, `getInvalidValue()`, `getGroups()`, `getPayloads()`, `getConstraintAnnotation()`, `getSource()` |
| `ConstraintViolationException` | `report`, `allViolations` |

Concrete implementations (`SimpleValidationReport`, `SimpleValidationContext`, `DetailedConstraintViolation`) are exported for tests and custom integrations. Every constraint also accepts `payloads:`; violations expose them through `getPayloads()`, though no built-in validator consumes them.

## Current limitations

- `jetleaf_web` does not validate controller arguments, and `ConstraintViolationException` has no default 4xx mapping.
- `@Valid` is field-only, its `groups` are ignored, and collection elements are not traversed.
- Violation property paths are flat: a nested failure is reported as `street`, not `address.street`.
- There are no class-level or cross-field constraints.
- Built-in message placeholders such as `{min}` are not interpolated by the engine.

## Common failures

| Symptom | Cause | Fix |
| --- | --- | --- |
| Validation never runs | No `@Validated()`, or a stale build | Add it and run `jl build` |
| Nested fields are skipped | No `@Valid()` on the field | Add `@Valid()` |
| Group constraints are ignored | The wrong group was passed | Pass the group to `@Validated` |
| `null` passes `@Email` | `null` is valid unless required | Combine with `@NotNull()` |
| A custom validator is not called | `@Constraint` is missing | Attach the validator |
| `500` instead of `400` or `422` | No advice handler for the exception | Add an `@ExceptionHandler` |
| Constraints do nothing on a self-call | The proxy was bypassed | Call through another pod |

For the HTTP side see [Request handling](../web/request-handling.md), and for the error response see [Error handling](../web/error-handling.md).
