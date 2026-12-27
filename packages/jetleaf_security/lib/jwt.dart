/// 🔐 **Jetleaf JWT Subsystem**
///
/// A self-contained JWT/JWS/JWE toolkit: compact-token encoding and
/// verification, compact encryption and decryption, a closed set of JWA
/// algorithm identifiers, JWK parsing and JWKS key lookup, claim validation
/// with configurable clock skew, and a high-level token provider for access and
/// refresh credentials.
///
/// The engine uses specification terminology throughout — JWS (RFC 7515), JWE
/// (RFC 7516), JWA (RFC 7518), JWT (RFC 7519), and JWK (RFC 7517) — and keeps every trust
/// decision explicit: algorithms come from an allowlist, keys are filtered by
/// use and type, and claims are validated after the signature is verified.
///
/// ---
///
/// ## 📦 Exports Categorization
///
/// ### 🧩 Claims & Authentication Tokens
/// - [JwtClaimsSet] — immutable standard and custom JWT payload claims.
/// - [JwtAuthenticationToken] — bearer request or authenticated JWT principal.
///
/// ### 🔑 Keys, Algorithms & JWKS
/// - [JwtKey], [JwtSecretKey], [JwtRsaKey], [JwtEcKey] — signing and verification keys.
/// - [JwsAlgorithms] — closed HMAC, RSA PKCS#1 v1.5, RSA-PSS, and EC algorithm identifiers and families.
/// - [JweAlgorithms] — closed JWE key-management and content-encryption identifiers.
/// - [Jwk] — parsed JSON Web Key with strict algorithm and key-type filtering.
/// - [JwkSetSource], [RemoteJwkSetSource], [StaticJwkSetSource] — key lookup by `kid`.
///
/// ### ✍️ Encoding & Verification
/// - [JwtEncoder], [DartJwtEncoder] — sign claims into compact JWS strings.
/// - [JwtDecoder], [DartJwtDecoder] — verify signatures and decode claims.
/// - [JweEncoder], [DartJweEncoder] — encrypt bytes into compact JWE strings.
/// - [JweDecoder], [DartJweDecoder] — decrypt and authenticate compact JWE strings.
/// - [JwtValidator], [JwtValidationException] — claim policy and its failure signal.
///
/// ### 🧰 Primitives & Utilities
/// - [JwtCrypto] — HMAC, RSA PKCS#1 v1.5, RSA-PSS, and ECDSA signing primitives.
/// - [JweCrypto] — RSA-OAEP-256, AES key wrap, and AES-GCM primitives.
/// - [JwtBase64Url] — unpadded base64url encoding for segments and JWK integers.
///
/// ### 🚀 High-Level Service
/// - [JwtTokenProvider] — issues and verifies access and refresh tokens.
///
/// ---
///
/// ## 🎯 Usage Example
///
/// ```dart
/// import 'package:jetleaf_security/jwt.dart';
///
/// void main() async {
///   final provider = JwtTokenProvider.hmac(
///     secret: 'a-long-random-secret',
///     issuer: 'https://issuer.example.com',
///     audience: 'orders-api',
///     clockSkew: const Duration(seconds: 30),
///   );
///
///   final token = provider.generateAccessToken(
///     subject: 'alice',
///     roles: ['USER'],
///   );
///
///   final claims = await provider.verifyToken(token);
///   print(claims.subject); // alice
/// }
/// ```
library;

export './src/jwt/algorithms/jwe_algorithms.dart';
export './src/jwt/crypto/jwe_crypto.dart';
export './src/jwt/codec/jwe_decoder.dart';
export './src/jwt/codec/jwe_encoder.dart';
export './src/jwt/keys/jwk.dart';
export './src/jwt/keys/jwk_set_source.dart';
export './src/jwt/algorithms/jws_algorithms.dart';
export './src/jwt/token/jwt_authentication_token.dart';
export './src/jwt/crypto/jwt_base64_url.dart';
export './src/jwt/token/jwt_claims_set.dart';
export './src/jwt/crypto/jwt_crypto.dart';
export './src/jwt/codec/jwt_decoder.dart';
export './src/jwt/codec/jwt_encoder.dart';
export './src/jwt/keys/jwt_key.dart';
export './src/jwt/token/jwt_token_provider.dart';
export './src/jwt/token/jwt_validator.dart';
export './src/jwt/crypto/typedefs.dart';