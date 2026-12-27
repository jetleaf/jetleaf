import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/annotation.dart';

import '../auth/token_service.dart';

/// Token issuance and identity endpoints.
@RestController()
class AuthController {
  final AuthenticationManager authenticationManager;

  final TokenService tokenService;

  const AuthController(this.authenticationManager, this.tokenService);


  @PostMapping(path: '/api/auth/login')
  Future<Map<String, Object?>> login(
    @RequestParam(value: 'username') String username,
    @RequestParam(value: 'password') String password,
  ) async {
    final result = await authenticationManager.authenticate(
      UsernamePasswordAuthenticationToken.unauthenticated(
        principal: username,
        credentials: password,
      ),
    );
    final roles = result.obtainAuthorities().map((authority) => authority.obtainAuthority()).toList();
    return tokenService.issue(
      subject: result.obtainName(),
      roles: roles,
      organizationId: _organizationFor(result.obtainName()),
    );
  }

  @PostMapping(path: '/api/auth/refresh')
  Future<Map<String, Object?>> refresh(
    @RequestParam(value: 'token') String token,
  ) => tokenService.refresh(token);

  @GetMapping(path: '/api/auth/me')
  Future<Map<String, Object?>> me() async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {
      'name': authentication?.obtainName(),
      'authenticated': authentication?.isAuthenticated() ?? false,
      'authorities': authentication?.obtainAuthorities()
        .map((authority) => authority.obtainAuthority())
        .toList() ?? const [],
    };
  }

  static String _organizationFor(String username) => switch (username) {
    'bob' => 'beta',
    _ => 'acme',
  };
}