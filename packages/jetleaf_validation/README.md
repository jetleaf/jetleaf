<div align="center">

# jetleaf_validation

**Declarative constraint validation for Jetleaf application data.**

[![pub package](https://img.shields.io/pub/v/jetleaf_validation.svg?logo=dart&logoColor=white&color=0b2ab5)](https://pub.dev/packages/jetleaf_validation)
[![Dart SDK](https://img.shields.io/badge/sdk-%5E3.9.0-blue.svg?logo=dart)](https://dart.dev)
[![license](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

</div>

---

`jetleaf_validation` validates objects, fields, and method inputs with annotations such as `@NotNull`, `@Size`, `@Email`, and `@Pattern`. Validators are plain classes implementing `ConstraintValidator`, reports collect `ConstraintViolation`s with property paths and messages, and a `ValidationFactory` ties the pieces to the Jetleaf application context.

## Features

- **Built-in constraints** — `@NotNull`, `@NotEmpty`, `@NotBlank`, `@Size`, `@Min`, `@Max`, `@Positive`, `@Negative`, `@Email`, `@Pattern`, `@InFuture`, `@InPast`.
- **Nested validation** — `@Valid` recurses into fields and collection elements.
- **Group support** — constraints carry `groups`, and validation accepts active groups.
- **Custom constraints** — extend `WhenValidating`, attach validators with `@Constraint([...])`, and implement `ConstraintValidator<A, T>`.
- **Reports** — `ValidationReport` exposes `isValid()`, `getViolations()`, `getViolationsForProperty(path)`, and `getFirstViolationMessage()`.
- **Exceptions** — `ConstraintViolationException` wraps a report with an optional message and cause.
- **Executable validation** — `ExecutableValidator` validates method parameters and return values, integrated as a method interceptor.
- **Auto-configuration** — `ValidationAutoConfiguration` registers the default factory as a pod.

## Installation

```yaml
dependencies:
  jetleaf_validation: ^2.1.0
```

```sh
dart pub get
```

```dart
import 'package:jetleaf_validation/jetleaf_validation.dart';
```

## Quick Start

Validate a value with a built-in constraint validator directly:

```dart
import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';

void main() {
  final context = SimpleValidationContext(ApplicationEnvironment());

  const email = Email(message: 'Invalid email address');
  const validator = EmailConstraintValidator();

  print(validator.isValid('developer@jetleaf.dev', email, context)); // true
  print(validator.isValid('not-an-email', email, context));          // false
}
```

Validate an annotated object through the factory:

```dart
class User {
  @NotNull()
  @Size(min: 3, max: 20)
  final String username;

  @Email()
  final String email;

  @Min(18)
  final int age;

  User(this.username, this.email, this.age);
}

void main() {
  final report = ValidationFactory().validate(User('ab', 'invalid', 15), null);

  if (!report.isValid()) {
    for (final violation in report.getViolations()) {
      print('${violation.getPropertyPath()}: ${violation.getMessage()}');
    }
  }
}
```

## Core Concepts

### Constraints

A constraint is an annotation that extends `WhenValidating` (or is wrapped by `@Constraint`). It carries a message template, optional `groups`, optional `payloads`, and constraint-specific values. Message placeholders such as `{min}` and `{max}` are replaced from the validator's properties.

| Constraint | Constructor | Applies to |
|:---|:---|:---|
| `NotNull` | `@NotNull({message, groups, payloads})` | Any value |
| `NotEmpty` | `@NotEmpty(...)` | Strings, collections, maps |
| `NotBlank` | `@NotBlank(...)` | String |
| `Size` | `@Size({min, max, message, ...})` | Strings and collections |
| `Min` | `@Min(value, {message, ...})` | Numbers (positional value) |
| `Max` | `@Max(value, {message, ...})` | Numbers (positional value) |
| `Positive` / `Negative` | `@Positive(...)`, `@Negative(...)` | Numbers |
| `Email` | `@Email({message, pattern, ...})` | String |
| `Pattern` | `@Pattern(regexp, {message, ...})` | String (positional regexp) |
| `InFuture` / `InPast` | `@InFuture(...)`, `@InPast(...)` | Date-like values |
| `Valid` | `@Valid([groups])` | Nested objects and collections |

`Size` defaults to `min: Integer.MIN_VALUE` and `max: Integer.MAX_VALUE`, so pass the bounds you need.

### Validators

`ConstraintValidator<A extends WhenValidating, T>` has one method:

```dart
bool isValid(T? value, A annotation, ValidationContext context);
```

`ValidationContext` exposes the active `Environment`. Validators return `true` for values they do not check (for example, `Email` accepts `null`; combine it with `@NotNull` to reject null).

### Reports and violations

`ValidationFactory.validate(target, targetClass, [groups])` returns a `ValidationReport`. Each `ConstraintViolation` provides `getPropertyPath()` and `getMessage()`, plus its invalid value and groups. `validateProperty(target, targetClass, 'email')` checks one field.

### Groups

Constraints belong to groups (the default is `DefaultGroup`). `validate` takes a `Set<Class>` of active groups and only evaluates constraints whose groups intersect it. Groups are resolved from `ClassType` declarations on the annotation.

## Examples

### Custom constraint

```dart
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_validation/jetleaf_validation.dart';

@Target({TargetKind.field})
@Constraint([PhoneNumberValidator()])
class PhoneNumber extends WhenValidating {
  const PhoneNumber({super.message = 'must be a 10-digit phone number'});

  @override
  Type get annotationType => PhoneNumber;

  @override
  List<Object?> equalizedProperties() => [runtimeType, getMessage()];
}

class PhoneNumberValidator implements ConstraintValidator<PhoneNumber, String> {
  const PhoneNumberValidator();

  @override
  bool isValid(String? value, PhoneNumber annotation, ValidationContext context) {
    if (value == null) return true;
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length == 10;
  }
}

class Contact {
  @PhoneNumber()
  final String phone;

  Contact(this.phone);
}
```

### Nested objects and collections

```dart
class Address {
  @NotBlank()
  final String street;

  @Size(min: 5, max: 10)
  final String zipCode;

  Address(this.street, this.zipCode);
}

class Person {
  @NotNull()
  final String name;

  @Valid()
  final Address address;

  @Valid()
  final List<Address> previousAddresses;

  Person(this.name, this.address, this.previousAddresses);
}
```

`@Valid` recurses into the annotated field; on a collection it validates each element.

### Throw on failure

```dart
final report = ValidationFactory().validate(user, null);
if (!report.isValid()) {
  throw ConstraintViolationException(
    report,
    message: 'User payload is invalid',
  );
}
```

### Validate one property

```dart
final emailReport = ValidationFactory().validateProperty(user, null, 'email');
print(emailReport.getFirstViolationMessage());
```

## Caveats and Limitations

- **Object validation resolves fields through the Jetleaf type system.** In AOT-compiled binaries this needs the generated registry from `jetleaf_tools`. Direct use of constraint validators (as in the quick start) works without it.
- **Validators usually ignore `null`.** `@Email`, `@Size`, and similar constraints pass for `null`; add `@NotNull` when the value is required.
- **`@Valid` is required for nesting.** A field of a complex type is not validated unless it is annotated with `@Valid`.
- **Groups use `ClassType` on annotations and `Class` at validation time.** The two representations are resolved by the factory; mismatched group declarations silently skip constraints.
- **Annotations alone do nothing.** Validation runs only when `validate` (or the executable validator) is invoked, either explicitly or through the validation interceptor.
- **`Size` has effectively unbounded defaults.** Without explicit `min` / `max`, only the presence check is meaningful.

## Testing

```sh
dart test
```

The suite covers constraint annotations, equality, `ValidationFactory` behaviour, auto-configuration, and `ConstraintViolationException`.

## Resources

| Resource | Link |
|:---|:---|
| Website | [jetleaf.hapnium.com](https://jetleaf.hapnium.com) |
| Documentation | [jetleaf.hapnium.com/docs](https://jetleaf.hapnium.com/docs) |
| Validation documentation | [jetleaf.hapnium.com/docs/validation](https://jetleaf.hapnium.com/docs/validation) |
| Project Builder | [create.jetleaf.hapnium.com](https://create.jetleaf.hapnium.com) |
| Release notes | [jetleaf.hapnium.com/release](https://jetleaf.hapnium.com/release) |

## License

This package is part of the Jetleaf framework and is licensed under the Apache License 2.0. See [LICENSE](LICENSE) for details.
