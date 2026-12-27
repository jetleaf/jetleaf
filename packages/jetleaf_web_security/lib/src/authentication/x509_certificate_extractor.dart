import 'package:jetleaf_web/jetleaf_web.dart' show ServerHttpRequest;

import 'package:jetleaf_security/authentication.dart';

/// {@template client_certificate_extractor}
/// Obtains the client certificate presented with a request.
///
/// The transport decides where a certificate lives. A TLS termination point may
/// expose it on the socket, while a reverse proxy commonly forwards it in a
/// header. An extractor isolates that detail: a security filter asks for the
/// certificate text and the provider decodes and validates it.
///
/// ### Contract and invariants
/// - Returns `null` when the request carries no certificate.
/// - Returns the certificate text unchanged; decoding belongs to
///   [X509CertificateDecoder].
/// - Never throws for a missing certificate.
///
/// ### See Also
/// - [HeaderClientCertificateExtractor] — the default header-based extractor.
/// {@endtemplate}
abstract interface class ClientCertificateExtractor {
  /// {@template client_certificate_extractor.extract}
  /// Returns the certificate text for [request], or `null`.
  ///
  /// ### Parameters
  /// - [request] — the incoming server request.
  ///
  /// ### Returns
  /// PEM text, base64 DER, or `null` when no certificate is present.
  /// {@endtemplate}
  String? extract(ServerHttpRequest request);
}

/// {@template header_client_certificate_extractor}
/// [ClientCertificateExtractor] that reads a certificate from an HTTP header.
///
/// Reverse proxies that terminate TLS usually forward the client certificate in
/// a dedicated header, for example `X-Client-Cert` or
/// `X-Forwarded-Client-Cert`. The header name is configurable because there is
/// no standard one.
///
/// ### Contract and invariants
/// - A missing or blank header yields `null`.
/// - The value is returned trimmed; a URL-encoded value is not decoded, so a
///   proxy that percent-encodes the PEM must be paired with a custom extractor
///   or a decoded header.
///
/// ### Notes
/// Only trust this header when the request comes from a proxy you control;
/// otherwise a client can forge it.
///
/// ### Example
/// ```dart
/// final extractor = HeaderClientCertificateExtractor(headerName: 'X-Client-Cert');
/// final pem = extractor.extract(request);
/// ```
///
/// ### See Also
/// - [ClientCertificateExtractor] — the contract.
/// {@endtemplate}
final class HeaderClientCertificateExtractor
    implements ClientCertificateExtractor {
  /// Header carrying the certificate text.
  final String headerName;

  /// {@macro header_client_certificate_extractor}
  ///
  /// ### Parameters
  /// - [headerName] — the header to read; defaults to `X-Client-Cert`.
  const HeaderClientCertificateExtractor({this.headerName = 'X-Client-Cert'});

  @override
  String? extract(ServerHttpRequest request) {
    final value = request.getHeaders().getFirst(headerName)?.trim();
    if (value == null || value.isEmpty) {
      return null;
    }
    return value;
  }
}

/// {@template static_client_certificate_extractor}
/// [ClientCertificateExtractor] that always returns one configured certificate.
///
/// It exists for transports that expose the certificate outside the request
/// object, and for tests, where a real TLS handshake is not available.
///
/// ### Example
/// ```dart
/// final extractor = StaticClientCertificateExtractor(pem);
/// ```
///
/// ### See Also
/// - [ClientCertificateExtractor] — the contract.
/// {@endtemplate}
final class StaticClientCertificateExtractor
    implements ClientCertificateExtractor {
  /// The certificate text returned for every request.
  final String? certificate;

  /// {@macro static_client_certificate_extractor}
  ///
  /// ### Parameters
  /// - [certificate] — PEM or base64 DER, or `null` for no certificate.
  const StaticClientCertificateExtractor(this.certificate);

  @override
  String? extract(ServerHttpRequest request) => certificate;
}
