import 'package:jetleaf_security/jwt.dart';
import 'package:web_security_app/src/support/portal_constants.dart';

Future<void> main() async {
  final provider = JwtTokenProvider.hmac(
    secret: PortalConstants.SIGNING_SECRET,
    issuer: PortalConstants.ISSUER,
    audience: PortalConstants.AUDIENCE,
  );
  final now = DateTime.now().toUtc();
  final encoder = DartJwtEncoder(
    signingKey: JwtSecretKey.fromString(PortalConstants.SIGNING_SECRET),
    algorithm: JwsAlgorithms.HS256,
    issuer: PortalConstants.ISSUER,
  );
  final token = encoder.encode(JwtClaimsSet({
    'sub': 'alice',
    'iss': PortalConstants.ISSUER,
    'aud': PortalConstants.AUDIENCE,
    'roles': ['ROLE_USER', 'documents:read'],
    'iat': now.millisecondsSinceEpoch ~/ 1000,
    'exp': now.add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/ 1000,
  }));
  print('token=$token');
  try {
    final claims = await provider.verifyToken(token);
    print('verified sub=${claims.obtainSubject()}');
  } catch (error) {
    print('verify failed: $error');
  }
  final generated = provider.generateAccessToken(subject: 'alice', roles: ['ROLE_USER']);
  print('generated=$generated');
  final claims2 = await provider.verifyToken(generated);
  print('generated verified sub=${claims2.obtainSubject()}');
}
