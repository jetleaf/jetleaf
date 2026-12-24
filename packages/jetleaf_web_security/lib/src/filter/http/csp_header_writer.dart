import 'dart:convert';
import 'dart:math';

import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;
import 'package:jetleaf_web/jetleaf_web.dart';

import './header_writer.dart';

/// Produces the per-response nonce embedded in a Content Security Policy.
///
/// A nonce lets an inline script or style be trusted for one response only: the
/// server writes a fresh unguessable value into both the policy header and the
/// element's `nonce` attribute, so an injected script cannot guess it. Supply a
/// deterministic generator in tests; the default uses [Random.secure].
///
/// ### Returns
/// The nonce value without the surrounding quotes or the `nonce-` prefix.
typedef CspNonceGenerator = String Function();

/// {@template csp_header_writer}
/// [HeaderWriter] that emits a `Content-Security-Policy` with a fresh nonce.
///
/// The configured [policy] may contain [NONCE_PLACEHOLDER] where the nonce should
/// appear, typically inside a source expression such as
/// `script-src 'self' 'nonce-{nonce}'`. Each call generates a new nonce,
/// substitutes every placeholder, exposes the value as the request attribute
/// [NONCE_ATTRIBUTE] for the view to render, and writes the resulting header.
///
/// ### Contract and invariants
/// - A nonce is generated for every request, even when the header is already
///   present, because the attribute must match whatever the view renders.
/// - The header is written only when absent, unless [overwrite] is `true`, so an
///   application-supplied policy is preserved by default.
/// - The nonce is unpadded base64url of [nonceByteLength] random bytes, which is
///   safe inside an HTTP header value and an HTML attribute.
/// - The writer is stateful only through the random source; it keeps no
///   per-request state.
///
/// ### Notes
/// A policy without a placeholder still receives the nonce attribute, so a view
/// can add `nonce="..."` to its own tags even when the policy lists them by
/// hash or host.
///
/// ### Example
/// ```dart
/// final writer = ContentSecurityPolicyHeaderWriter(
///   "default-src 'self'; script-src 'self' 'nonce-{nonce}'",
/// );
/// writer.writeHeaders(request, response);
/// final nonce = request.getAttribute(ContentSecurityPolicyHeaderWriter.NONCE_ATTRIBUTE);
/// ```
///
/// ### See also
/// - [HeaderWriter]
/// - [StaticHeaderWriter]
/// {@endtemplate}
final class ContentSecurityPolicyHeaderWriter with EqualsAndHashCode implements HeaderWriter {
  /// Request attribute under which the generated nonce is exposed.
  static const String NONCE_ATTRIBUTE = 'jetleaf.security.csp.nonce';

  /// Token in [policy] replaced by the generated nonce.
  static const String NONCE_PLACEHOLDER = '{nonce}';

  /// Policy template written to the response.
  final String policy;

  /// Name of the response header; defaults to `Content-Security-Policy`.
  final String headerName;

  /// Number of random bytes in a generated nonce.
  final int nonceByteLength;

  /// Whether to replace an existing header value.
  final bool overwrite;

  /// Optional deterministic nonce source; defaults to a secure random one.
  final CspNonceGenerator? nonceGenerator;

  final Random _random;

  /// {@macro csp_header_writer}
  ///
  /// ### Parameters
  /// - [policy]: the policy template, optionally containing
  ///   [NONCE_PLACEHOLDER].
  /// - [headerName]: the header to write; defaults to
  ///   `Content-Security-Policy`.
  /// - [nonceByteLength]: entropy of a generated nonce in bytes; defaults to 16.
  /// - [overwrite]: replace an existing header when `true`; defaults to `false`.
  /// - [nonceGenerator]: deterministic nonce source, mainly for tests.
  /// - [random]: random source used when [nonceGenerator] is omitted.
  ContentSecurityPolicyHeaderWriter(
    this.policy, {
    this.headerName = 'Content-Security-Policy',
    this.nonceByteLength = 16,
    this.overwrite = false,
    this.nonceGenerator,
    Random? random,
  }) : _random = random ?? Random.secure();

  /// Writes the nonce-bearing policy for [request] to [response].
  ///
  /// ### Parameters
  /// - [request]: the incoming [ServerHttpRequest]; receives the nonce as an
  ///   attribute.
  /// - [response]: the outgoing [ServerHttpResponse] whose headers are modified.
  ///
  /// ### Returns
  /// Nothing; the request attribute and response header are mutated in place.
  @override
  void writeHeaders(ServerHttpRequest request, ServerHttpResponse response) {
    final nonce = nonceGenerator?.call() ?? _randomNonce();
    request.setAttribute(NONCE_ATTRIBUTE, nonce);
    if (overwrite || response.getHeaders().getFirst(headerName) == null) {
      response.getHeaders().set(headerName, policy.replaceAll(NONCE_PLACEHOLDER, nonce));
    }
  }

  /// Generates an unpadded base64url nonce from [_random].
  String _randomNonce() {
    final bytes = List<int>.generate(nonceByteLength, (_) => _random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  /// Contributes the policy-defining fields to equality and hashing.
  ///
  /// The random source and generator are runtime collaborators, not identity,
  /// so they are excluded.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    policy,
    headerName,
    nonceByteLength,
    overwrite,
  ];
}
