import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template saml2_assertion}
/// A parsed SAML 2.0 assertion, independent of its XML representation.
///
/// A validator extracts this model from a signed `<saml:Assertion>` after it
/// has verified the signature and the response status. Keeping the model free
/// of XML lets the rest of the package (replay detection, authority mapping,
/// authentication) work without an XML dependency.
///
/// ### Contract and invariants
/// - [id] is the assertion `ID` and must be unique; it is the replay key.
/// - [nameId] is the authenticated subject.
/// - [audiences] and [attributes] are unmodifiable.
/// - Time fields are UTC and may be `null`; a `null` bound is not a proof of
///   validity, it only means the assertion did not state one.
///
/// ### Example
/// ```dart
/// if (!assertion.isValidAt(DateTime.now().toUtc())) {
///   throw Saml2AuthenticationException('invalid_assertion');
/// }
/// ```
///
/// ### See Also
/// - [Saml2AssertionValidator] is the XML-facing seam, documented in its own
///   file.
/// {@endtemplate}
final class Saml2Assertion with EqualsAndHashCode {
  /// The `ID` attribute; the replay key.
  final String id;

  /// The issuing identity provider entity id.
  final String issuer;

  /// The authenticated subject identifier.
  final String nameId;

  /// The format of [nameId], when the provider stated one.
  final String? nameIdFormat;

  /// The audiences the assertion is intended for.
  final Set<String> audiences;

  /// The `NotBefore` condition, in UTC.
  final DateTime? notBefore;

  /// The `NotOnOrAfter` condition, in UTC.
  final DateTime? notOnOrAfter;

  /// Session expiry, in UTC.
  final DateTime? sessionNotOnOrAfter;

  /// The authentication instant, in UTC.
  final DateTime? authenticationInstant;

  /// The session index, used for single logout.
  final String? sessionIndex;

  /// Attribute name to values.
  final Map<String, List<String>> attributes;

  /// {@macro saml2_assertion}
  ///
  /// ### Parameters
  /// - [id], [issuer] and [nameId] — required identity fields.
  /// - [audiences] and [attributes] — copied into unmodifiable structures.
  /// - The remaining fields are optional metadata.
  Saml2Assertion({
    required this.id,
    required this.issuer,
    required this.nameId,
    this.nameIdFormat,
    Set<String> audiences = const {},
    DateTime? notBefore,
    DateTime? notOnOrAfter,
    DateTime? sessionNotOnOrAfter,
    DateTime? authenticationInstant,
    this.sessionIndex,
    Map<String, List<String>> attributes = const {},
  }) : audiences = Set.unmodifiable(audiences),
       notBefore = notBefore?.toUtc(),
       notOnOrAfter = notOnOrAfter?.toUtc(),
       sessionNotOnOrAfter = sessionNotOnOrAfter?.toUtc(),
       authenticationInstant = authenticationInstant?.toUtc(),
       attributes = Map<String, List<String>>.unmodifiable({
         for (final entry in attributes.entries)
           entry.key: List<String>.unmodifiable(entry.value),
       });

  /// {@template saml2_assertion.is_valid_at}
  /// Whether [now] satisfies the assertion's time conditions.
  ///
  /// [clockSkew] widens both bounds to tolerate clock differences. An absent
  /// bound is treated as satisfied.
  ///
  /// ### Parameters
  /// - [now] — the instant to test.
  /// - [clockSkew] — tolerance around both bounds.
  ///
  /// ### Returns
  /// `true` when the assertion is inside its window.
  /// {@endtemplate}
  bool isValidAt(DateTime now, {Duration clockSkew = Duration.zero}) {
    final instant = now.toUtc();
    final before = notBefore;
    if (before != null && instant.add(clockSkew).isBefore(before)) {
      return false;
    }
    final after = notOnOrAfter;
    if (after != null && !instant.subtract(clockSkew).isBefore(after)) {
      return false;
    }
    return true;
  }

  /// {@template saml2_assertion.is_for_audience}
  /// Whether [entityId] is one of the assertion audiences.
  ///
  /// ### Parameters
  /// - [entityId] — the service provider entity id.
  ///
  /// ### Returns
  /// `true` when [audiences] contains [entityId].
  /// {@endtemplate}
  bool isForAudience(String entityId) => audiences.contains(entityId);

  /// {@template saml2_assertion.values_for}
  /// Returns all values of an attribute, or an empty list.
  ///
  /// ### Parameters
  /// - [name] — the attribute name.
  ///
  /// ### Returns
  /// An unmodifiable list, possibly empty.
  /// {@endtemplate}
  List<String> valuesFor(String name) => attributes[name] ?? const [];

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    id,
    issuer,
    nameId,
    nameIdFormat,
    audiences,
    notBefore,
    notOnOrAfter,
    sessionNotOnOrAfter,
    authenticationInstant,
    sessionIndex,
    attributes,
  ];
}
