import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template cas_principal}
/// The authenticated identity returned by a CAS ticket validation.
///
/// CAS identifies a principal by the `user` string and may add arbitrary
/// attributes such as group memberships or an email address. Attributes are
/// multi-valued by design, because the CAS protocol allows repeated values for
/// one name. Both the map and its lists are unmodifiable.
///
/// ### Contract and invariants
/// - [name] is the CAS `user` value and is never empty for a successful
///   validation.
/// - [attributes] is an unmodifiable map of unmodifiable lists.
/// - Equality compares [name] and [attributes].
///
/// ### Example
/// ```dart
/// final principal = CasPrincipal(
///   name: 'alice',
///   attributes: {'memberOf': ['admin', 'staff']},
/// );
/// print(principal.valuesFor('memberOf')); // [admin, staff]
/// ```
/// {@endtemplate}
final class CasPrincipal with EqualsAndHashCode {
  /// The CAS `user` value.
  final String name;

  /// Additional attributes, each with one or more values.
  final Map<String, List<String>> attributes;

  /// {@macro cas_principal}
  ///
  /// ### Parameters
  /// - [name] — the CAS user name.
  /// - [attributes] — optional attributes; copied into an unmodifiable
  ///   structure.
  CasPrincipal({
    required this.name,
    Map<String, List<String>> attributes = const {},
  }) : attributes = Map<String, List<String>>.unmodifiable({
         for (final entry in attributes.entries)
           entry.key: List<String>.unmodifiable(entry.value),
       });

  /// {@template cas_principal.values_for}
  /// Returns all values of [name], or an empty list.
  ///
  /// ### Parameters
  /// - [name] — the attribute name.
  ///
  /// ### Returns
  /// An unmodifiable list, possibly empty.
  /// {@endtemplate}
  List<String> valuesFor(String name) => attributes[name] ?? const [];

  /// {@template cas_principal.first_value_for}
  /// Returns the first value of [name], or `null`.
  ///
  /// ### Parameters
  /// - [name] — the attribute name.
  ///
  /// ### Returns
  /// The first value, or `null` when the attribute is absent or empty.
  /// {@endtemplate}
  String? firstValueFor(String name) {
    final values = attributes[name];
    return values == null || values.isEmpty ? null : values.first;
  }

  @override
  List<Object?> equalizedProperties() => [runtimeType, name, attributes];
}

/// {@template cas_assertion}
/// A successful CAS validation: the principal plus proxy metadata.
///
/// The proxy-granting ticket and the chain of proxies are present only when the
/// CAS server issued them. A caller that does not intend to perform proxy
/// authentication can ignore both.
///
/// ### See Also
/// - [CasPrincipal] — the identity.
/// {@endtemplate}
final class CasAssertion with EqualsAndHashCode {
  /// The validated principal.
  final CasPrincipal principal;

  /// Proxy-granting ticket returned by the server, or `null`.
  final String? proxyGrantingTicket;

  /// Proxy callback chain returned by the server, in order.
  final List<String> proxies;

  /// {@macro cas_assertion}
  ///
  /// ### Parameters
  /// - [principal] — the validated identity.
  /// - [proxyGrantingTicket] — optional proxy-granting ticket.
  /// - [proxies] — optional proxy chain; copied unmodifiable.
  CasAssertion({
    required this.principal,
    this.proxyGrantingTicket,
    List<String> proxies = const [],
  }) : proxies = List.unmodifiable(proxies);

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    principal,
    proxyGrantingTicket,
    proxies,
  ];
}
