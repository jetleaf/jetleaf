import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';

/// Directory of the demo accounts used by the portal.
///
/// The passwords are encoded with whatever [PasswordEncoder] the application
/// publishes, so the same directory works with the framework's delegating
/// encoder and with an application-supplied encoder.
abstract final class PortalUsers {
  /// Shared plain-text password of every demo account.
  static const String PASSWORD = 'password';

  /// Regular member with read access to documents.
  static const String ALICE = 'alice';

  /// Regular member without any fine-grained authority.
  static const String BOB = 'bob';

  /// Auditor; inherits `ROLE_USER` through the role hierarchy.
  static const String AUDITOR = 'auditor';

  /// Administrator; inherits `ROLE_AUDITOR` and `ROLE_USER`.
  static const String ADMIN = 'admin';

  /// Locked account used to prove account-status checks.
  static const String LOCKED = 'locked';

  const PortalUsers._();

  /// Builds the demo users, hashing [PASSWORD] with [encoder].
  static List<UserDetails> create(PasswordEncoder encoder) => [
    SecurityUser(
      username: ALICE,
      password: encoder.encode(PASSWORD),
      authorities: {
        const SimpleGrantedAuthority('ROLE_USER'),
        const SimpleGrantedAuthority('ROLE_MEMBER'),
        const SimpleGrantedAuthority('documents:read'),
      },
    ),
    SecurityUser(
      username: BOB,
      password: encoder.encode(PASSWORD),
      authorities: {const SimpleGrantedAuthority('ROLE_USER')},
    ),
    SecurityUser(
      username: AUDITOR,
      password: encoder.encode(PASSWORD),
      authorities: {const SimpleGrantedAuthority('ROLE_AUDITOR')},
    ),
    SecurityUser(
      username: ADMIN,
      password: encoder.encode(PASSWORD),
      authorities: {const SimpleGrantedAuthority('ROLE_ADMIN')},
    ),
    SecurityUser(
      username: LOCKED,
      password: encoder.encode(PASSWORD),
      isAccountNonLocked: false,
      authorities: {const SimpleGrantedAuthority('ROLE_USER')},
    ),
  ];
}
