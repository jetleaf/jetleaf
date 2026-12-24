import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';
import '../../core/user/user_details.dart';
import '../../core/user/user_details_service.dart';
import '../../crypto/core/password_encoder.dart';
import './authentication_provider.dart';
import './username_password_authentication_token.dart';

/// The fixed password hashed for usernames that do not exist.
///
/// The value is never compared with anything meaningful; hashing it makes the
/// not-found path pay the same key-derivation cost as a real password check.
const String _userNotFoundPassword = 'jetleafUserNotFoundPassword';

/// {@template dao_authentication_provider}
/// An [AuthenticationProvider] that verifies username/password tokens against a
/// user store and a password encoder.
///
/// The provider loads a [UserDetails] record by the principal's name, checks
/// that the account is usable, compares the presented password with the stored
/// hash, and finally produces an authenticated
/// [UsernamePasswordAuthenticationToken] carrying the account's authorities.
///
/// ### Contract and invariants
/// - Only [UsernamePasswordAuthenticationToken] instances are supported; other
///   token types yield `null`.
/// - The principal is unwrapped: when it is a [UserDetails] the lookup uses its
///   [UserDetails.obtainUsername], otherwise the principal's string form.
/// - A missing or empty raw password is rejected with [BadCredentialsException].
/// - Unknown usernames are masked as [BadCredentialsException] by default so
///   callers cannot enumerate accounts; set [hideUserNotFoundExceptions] to
///   `false` to surface [UsernameNotFoundException] instead. The masked path
///   still performs a dummy password match so it takes about as long as a
///   wrong-password attempt.
/// - [userCache] is consulted before [userDetailsService] and populated on a
///   miss, so a deployment can avoid repeated lookups.
/// - [preAuthenticationChecks] rejects locked, disabled, or expired accounts
///   before the password comparison; [postAuthenticationChecks] rejects
///   credential-expired accounts after it.
/// - After a successful match, a hash reported by
///   [PasswordEncoder.upgradeEncoding] is re-encoded and persisted through
///   [userDetailsPasswordService] when one is configured.
/// - The raw password is never attached to the returned token.
/// - The provider is safe to share across requests; the only mutable state is
///   a lazily computed dummy hash.
///
/// ### Example
/// ```dart
/// final provider = DaoAuthenticationProvider(
///   userDetailsService: myUserDetailsService,
///   passwordEncoder: myPasswordEncoder,
/// );
///
/// final attempt = UsernamePasswordAuthenticationToken.unauthenticated(
///   principal: 'alice',
///   credentials: 's3cret',
/// );
/// final result = await provider.authenticate(attempt);
/// ```
/// {@endtemplate}
class DaoAuthenticationProvider implements AuthenticationProvider {
  /// Service used to load [UserDetails] by username.
  final UserDetailsService userDetailsService;

  /// Encoder used to verify raw passwords against stored hashes.
  final PasswordEncoder passwordEncoder;

  /// Whether to mask [UsernameNotFoundException] as [BadCredentialsException]
  /// to prevent username enumeration. Defaults to `true`.
  final bool hideUserNotFoundExceptions;

  /// Cache consulted before the backing [userDetailsService].
  final UserCache userCache;

  /// Optional service that persists a re-encoded password after login.
  ///
  /// When `null`, an outdated hash is verified normally but not upgraded.
  final UserDetailsPasswordService? userDetailsPasswordService;

  /// Policy applied after the user loads and before the password is checked.
  final UserDetailsChecker preAuthenticationChecks;

  /// Policy applied after the password matches.
  final UserDetailsChecker postAuthenticationChecks;

  /// Lazily computed hash used to equalize the not-found and wrong-password
  /// paths. See [_mitigateTimingAttack].
  String? _userNotFoundEncodedPassword;

  /// {@macro dao_authentication_provider}
  ///
  /// ### Parameters
  /// - [userDetailsService]: the user store to load accounts from.
  /// - [passwordEncoder]: the encoder used to verify and upgrade hashes.
  /// - [hideUserNotFoundExceptions]: whether an unknown username is reported
  ///   as bad credentials; defaults to `true`.
  /// - [userCache]: optional cache in front of the user store; defaults to
  ///   [NullUserCache].
  /// - [userDetailsPasswordService]: optional sink for upgraded hashes.
  /// - [preAuthenticationChecks]: account-state policy run before the password
  ///   comparison; defaults to [AccountStatusUserDetailsChecker].
  /// - [postAuthenticationChecks]: policy run after a successful comparison;
  ///   defaults to [CredentialsExpiredUserDetailsChecker].
  DaoAuthenticationProvider({
    required this.userDetailsService,
    required this.passwordEncoder,
    this.hideUserNotFoundExceptions = true,
    UserCache? userCache,
    this.userDetailsPasswordService,
    UserDetailsChecker? preAuthenticationChecks,
    UserDetailsChecker? postAuthenticationChecks,
  })  : userCache = userCache ?? const NullUserCache(),
        preAuthenticationChecks = preAuthenticationChecks ?? const AccountStatusUserDetailsChecker(),
        postAuthenticationChecks = postAuthenticationChecks ?? const CredentialsExpiredUserDetailsChecker();

