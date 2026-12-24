import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import './x509_distinguished_name.dart';

/// {@template x509_certificate}
/// An X.509 client certificate as parsed from a TLS handshake or a forwarded
/// header.
///
/// The object is a value snapshot: [der] holds the original encoded
/// certificate and the remaining fields are decoded views of it. It answers
/// the two questions an authentication provider needs before it trusts the
/// identity in the certificate: who is the subject, and is the certificate
/// currently inside its validity window.
///
/// ### Contract and invariants
/// - [der] is an unmodifiable copy of the encoded bytes.
/// - [serialNumber] is the uppercase hexadecimal form of the certificate
///   serial, without padding beyond the encoded magnitude.
/// - [notBefore] and [notAfter] are normalized to UTC.
/// - Equality uses the issuer, serial number and validity window rather than
///   the full [der], so two decodings of the same certificate compare equal
///   while the byte list stays out of hashing.
///
/// ### Notes
/// This type describes a certificate; it does not verify one. Chain building,
/// signature verification, name constraints and revocation are deliberately
/// outside it. See [X509Certificate.isSelfIssued()] for the one, clearly limited,
/// observation it can make.
///
/// ### Example
/// ```dart
/// final certificate = decoder.decodePem(pem);
/// if (certificate.isValidAt(DateTime.now().toUtc())) {
///   print(certificate.subject.commonName);
/// }
/// ```
///
/// ### See Also
/// - [X509DistinguishedName] — the subject and issuer types.
/// {@endtemplate}
final class X509Certificate with EqualsAndHashCode {
  /// The encoded certificate, in DER form.
  final List<int> der;

  /// The certificate subject.
  final X509DistinguishedName subject;

  /// The certificate issuer.
  final X509DistinguishedName issuer;

  /// The certificate serial number in uppercase hexadecimal.
  final String serialNumber;

  /// Start of the validity window, in UTC.
  final DateTime notBefore;

  /// End of the validity window, in UTC.
  final DateTime notAfter;

  /// {@macro x509_certificate}
  ///
  /// ### Parameters
  /// - [der] — the encoded certificate; copied and stored unmodifiable.
  /// - [subject] and [issuer] — the decoded names.
  /// - [serialNumber] — the hexadecimal serial.
  /// - [notBefore] and [notAfter] — the validity window; converted to UTC.
  X509Certificate({
    required List<int> der,
    required this.subject,
    required this.issuer,
    required this.serialNumber,
    required DateTime notBefore,
    required DateTime notAfter,
  }) : der = List.unmodifiable(der),
       notBefore = notBefore.toUtc(),
       notAfter = notAfter.toUtc();

  /// {@template x509_certificate.is_valid_at}
  /// Whether [moment] lies inside the closed validity window.
  ///
  /// ### Parameters
  /// - [moment] — the instant to test; converted to UTC.
  ///
  /// ### Returns
  /// `true` when `notBefore <= moment <= notAfter`.
  /// {@endtemplate}
  bool isValidAt(DateTime moment) {
    final instant = moment.toUtc();
    return !instant.isBefore(notBefore) && !instant.isAfter(notAfter);
  }

  /// {@template x509_certificate.is_expired_at}
  /// Whether [moment] is after [notAfter].
  ///
  /// ### Parameters
  /// - [moment] — the instant to test; converted to UTC.
  ///
  /// ### Returns
  /// `true` when the certificate is no longer valid at [moment].
  /// {@endtemplate}
  bool isExpiredAt(DateTime moment) => moment.toUtc().isAfter(notAfter);

  /// {@template x509_certificate.is_not_yet_valid_at}
  /// Whether [moment] is before [notBefore].
  ///
  /// ### Parameters
  /// - [moment] — the instant to test; converted to UTC.
  ///
  /// ### Returns
  /// `true` when the certificate is not valid yet at [moment].
  /// {@endtemplate}
  bool isNotYetValidAt(DateTime moment) => moment.toUtc().isBefore(notBefore);

  /// {@template x509_certificate.is_self_issued}
  /// Whether the subject and issuer names are equal.
  ///
  /// This is a name comparison only. It does not check the signature, so a
  /// `true` result does not prove the certificate is self-signed.
  ///
  /// ### Returns
  /// `true` when [subject] equals [issuer].
  /// {@endtemplate}
  bool isSelfIssued() => subject == issuer;

  /// Returns the DER bytes as a typed view.
  ///
  /// ### Returns
  /// A new [Uint8List] backed by the unmodifiable [der] list.
  Uint8List obtainDerBytes() => Uint8List.fromList(der);

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    issuer,
    serialNumber,
    notBefore,
    notAfter,
  ];
}
