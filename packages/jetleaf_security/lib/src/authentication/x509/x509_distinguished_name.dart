import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// {@template x509_object_identifiers}
/// Object identifiers used when reading an X.509 subject or issuer name.
///
/// The constants are the dotted-decimal OIDs as encoded in the certificate,
/// not the short labels. [shortNameOf] maps an OID back to its conventional
/// RFC 4514 label so a name can be rendered readably.
///
/// ### See also
/// - [X509DistinguishedName] — the value object built from these OIDs.
/// {@endtemplate}
abstract final class X509ObjectIdentifiers {
  /// `commonName` (`2.5.4.3`).
  static const String commonName = '2.5.4.3';

  /// `countryName` (`2.5.4.6`).
  static const String country = '2.5.4.6';

  /// `localityName` (`2.5.4.7`).
  static const String locality = '2.5.4.7';

  /// `stateOrProvinceName` (`2.5.4.8`).
  static const String state = '2.5.4.8';

  /// `organizationName` (`2.5.4.10`).
  static const String organization = '2.5.4.10';

  /// `organizationalUnitName` (`2.5.4.11`).
  static const String organizationalUnit = '2.5.4.11';

  /// `serialNumber` (`2.5.4.5`).
  static const String serialNumber = '2.5.4.5';

  /// `emailAddress` (`1.2.840.113549.1.9.1`).
  static const String emailAddress = '1.2.840.113549.1.9.1';

  /// `domainComponent` (`0.9.2342.19200300.100.1.25`).
  static const String domainComponent = '0.9.2342.19200300.100.1.25';

  /// `userId` (`0.9.2342.19200300.100.1.1`).
  static const String userId = '0.9.2342.19200300.100.1.1';

  /// {@template x509_object_identifiers.short_name_of}
  /// Returns the conventional label for [oid], or [oid] itself when unknown.
  ///
  /// ### Parameters
  /// - [oid] — a dotted-decimal object identifier.
  ///
  /// ### Returns
  /// A short label such as `CN`, `OU` or `O`, or the unchanged OID.
  /// {@endtemplate}
  static String shortNameOf(String oid) => switch (oid) {
    commonName => 'CN',
    country => 'C',
    locality => 'L',
    state => 'ST',
    organization => 'O',
    organizationalUnit => 'OU',
    serialNumber => 'serialNumber',
    emailAddress => 'emailAddress',
    domainComponent => 'DC',
    userId => 'UID',
    _ => oid,
  };
}

/// {@template x509_name_attribute}
/// One attribute type/value pair inside an [X509DistinguishedName].
///
/// A name is an ordered list of these pairs. [type] is the dotted-decimal OID
/// and [value] is the decoded string. Two attributes are equal when both
/// fields are equal.
///
/// ### See Also
/// - [X509ObjectIdentifiers] — the well-known [type] values.
/// {@endtemplate}
final class X509NameAttribute with EqualsAndHashCode {
  /// Dotted-decimal OID of the attribute, for example `2.5.4.3` for `CN`.
  final String type;

  /// Decoded attribute value.
  final String value;

  /// {@macro x509_name_attribute}
  ///
  /// ### Parameters
  /// - [type] — the attribute OID.
  /// - [value] — the decoded value.
  const X509NameAttribute(this.type, this.value);

  /// {@template x509_name_attribute.short_name}
  /// Returns the conventional label for [type].
  ///
  /// ### Returns
  /// A label such as `CN` or `OU`, or [type] when the OID is unknown.
  /// {@endtemplate}
  String get shortName => X509ObjectIdentifiers.shortNameOf(type);

  @override
  List<Object?> equalizedProperties() => [runtimeType, type, value];
}

/// {@template x509_distinguished_name}
/// A parsed X.509 subject or issuer name.
///
/// X.509 stores a name as a sequence of relative distinguished names, each a
/// set of attribute type/value pairs. This value object keeps the attributes in
/// certificate order and offers lookups by OID plus convenience getters for the
/// common ones. Equality compares the full ordered attribute list.
///
/// ### Contract and invariants
/// - [attributes] is unmodifiable and preserves the order found in the
///   certificate.
/// - A relative distinguished name with several values contributes several
///   attributes; no grouping is retained.
/// - [rendered] joins `shortName=value` pairs in certificate order. It is a
///   presentation form, not a canonical RFC 4514 form with escaping.
///
/// ### Example
/// ```dart
/// final certificate = decoder.decodePem(pem);
/// print(certificate.subject.commonName);
/// print(certificate.subject.rendered);
/// ```
/// {@endtemplate}
final class X509DistinguishedName with EqualsAndHashCode {
  /// The attribute pairs in certificate order.
  final List<X509NameAttribute> attributes;

  /// {@macro x509_distinguished_name}
  ///
  /// ### Parameters
  /// - [attributes] — the ordered pairs; the list is copied into an
  ///   unmodifiable view.
  X509DistinguishedName(Iterable<X509NameAttribute> attributes)
    : attributes = List.unmodifiable(attributes);

  /// {@template x509_distinguished_name.values_for}
  /// Returns every value recorded for [oid], in order.
  ///
  /// ### Parameters
  /// - [oid] — the dotted-decimal attribute OID.
  ///
  /// ### Returns
  /// A possibly empty, unmodifiable list of values.
  /// {@endtemplate}
  List<String> valuesFor(String oid) => List.unmodifiable(
    attributes
        .where((attribute) => attribute.type == oid)
        .map((attribute) => attribute.value),
  );

  /// {@template x509_distinguished_name.first_value_for}
  /// Returns the first value recorded for [oid], or `null`.
  ///
  /// ### Parameters
  /// - [oid] — the dotted-decimal attribute OID.
  ///
  /// ### Returns
  /// The first matching value, or `null` when the attribute is absent.
  /// {@endtemplate}
  String? firstValueFor(String oid) {
    for (final attribute in attributes) {
      if (attribute.type == oid) return attribute.value;
    }
    return null;
  }

  /// Returns the `CN` value, or `null`.
  String? get commonName => firstValueFor(X509ObjectIdentifiers.commonName);

  /// Returns the first `OU` value, or `null`.
  String? get organizationalUnit =>
      firstValueFor(X509ObjectIdentifiers.organizationalUnit);

  /// Returns every `OU` value, in order.
  List<String> get organizationalUnits =>
      valuesFor(X509ObjectIdentifiers.organizationalUnit);

  /// Returns the `O` value, or `null`.
  String? get organization => firstValueFor(X509ObjectIdentifiers.organization);

  /// Returns the `C` value, or `null`.
  String? get country => firstValueFor(X509ObjectIdentifiers.country);

  /// Returns the `emailAddress` value, or `null`.
  String? get emailAddress => firstValueFor(X509ObjectIdentifiers.emailAddress);

  /// {@template x509_distinguished_name.rendered}
  /// Renders the name as comma-separated `shortName=value` pairs.
  ///
  /// ### Returns
  /// The presentation string, or an empty string for an empty name.
  /// {@endtemplate}
  String get rendered => attributes
      .map((attribute) => '${attribute.shortName}=${attribute.value}')
      .join(',');

  @override
  List<Object?> equalizedProperties() => [runtimeType, attributes];
}