  /// Reports support for exactly [UsernamePasswordAuthenticationToken].
  ///
  /// ### Parameters
  /// - [authentication] — the token being offered.
  ///
  /// ### Returns
  /// `true` when [authentication] is a [UsernamePasswordAuthenticationToken],
  /// including subclasses of that token type.
  @override
  bool supports(Authentication authentication) =>
      authentication is UsernamePasswordAuthenticationToken;

  /// Verifies a username/password token and produces a trusted result.
  ///
  /// ### Parameters
  /// - [authentication] — the untrusted token whose credentials are checked.
  ///
  /// ### Returns
  /// A future completing with an authenticated
  /// [UsernamePasswordAuthenticationToken], or `null` if [authentication] is
  /// not a supported token type.
  ///
  /// ### Throws
  /// [BadCredentialsException] for missing credentials, unknown usernames (when
  /// masked), a missing stored hash, or a password mismatch;
  /// [UsernameNotFoundException] when masking is disabled; and whatever
  /// [preAuthenticationChecks] or [postAuthenticationChecks] throw for an
  /// unusable account.
  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    if (authentication is! UsernamePasswordAuthenticationToken) {
      return null;
    }

    final username = _determineUsername(authentication);
    final rawPassword = authentication.credentials?.toString();

    if (rawPassword == null || rawPassword.isEmpty) {
      throw BadCredentialsException('Credentials must not be empty');
    }

    final UserDetails user;
    try {
      user = await _loadUser(username);
    } on UsernameNotFoundException {
      if (hideUserNotFoundExceptions) {
        _mitigateTimingAttack(rawPassword);
        throw BadCredentialsException('Invalid username or password');
      }
      rethrow;
    }

    preAuthenticationChecks.check(user);

    final encodedPassword = user.obtainPassword();
    if (encodedPassword == null) {
      _mitigateTimingAttack(rawPassword);
      throw BadCredentialsException('Invalid username or password');
    }
    if (!passwordEncoder.matches(rawPassword, encodedPassword)) {
      throw BadCredentialsException('Invalid username or password');
    }

    postAuthenticationChecks.check(user);

    final upgradedUser = await _upgradePasswordIfNeeded(user, rawPassword, encodedPassword);

    return UsernamePasswordAuthenticationToken.authenticated(
      principal: upgradedUser,
      // Never let the raw password leave the provider. ProviderManager also
      // erases credentials as a defence in depth.
      credentials: null,
      authorities: upgradedUser.obtainAuthorities(),
      details: authentication.details,
    );
  }

  /// Resolves the login name from [authentication].
  ///
  /// A [UserDetails] principal is unwrapped to its username so callers may pass
  /// either a plain name or a full user record.
  ///
  /// ### Parameters
  /// - [authentication] — the token being authenticated.
  ///
  /// ### Returns
  /// The username, or the principal's string form, or an empty string when
  /// there is no principal.
  String _determineUsername(Authentication authentication) {
    final principal = authentication.obtainPrincipal();
    if (principal is UserDetails) {
      return principal.obtainUsername();
    }
    return principal?.toString() ?? '';
  }

  /// Loads [username] from [userCache] or, on a miss, from [userDetailsService].
  ///
  /// A user loaded from the service is written to the cache so the next attempt
  /// for the same name avoids the lookup.
  ///
  /// ### Parameters
  /// - [username] — the login name to resolve.
  ///
  /// ### Returns
  /// The cached or freshly loaded user details.
  ///
  /// ### Throws
  /// [UsernameNotFoundException] when the backing service cannot find the user.
  Future<UserDetails> _loadUser(String username) async {
    final cached = userCache.obtainUserFromCache(username);
    if (cached != null) {
      return cached;
    }
    final user = await userDetailsService.loadUserByUsername(username);
    userCache.putUserInCache(user);
    return user;
  }

  /// Spends the same key-derivation effort as a real password check.
  ///
  /// Without it, an unknown username would be rejected before any hashing while
  /// a known username with a wrong password would run the encoder, letting an
  /// attacker distinguish the two by timing and enumerate accounts. The dummy
  /// hash is computed once and reused.
  ///
  /// ### Parameters
  /// - [rawPassword] — the presented password, matched against the dummy hash
  ///   so the work is not optimized away.
  void _mitigateTimingAttack(String rawPassword) {
    final dummy = _userNotFoundEncodedPassword ??= passwordEncoder.encode(_userNotFoundPassword);
    passwordEncoder.matches(rawPassword, dummy);
  }

  /// Re-encodes and persists [user]'s password when it is outdated.
  ///
  /// The upgrade runs only when an encoder reports
  /// [PasswordEncoder.upgradeEncoding] and a [userDetailsPasswordService] is
  /// configured. The updated record is written back to [userCache].
  ///
  /// ### Parameters
  /// - [user] — the verified account.
  /// - [rawPassword] — the password that just matched, used for re-encoding.
  /// - [encodedPassword] — the stored hash being evaluated.
  ///
  /// ### Returns
  /// The updated user, or [user] unchanged when no upgrade is needed.
  Future<UserDetails> _upgradePasswordIfNeeded(
    UserDetails user,
    String rawPassword,
    String encodedPassword,
  ) async {
    final passwordService = userDetailsPasswordService;
    if (passwordService == null || !passwordEncoder.upgradeEncoding(encodedPassword)) {
      return user;
    }
    final upgraded = await passwordService.updatePassword(
      user,
      await passwordEncoder.encodeAsync(rawPassword),
    );
    userCache.putUserInCache(upgraded);
    return upgraded;
  }
}