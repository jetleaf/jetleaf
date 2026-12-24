/// Fixed values shared by the portal's security wiring and its verification
/// client.
///
/// They are constants rather than environment lookups because the sample's
/// point is the security behavior, not configuration loading; a real
/// deployment would read the signing material from the environment.
abstract final class PortalConstants {
  /// HMAC secret used by the demo identity provider and the API resource
  /// server.
  static const String SIGNING_SECRET = 'portal-demo-signing-secret-0123456789-abcdefghij';

  /// Issuer written into and required from demo JWTs.
  static const String ISSUER = 'https://portal.example.com';

  /// Audience written into and required from demo JWTs.
  static const String AUDIENCE = 'portal-api';

  /// Key for the remember-me cookie signature.
  static const String REMEMBER_ME_KEY = 'portal-remember-me-key-0123456789';

  /// CSRF cookie name.
  static const String CSRF_COOKIE = 'XSRF-TOKEN';

  /// CSRF header name.
  static const String CSRF_HEADER = 'X-XSRF-TOKEN';

  /// Key identifier of the demo JWK.
  static const String KEY_ID = 'portal-demo-key';

  const PortalConstants._();
}
