import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/asn1.dart';

import './x509_certificate.dart';
import './x509_certificate_exception.dart';
import './x509_distinguished_name.dart';

/// {@template x509_certificate_decoder}
/// Turns encoded client-certificate material into an [X509Certificate].
///
/// A transport may hand over a certificate in different shapes: a PEM block, a
/// DER blob, or the base64 body of a forwarded header. Implementations accept
/// the shape they understand and reject the rest with [X509CertificateException]
/// so a caller never sees a raw decoding error.
///
/// ### Contract and invariants
/// - A malformed input throws [X509CertificateException]; it never returns
///   `null` and never throws a Dart core error.
/// - Decoding is pure: the same bytes produce an equal certificate.
///
/// ### See Also
/// - [Asn1X509CertificateDecoder] — the default ASN.1 implementation.
/// {@endtemplate}
abstract interface class X509CertificateDecoder {
  /// {@template x509_certificate_decoder.decode_der}
  /// Decodes a DER-encoded certificate.
  ///
  /// ### Parameters
  /// - [der] — the encoded certificate bytes.
  ///
  /// ### Returns
  /// The parsed certificate.
  ///
  /// ### Throws
  /// [X509CertificateException] when [der] is not a well-formed X.509
  /// certificate.
  /// {@endtemplate}
  X509Certificate decodeDer(List<int> der);

  /// {@template x509_certificate_decoder.decode_pem}
  /// Decodes the first `CERTIFICATE` block of a PEM document.
  ///
  /// ### Parameters
  /// - [pem] — text containing a `-----BEGIN CERTIFICATE-----` block.
  ///
  /// ### Returns
  /// The parsed certificate.
  ///
  /// ### Throws
  /// [X509CertificateException] when no block is present or its body is not a
  /// valid certificate.
  /// {@endtemplate}
  X509Certificate decodePem(String pem);

  /// {@template x509_certificate_decoder.decode}
  /// Decodes either a PEM document or a base64-encoded DER certificate.
  ///
  /// This is the entry point for values read from a header, where the
  /// certificate may arrive in either form.
  ///
  /// ### Parameters
  /// - [certificate] — PEM text or base64 DER, surrounding whitespace allowed.
  ///
  /// ### Returns
  /// The parsed certificate.
  ///
  /// ### Throws
  /// [X509CertificateException] when the text is neither form or does not
  /// decode to a certificate.
  /// {@endtemplate}
  X509Certificate decode(String certificate);
}

/// {@template asn1_x509_certificate_decoder}
/// [X509CertificateDecoder] built on the ASN.1 primitives from `pointycastle`.
///
/// It walks the certificate structure `Certificate ::= SEQUENCE { tbsCertificate,
/// signatureAlgorithm, signatureValue }` and reads the fields an
/// authentication decision needs: serial number, issuer, validity and subject.
/// `pointycastle` exposes ASN.1 objects but no X.509 certificate verifier, so
/// this decoder extracts and validates structure only.
///
/// ### Contract and invariants
/// - The optional `[0] EXPLICIT version` element is skipped.
/// - Extensions are left as opaque ASN.1: subject alternative names, key usage,
///   extended key usage and basic constraints are not interpreted.
/// - Times are normalized to UTC.
/// - All ASN.1 and base64 failures are translated into
///   [X509CertificateException].
///
/// ### Notes
/// A certificate whose subject or issuer uses a string type that
/// `pointycastle` cannot parse (for example `UniversalString`) is rejected with
/// [X509CertificateException]. The same applies to certificates carrying
/// primitive context-specific fields such as `issuerUniqueID`.
///
/// ### Example
/// ```dart
/// const decoder = Asn1X509CertificateDecoder();
/// final certificate = decoder.decodePem(pem);
/// ```
///
/// ### See Also
/// - [X509CertificateDecoder] — the contract.
/// {@endtemplate}
final class Asn1X509CertificateDecoder implements X509CertificateDecoder {
  /// Matches the first PEM certificate block and captures its base64 body.
  static final RegExp _PEM_BLOCK = RegExp(
    r'-----BEGIN CERTIFICATE-----([\s\S]*?)-----END CERTIFICATE-----',
  );

  /// {@macro asn1_x509_certificate_decoder}
  const Asn1X509CertificateDecoder();

  @override
  X509Certificate decode(String certificate) {
    final trimmed = certificate.trim();
    if (trimmed.isEmpty) {
      throw X509CertificateException('Certificate text must not be empty');
    }
    if (trimmed.contains('BEGIN CERTIFICATE')) {
      return decodePem(trimmed);
    }
    try {
      return decodeDer(base64.decode(trimmed.replaceAll(RegExp(r'\s'), '')));
    } on FormatException catch (error) {
      throw X509CertificateException(
        'Certificate is neither a PEM block nor base64-encoded DER',
        error,
      );
    }
  }

  @override
  X509Certificate decodePem(String pem) {
    final match = _PEM_BLOCK.firstMatch(pem);
    if (match == null) {
      throw X509CertificateException(
        'No CERTIFICATE block found in the PEM text',
      );
    }
    try {
      final body = match.group(1)!.replaceAll(RegExp(r'\s'), '');
      return decodeDer(base64.decode(body));
    } on FormatException catch (error) {
      throw X509CertificateException(
        'PEM certificate body is not valid base64',
        error,
      );
    }
  }

