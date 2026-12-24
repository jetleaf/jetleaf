import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template object_identity}
/// Identity of a protected domain object, used as the ACL lookup key.
///
/// An object identity pairs a coarse [type] (for example `'invoice'`) with an
/// [identifier] that is unique within that type (for example the invoice
/// number). ACL storage is keyed by this pair rather than by the live object,
/// so permissions survive reloads and can be checked from an identifier alone.
///
/// ### Contract and invariants
/// - Implementations used as map keys must provide value equality and a
///   matching `hashCode`; [SimpleObjectIdentity] does this through
///   `EqualsAndHashCode`.
/// - [type] must be stable and non-empty for a persisted identity.
/// - [identifier] may be any value the application can round-trip; `null` is
///   allowed but then only one object per type can be addressed.
///
/// ### Example
/// ```dart
/// const identity = SimpleObjectIdentity(type: 'invoice', identifier: 42);
/// print(identity); // SimpleObjectIdentity(type: invoice, identifier: 42)
/// ```
///
/// ### See Also
/// - [ObjectIdentityResolver]
/// - [SimpleObjectIdentity]
/// {@endtemplate}
abstract interface class ObjectIdentity {
  /// The kind of domain object, such as `'invoice'` or `'report'`.
  String obtainType();

  /// The value that distinguishes one object of [type] from another.
  Object? obtainIdentifier();
}

/// {@template simple_object_identity}
/// Default [ObjectIdentity] backed by a type name and an identifier value.
///
/// It is a value object: two instances are equal when their runtime type,
/// [type] and [identifier] are equal, which makes it usable as a map key in the
/// in-memory ACL repository and as a stable cache key.
///
/// ### Contract and invariants
/// - Immutable; every field is `final`.
/// - Equality includes the runtime type so a subclass never compares equal to
///   a plain [SimpleObjectIdentity].
///
/// ### Example
/// ```dart
/// const a = SimpleObjectIdentity(type: 'report', identifier: 7);
/// const b = SimpleObjectIdentity(type: 'report', identifier: 7);
/// print(a == b); // true
/// ```
///
/// ### See Also
/// - [ObjectIdentity]
/// {@endtemplate}
final class SimpleObjectIdentity with EqualsAndHashCode implements ObjectIdentity {
  final String type;
  @override
  String obtainType() => type;

  final Object? identifier;
  @override
  Object? obtainIdentifier() => identifier;

  /// {@macro simple_object_identity}
  ///
  /// ### Parameters
  /// - [type]: the domain object kind; must be non-empty for persisted use.
  /// - [identifier]: the value unique within [type].
  const SimpleObjectIdentity({required this.type, required this.identifier});

  @override
  List<Object?> equalizedProperties() => [runtimeType, type, identifier];
}

/// {@template object_identity_resolver}
/// Turns a domain object into the [ObjectIdentity] an ACL is stored under.
///
/// The permission evaluator receives the object named in a security
/// expression and must find its ACL. Applications whose entities already carry
/// an id can resolve it without exposing the whole object; the default
/// [DefaultObjectIdentityResolver] handles objects that are already an
/// [ObjectIdentity] and falls back to the runtime type for everything else.
///
/// ### Contract and invariants
/// - Implementations must be deterministic for the same input.
/// - Implementations must not return `null`; represent an unknown object with
///   an identity whose [ObjectIdentity.identifier] is `null`.
/// {@endtemplate}
abstract interface class ObjectIdentityResolver {
  /// Resolves [domainObject] to the identity its ACL is stored under.
  ///
  /// ### Parameters
  /// - [domainObject]: the object from the expression; may be `null`.
  ///
  /// ### Returns
  /// A non-null [ObjectIdentity].
  ObjectIdentity resolve(Object? domainObject);
}

/// {@template default_object_identity_resolver}
/// [ObjectIdentityResolver] for objects that already describe their identity.
///
/// If [domainObject] is an [ObjectIdentity] it is returned unchanged. Otherwise
/// the runtime type name becomes the [ObjectIdentity.type] and the object
/// itself becomes the [ObjectIdentity.identifier]; that fallback only works for
/// objects that implement value equality or that are the very same instance.
/// A `null` object resolves to the type `'null'` with a `null` identifier.
///
/// ### Example
/// ```dart
/// const resolver = DefaultObjectIdentityResolver();
/// final identity = resolver.resolve(order); // uses order.runtimeType
/// ```
///
/// ### See Also
/// - [ObjectIdentityResolver]
/// {@endtemplate}
final class DefaultObjectIdentityResolver implements ObjectIdentityResolver {
  /// {@macro default_object_identity_resolver}
  const DefaultObjectIdentityResolver();

  @override
  ObjectIdentity resolve(Object? domainObject) {
    if (domainObject is ObjectIdentity) return domainObject;
    if (domainObject == null) {
      return const SimpleObjectIdentity(type: 'null', identifier: null);
    }
    return SimpleObjectIdentity(
      type: domainObject.runtimeType.toString(),
      identifier: domainObject,
    );
  }
}
