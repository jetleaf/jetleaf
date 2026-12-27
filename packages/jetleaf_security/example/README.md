# Jetleaf Security example

A non-web Jetleaf application that exercises `jetleaf_security` through the
container: every object is a Pod declared by `@Configuration` or `@Service`,
and a runner prints a parity summary after startup.

## What it demonstrates

| Area | Where |
|---|---|
| Password hashing and matching | `passwordEncoder` in `SecurityExampleConfiguration` |
| In-memory users | `InMemoryUserDetailsManager` with `SecurityUser` |
| `DaoAuthenticationProvider` + `ProviderManager` | `authenticationManager` |
| JWT issue and verify | `JwtTokenProvider.hmac` |
| Expression evaluation | `SecurityExpressionParser` with `SecurityExpressionContext` |
| ACL grant and check | `InMemoryAclService` + `AclPermissionEvaluator` |
| Session tracking | `InMemorySessionRegistry` |

## Run

```bash
cd packages/jetleaf_security/example
dart run jetleaf_tools:jl build   # regenerate AOT registries
dart run lib/main.dart
```