  @override
  X509Certificate decodeDer(List<int> der) {
    if (der.isEmpty) {
      throw X509CertificateException('Certificate bytes must not be empty');
    }
    try {
      final parser = ASN1Parser(Uint8List.fromList(der));
      if (!parser.hasNext()) {
        throw X509CertificateException('Certificate bytes are empty');
      }
      final root = parser.nextObject();
      if (root is! ASN1Sequence ||
          root.elements == null ||
          root.elements!.isEmpty) {
        throw X509CertificateException('Certificate is not an ASN.1 SEQUENCE');
      }
      final tbs = root.elements!.first;
      if (tbs is! ASN1Sequence || tbs.elements == null) {
        throw X509CertificateException(
          'TBSCertificate is not an ASN.1 SEQUENCE',
        );
      }

      final elements = tbs.elements!;
      var index = 0;
      if (elements.isNotEmpty && elements[index].tag == 0xA0) {
        index++; // version [0] EXPLICIT
      }

      final serial = _expect<ASN1Integer>(elements, index++, 'serialNumber');
      index++; // signature AlgorithmIdentifier
      final issuer = _expect<ASN1Sequence>(elements, index++, 'issuer');
      final validity = _expect<ASN1Sequence>(elements, index++, 'validity');
      final subject = _expect<ASN1Sequence>(elements, index++, 'subject');

      final times = validity.elements;
      if (times == null || times.length != 2) {
        throw X509CertificateException(
          'Validity must contain notBefore and notAfter',
        );
      }
      final notBefore = _readTime(times[0], 'notBefore');
      final notAfter = _readTime(times[1], 'notAfter');
      if (notAfter.isBefore(notBefore)) {
        throw X509CertificateException(
          'Certificate notAfter is before notBefore',
        );
      }

      final serialNumber = serial.integer;
      if (serialNumber == null) {
        throw X509CertificateException('Certificate serialNumber is missing');
      }

      return X509Certificate(
        der: der,
        subject: _readName(subject),
        issuer: _readName(issuer),
        serialNumber: serialNumber.toRadixString(16).toUpperCase(),
        notBefore: notBefore,
        notAfter: notAfter,
      );
    } on X509CertificateException {
      rethrow;
    } on Object catch (error) {
      throw X509CertificateException('Malformed X.509 certificate', error);
    }
  }

  /// Returns the element at [index] as [T], or throws a certificate error.
  static T _expect<T extends ASN1Object>(
    List<ASN1Object> elements,
    int index,
    String field,
  ) {
    if (index >= elements.length) {
      throw X509CertificateException('Certificate is missing $field');
    }
    final element = elements[index];
    if (element is! T) {
      throw X509CertificateException(
        'Certificate $field has an unexpected ASN.1 type',
      );
    }
    return element;
  }

  /// Reads a `Time` choice (`UTCTime` or `GeneralizedTime`) as UTC.
  static DateTime _readTime(ASN1Object element, String field) {
    if (element is ASN1UtcTime) {
      final time = element.time;
      if (time != null) return time.toUtc();
    } else if (element is ASN1GeneralizedTime) {
      final time = element.dateTimeValue;
      if (time != null) return time.toUtc();
    }
    throw X509CertificateException('Certificate $field is not a readable time');
  }

  /// Reads a `Name` into an [X509DistinguishedName].
  static X509DistinguishedName _readName(ASN1Sequence name) {
    final attributes = <X509NameAttribute>[];
    for (final rdn in name.elements ?? const <ASN1Object>[]) {
      if (rdn is! ASN1Set) {
        throw X509CertificateException(
          'Relative distinguished name is not an ASN.1 SET',
        );
      }
      for (final pair in rdn.elements ?? const <ASN1Object>[]) {
        if (pair is! ASN1Sequence ||
            pair.elements == null ||
            pair.elements!.length != 2) {
          throw X509CertificateException(
            'Name attribute is not a two-element SEQUENCE',
          );
        }
        final type = pair.elements![0];
        if (type is! ASN1ObjectIdentifier) {
          throw X509CertificateException(
            'Name attribute type is not an OBJECT IDENTIFIER',
          );
        }
        final oid = type.objectIdentifierAsString;
        if (oid == null) {
          throw X509CertificateException('Name attribute type is empty');
        }
        attributes.add(X509NameAttribute(oid, _readString(pair.elements![1])));
      }
    }
    return X509DistinguishedName(attributes);
  }

  /// Reads a `DirectoryString`-like ASN.1 object into a Dart string.
  static String _readString(ASN1Object value) {
    if (value is ASN1UTF8String && value.utf8StringValue != null) {
      return value.utf8StringValue!;
    }
    if (value is ASN1PrintableString && value.stringValue != null) {
      return value.stringValue!;
    }
    if (value is ASN1IA5String && value.stringValue != null) {
      return value.stringValue!;
    }
    if (value is ASN1BMPString && value.stringValue != null) {
      return value.stringValue!;
    }
    if (value is ASN1TeletextString && value.stringValue != null) {
      return value.stringValue!;
    }
    final bytes = value.valueBytes;
    if (bytes != null) {
      return utf8.decode(bytes, allowMalformed: true);
    }
    throw X509CertificateException(
      'Name attribute value is not a readable string',
    );
  }
}
