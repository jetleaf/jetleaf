import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_security/jwt.dart';

import 'portal_constants.dart';

/// Holds URIs of local fake servers started by the sample.
abstract final class FakeServerHolder {
  /// The app port chosen for the boot.
  static int appPort = 0;

  /// Opaque introspection endpoint.
  static Uri? introspectionUri;

  /// OAuth2 authorization endpoint.
  static Uri? authorizationUri;

  /// OAuth2 token endpoint.
  static Uri? tokenUri;

  /// OAuth2 JWKS endpoint (unused by HS256 path but exposed).
  static Uri? jwksUri;

  /// Base URI of the OAuth2 fake server.
  static Uri? issuerUri;
}

/// Local fake OAuth2/OIDC + opaque introspection server.
final class PortalFakeSecurityServer {
  HttpServer? _server;

  /// Base URI.
  Uri get uri => Uri.parse('http://${_server!.address.host}:${_server!.port}');

  /// Starts the server on an ephemeral port.
  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final base = uri;
    FakeServerHolder.issuerUri = base;
    FakeServerHolder.authorizationUri = base.replace(path: '/oauth2/authorize');
    FakeServerHolder.tokenUri = base.replace(path: '/oauth2/token');
    FakeServerHolder.jwksUri = base.replace(path: '/oauth2/jwks');
    FakeServerHolder.introspectionUri = base.replace(path: '/oauth2/introspect');
    unawaited(_serve());
  }

  /// Stops the server.
  Future<void> stop() async {
    await _server?.close(force: true);
  }

  Future<void> _serve() async {
    await for (final request in _server!) {
      try {
        await _handle(request);
      } catch (error) {
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.write(jsonEncode({'error': error.toString()}));
        await request.response.close();
      }
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    if (path == '/oauth2/introspect') {
      await _handleIntrospect(request);
      return;
    }
    if (path == '/oauth2/authorize') {
      await _handleAuthorize(request);
      return;
    }
    if (path == '/oauth2/token') {
      await _handleToken(request);
      return;
    }
    if (path == '/oauth2/jwks') {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'keys': const <Object>[]}));
      await request.response.close();
      return;
    }
    request.response.statusCode = HttpStatus.notFound;
    await request.response.close();
  }

  Future<void> _handleIntrospect(HttpRequest request) async {
    final body = await utf8.decoder.bind(request).join();
    final params = Uri.splitQueryString(body);
    final token = params['token'];
    request.response.headers.contentType = ContentType.json;
    if (token == 'good-opaque') {
      request.response.write(jsonEncode({
        'active': true,
        'sub': 'opaque-user',
        'scope': 'documents.read',
        'username': 'opaque-user',
        'authorities': ['ROLE_USER', 'documents:read'],
        'exp': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
      }));
    } else {
      request.response.write(jsonEncode({'active': false}));
    }
    await request.response.close();
  }

  Future<void> _handleAuthorize(HttpRequest request) async {
    final redirectUri = request.uri.queryParameters['redirect_uri']!;
    final state = request.uri.queryParameters['state'] ?? '';
    final nonce = request.uri.queryParameters['nonce'];
    final code = base64Url.encode(utf8.encode(jsonEncode({'nonce': nonce, 'sub': 'oauth-user'})));
    final location = Uri.parse(redirectUri).replace(queryParameters: {
      'code': code,
      'state': state,
    });
    request.response.statusCode = HttpStatus.found;
    request.response.headers.set(HttpHeaders.locationHeader, location.toString());
    await request.response.close();
  }

  Future<void> _handleToken(HttpRequest request) async {
    final body = await utf8.decoder.bind(request).join();
    final params = Uri.splitQueryString(body);
    final code = params['code'] ?? '';
    final decoded = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(code)))) as Map<String, Object?>;
    final nonce = decoded['nonce'] as String?;
    final sub = (decoded['sub'] as String?) ?? 'oauth-user';

    final encoder = DartJwtEncoder(
      signingKey: JwtSecretKey.fromString(PortalConstants.SIGNING_SECRET),
      algorithm: JwsAlgorithms.HS256,
      issuer: FakeServerHolder.issuerUri.toString(),
    );
    final now = DateTime.now().toUtc();
    final idToken = encoder.encode(
      JwtClaimsSet({
        'sub': sub,
        'iss': FakeServerHolder.issuerUri.toString(),
        'aud': 'portal-oauth-client',
        'nonce': ?nonce,
        'iat': now.millisecondsSinceEpoch ~/ 1000,
        'exp': now.add(const Duration(minutes: 10)).millisecondsSinceEpoch ~/ 1000,
        'email': '$sub@example.com',
        'name': sub,
      }),
    );

    request.response.headers.contentType = ContentType.json;
    request.response.write(jsonEncode({
      'access_token': 'oauth-access-$sub',
      'token_type': 'Bearer',
      'expires_in': 3600,
      'scope': 'openid profile email',
      'id_token': idToken,
    }));
    await request.response.close();
  }
}
