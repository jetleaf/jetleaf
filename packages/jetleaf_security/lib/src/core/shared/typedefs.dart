import '../identity/authentication.dart';

/// {@template authentication_supplier}
/// Supplies the [Authentication] bound to the current execution context.
///
/// Authorization managers receive a supplier rather than a value so the
/// security context is read lazily. A rule that grants access without
/// inspecting the principal never touches the context at all.
///
/// A `null` result means the request is unauthenticated.
///
/// ### Example
/// ```dart
/// AuthenticationSupplier current = () => SecurityContextHolder.obtainContext().authentication;
/// final authentication = current();
/// ```
/// {@endtemplate}
typedef AuthenticationSupplier = Authentication? Function();
