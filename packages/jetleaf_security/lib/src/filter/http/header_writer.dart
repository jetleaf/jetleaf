import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;
import 'package:jetleaf_web/jetleaf_web.dart';

/// {@template header_writer}
/// Writes one security header, or a related group of headers, onto a response.
///
/// Writers are small, composable units invoked by `SecurityHeadersFilter` for
/// every request. Keeping each header in its own writer lets applications
/// replace, add or remove individual headers without changing the filter.
///
/// ### Contract
/// - [writeHeaders] is synchronous and must not advance any filter chain.
/// - Implementations receive both sides of the exchange so they can make
///   request-dependent decisions (for example whether to emit a header).
/// - Writers are applied in list order; a later writer may overwrite an
///   earlier value, but only when it is configured to overwrite.
/// - A writer must not replace a header the application already set unless it
///   was explicitly configured to do so.
///
/// ### See also
/// - [StaticHeaderWriter]
/// - [HstsHeaderWriter]
/// - `SecurityHeadersFilter`
/// {@endtemplate}
abstract interface class HeaderWriter {
  /// Writes headers for [request] to [response].
  ///
  /// ### Parameters
  /// - [request]: The incoming [ServerHttpRequest], available for conditional
  ///   decisions.
  /// - [response]: The outgoing [ServerHttpResponse] whose headers are modified.
  ///
  /// ### Returns
  /// Nothing; the response is mutated in place.
  ///
  /// ### Example
  /// ```dart
  /// writer.writeHeaders(request, response);
  /// ```
  void writeHeaders(ServerHttpRequest request, ServerHttpResponse response);
}

/// {@template static_header_writer}
/// Writes a fixed header value, optionally without overwriting an existing one.
///
/// This is the default writer used for configuration-driven headers such as
/// `X-Frame-Options`, `Referrer-Policy` and the cache headers.
///
/// ### Contract
/// - [overwrite] defaults to `false`, so a value set earlier by application
///   code wins.
/// - With [overwrite] set, any value already present on the response is
///   replaced.
/// - Otherwise the value is written only when the header is absent.
///
/// ### Example
/// ```dart
/// const writer = StaticHeaderWriter('X-Frame-Options', 'DENY');
/// writer.writeHeaders(request, response);
/// ```
/// {@endtemplate}
final class StaticHeaderWriter with EqualsAndHashCode implements HeaderWriter {
  /// Header name.
  final String name;

  /// Header value.
  final String value;

  /// Whether to replace a value already set by the application.
  ///
  /// Defaults to `false` so security defaults never clobber an explicit
  /// application choice.
  final bool overwrite;

  /// {@macro static_header_writer}
  const StaticHeaderWriter(this.name, this.value, {this.overwrite = false});

  /// Writes [value] under [name] to [response] according to [overwrite].
  ///
  /// ### Parameters
  /// - [request]: The incoming [ServerHttpRequest]; unused by this writer.
  /// - [response]: The outgoing [ServerHttpResponse] whose headers are modified.
  ///
  /// ### Returns
  /// Nothing; the response headers are mutated in place.
  @override
  void writeHeaders(ServerHttpRequest request, ServerHttpResponse response) {
    if (overwrite || response.getHeaders().getFirst(name) == null) {
      response.getHeaders().set(name, value);
    }
  }

  /// Contributes the runtime type, [name], [value] and [overwrite] to equality
  /// and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, name, value, overwrite];
}

/// {@template hsts_header_writer}
/// Writes `Strict-Transport-Security` only for requests that arrived over
/// HTTPS.
///
/// HSTS is a promise that the origin is reachable over TLS. Emitting it on a
/// plain-HTTP response lets an active attacker pin a browser to an insecure
/// origin, and browsers ignore it over HTTP anyway, so this writer inspects the
/// request scheme first and does nothing for non-secure requests.
///
/// ### Contract
/// - A request is secure when [ServerHttpRequest.getUri] reports the `https`
///   scheme. Transports that expose only a path cannot prove TLS and are
///   treated as insecure; terminate TLS in the server or set the URI scheme
///   before this filter runs.
/// - [overwrite] defaults to `false`, so an application-supplied
///   `Strict-Transport-Security` value is preserved.
///
/// ### Example
/// ```dart
/// const writer = HstsHeaderWriter('max-age=31536000; includeSubDomains');
/// writer.writeHeaders(request, response); // writes only when https
/// ```
///
/// ### See also
/// - [StaticHeaderWriter]
/// {@endtemplate}
final class HstsHeaderWriter with EqualsAndHashCode implements HeaderWriter {
  /// Value of the `Strict-Transport-Security` header.
  final String value;

  /// Whether to replace a value already set by the application.
  final bool overwrite;

  /// {@macro hsts_header_writer}
  const HstsHeaderWriter(this.value, {this.overwrite = false});

  /// Writes `Strict-Transport-Security` when [request] is secure.
  ///
  /// ### Parameters
  /// - [request]: The incoming [ServerHttpRequest]; only its URI scheme is read.
  /// - [response]: The outgoing [ServerHttpResponse] whose headers are modified.
  ///
  /// ### Returns
  /// Nothing; the response headers are mutated in place only for HTTPS.
  @override
  void writeHeaders(ServerHttpRequest request, ServerHttpResponse response) {
    if (request.getUri().scheme.toLowerCase() != 'https') {
      return;
    }
    if (overwrite || response.getHeaders().getFirst('Strict-Transport-Security') == null) {
      response.getHeaders().set('Strict-Transport-Security', value);
    }
  }

  /// Contributes the runtime type, [value] and [overwrite] to equality and
  /// hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, value, overwrite];
}
