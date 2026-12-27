import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/lang.dart' show IllegalStateException;

/// An HTTP response captured for assertions.
final class PortalResponse {
  /// Numeric status code.
  final int status;

  /// Header values keyed by lower-case header name.
  final Map<String, List<String>> headers;

  /// Decoded body text.
  final String body;

  /// Creates a response.
  const PortalResponse({required this.status, required this.headers, required this.body});

  /// First value of [name], or null.
  String? header(String name) => headers[name.toLowerCase()]?.firstOrNull;

  /// Every value of [name].
  List<String> headerValues(String name) => headers[name.toLowerCase()] ?? const [];

  /// Parses the body as a JSON object, or returns an empty map.
  Map<String, Object?> json() {
    if (body.isEmpty) return const {};
    final decoded = jsonDecode(body);
    return decoded is Map<String, Object?> ? decoded : {'value': decoded};
  }

  /// Parses the body as a JSON list.
  List<Object?> jsonList() {
    final decoded = jsonDecode(body);
    return decoded is List<Object?> ? decoded : const [];
  }

  /// Whether a `Set-Cookie` value for [cookie] was sent.
  bool hasCookie(String cookie) =>
      headerValues('set-cookie').any((value) => value.startsWith('$cookie='));

  @override
  String toString() => 'PortalResponse(status: $status, headers: $headers, body: $body)';
}

/// A tiny browser-like client with a cookie jar.
///
/// Each instance is an independent "browser": cookies set by one instance are
/// never seen by another, which is what makes the remember-me and session
/// checks meaningful.
final class PortalClient {
  /// Captured cookies, keyed by name.
  final Map<String, String> _cookies = {};

  /// The underlying client; redirects are not followed by default.
  final HttpClient _client = HttpClient();

  /// Current cookie jar, for assertions.
  Map<String, String> obtainCookies() => Map.unmodifiable(_cookies);

  /// Returns the cookie value for [name], or null.
  String? cookie(String name) => _cookies[name];

  /// Sets a cookie manually, emulating a browser that still has it.
  void setCookie(String name, String value) => _cookies[name] = value;

  /// Removes a cookie from the jar.
  void removeCookie(String name) => _cookies.remove(name);

  /// Sends a request and records the response cookies.
  Future<PortalResponse> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    Map<String, String>? query,
    Map<String, String>? form,
    Object? jsonBody,
    bool followRedirects = false,
    bool useCookies = true,
  }) async {
    final target = query == null || query.isEmpty ? uri : uri.replace(queryParameters: query);
    final request = await _client.openUrl(method, target);
    request.followRedirects = followRedirects;
    if (useCookies && _cookies.isNotEmpty) {
      request.headers.set(
        HttpHeaders.cookieHeader,
        _cookies.entries.map((entry) => '${entry.key}=${entry.value}').join('; '),
      );
    }
    headers.forEach(request.headers.set);
    if (form != null) {
      request.headers.contentType = ContentType('application', 'x-www-form-urlencoded', charset: 'utf-8');
      request.write(Uri(queryParameters: form).query);
    } else if (jsonBody != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(jsonBody));
    }

    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();
    final captured = <String, List<String>>{};
    response.headers.forEach((name, values) {
      captured[name.toLowerCase()] = values;
    });
    if (useCookies) _storeCookies(captured);
    return PortalResponse(status: response.statusCode, headers: captured, body: text);
  }

  /// Convenience GET.
  Future<PortalResponse> get(Uri uri, {Map<String, String> headers = const {}, Map<String, String>? query, bool useCookies = true}) =>
      send('GET', uri, headers: headers, query: query, useCookies: useCookies);

  /// Convenience POST with a form body.
  Future<PortalResponse> post(
    Uri uri, {
    Map<String, String> headers = const {},
    Map<String, String>? form,
    Object? jsonBody,
    bool useCookies = true,
  }) => send('POST', uri, headers: headers, form: form, jsonBody: jsonBody, useCookies: useCookies);

  /// Closes the underlying connections.
  void close() => _client.close(force: true);

  void _storeCookies(Map<String, List<String>> headers) {
    // dart:io may expose several Set-Cookie values joined into one string, so
    // split on the comma that starts a new cookie instead of on every comma.
    final cookiePattern = RegExp(r'(?:^|,\s*)([^=;,\s]+)=([^;,]*)');
    for (final header in headers['set-cookie'] ?? const <String>[]) {
      for (final match in cookiePattern.allMatches(header)) {
        final name = match.group(1)!.trim();
        final cookieValue = match.group(2)!.trim();
        final expired = cookieValue.isEmpty;
        if (expired) {
          _cookies.remove(name);
        } else {
          _cookies[name] = cookieValue;
        }
      }
    }
  }
}

/// Sends a raw request line so the path reaches the firewall unnormalized.
///
/// `HttpClient` normalizes `..` and duplicate slashes before sending, which
/// would hide the very inputs the firewall exists to reject.
Future<int> rawStatus(Uri base, String rawTarget, {String method = 'GET'}) async {
  final socket = await Socket.connect(base.host, base.port);
  try {
    socket.write('$method $rawTarget HTTP/1.1\r\nHost: ${base.host}:${base.port}\r\nConnection: close\r\n\r\n');
    await socket.flush();
    final bytes = await socket.fold<List<int>>(<int>[], (buffer, chunk) => buffer..addAll(chunk));
    final text = latin1.decode(bytes);
    final statusLine = text.split('\r\n').first;
    final parts = statusLine.split(' ');
    if (parts.length < 2) {
      throw IllegalStateException('Malformed HTTP status line: $statusLine');
    }
    return int.parse(parts[1]);
  } finally {
    socket.destroy();
  }
}
