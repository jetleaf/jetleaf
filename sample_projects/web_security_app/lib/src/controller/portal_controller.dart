import 'package:jetleaf_web/annotation.dart';
import 'package:jetleaf_security/core.dart';

/// Browser-facing pages of the document portal.
///
/// The chain-level rules decide who may reach each path; the handlers only
/// report the current identity so the verification client can assert the
/// decision that was made before the request arrived.
@RestController()
class PortalController {
  /// Landing page of an authenticated member.
  @GetMapping(path: '/portal/home')
  Future<Map<String, Object?>> home() async => _page('home');

  /// Profile page; requires any authenticated (or remembered) identity.
  @GetMapping(path: '/portal/profile')
  Future<Map<String, Object?>> profile() async => _page('profile');

  /// Reachable by a remembered identity.
  @GetMapping(path: '/portal/remembered/ping')
  Future<Map<String, Object?>> remembered() async => _page('remembered');

  /// Requires a full login, not a remember-me cookie.
  @GetMapping(path: '/portal/secure/ping')
  Future<Map<String, Object?>> secure() async => _page('secure');

  /// Administrator page.
  @GetMapping(path: '/portal/admin/ping')
  Future<Map<String, Object?>> admin() async => _page('admin');

  /// Requires the fine-grained `documents:read` authority.
  @GetMapping(path: '/portal/member/ping')
  Future<Map<String, Object?>> member() async => _page('member');

  /// Requires one of two roles.
  @GetMapping(path: '/portal/any-role/ping')
  Future<Map<String, Object?>> anyRole() async => _page('any-role');

  /// Requires one of two authorities.
  @GetMapping(path: '/portal/any-authority/ping')
  Future<Map<String, Object?>> anyAuthority() async => _page('any-authority');

  /// Requires `ROLE_USER`, which administrators hold only through the
  /// hierarchy.
  @GetMapping(path: '/portal/hierarchy/ping')
  Future<Map<String, Object?>> hierarchy() async => _page('hierarchy');

  /// Always denied by a `denyAll` rule.
  @GetMapping(path: '/portal/denied/ping')
  Future<Map<String, Object?>> denied() async => _page('denied');

  /// Requires a compound expression.
  @GetMapping(path: '/portal/access/ping')
  Future<Map<String, Object?>> access() async => _page('access');

  /// Target of the logout redirect.
  @GetMapping(path: '/portal/goodbye')
  Future<Map<String, Object?>> goodbye() async => _page('goodbye');

  /// Public page inside the browser chain.
  @GetMapping(path: '/portal/public/ping')
  Future<Map<String, Object?>> publicPing() async => _page('public');

  /// State-changing page used by the CSRF checks.
  @PostMapping(path: '/portal/documents')
  Future<Map<String, Object?>> createDocument() async => {
    ..._page('create-document'),
    'created': true,
  };

  /// State-changing page exempted from CSRF by the chain configuration.
  @PostMapping(path: '/portal/webhook')
  Future<Map<String, Object?>> webhook() async => {
    ..._page('webhook'),
    'received': true,
  };

  Map<String, Object?> _page(String page) {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    return {
      'page': page,
      'name': authentication?.obtainName(),
      'authenticated': authentication?.isAuthenticated() ?? false,
      'authorities': authentication
              ?.obtainAuthorities()
              .map((authority) => authority.obtainAuthority())
              .toList() ??
          const <String>[],
    };
  }
}
