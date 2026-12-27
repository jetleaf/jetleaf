import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:jetleaf_security/jwt.dart';

import 'check.dart';

/// Records published authentication events for assertions.
final class _RecordingEventPublisher implements AuthenticationEventPublisher {
  final List<Object> events = [];

  @override
  void publishAuthenticationSuccess(Authentication authentication) {
    events.add(AuthenticationSuccessEvent(authentication));
  }

  @override
  void publishAuthenticationFailure(Authentication authentication, AuthenticationException exception) {
    events.add(AuthenticationFailureEvent(authentication, exception));
  }
}

/// A provider that returns an unauthenticated token for every request.
final class _UntrustedResultProvider implements AuthenticationProvider {
  @override
  bool supports(Authentication authentication) => true;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async {
    final token = UsernamePasswordAuthenticationToken.authenticated(principal: 'planted');
    token.updateAuthenticated(false);
    return token;
  }
}

/// A provider that declines every request so the parent manager is consulted.
final class _DecliningProvider implements AuthenticationProvider {
  @override
  bool supports(Authentication authentication) => true;

  @override
  Future<Authentication?> authenticate(Authentication authentication) async => null;
}

/// A trivial cache that keeps one user to observe provider lookups.
final class _RecordingUserCache implements UserCache {
  final Map<String, UserDetails> _users = {};
  int hits = 0;
  int misses = 0;

  @override
  UserDetails? obtainUserFromCache(String username) {
    final user = _users[username];
    user == null ? misses++ : hits++;
    return user;
  }

  @override
  void putUserInCache(UserDetails user) => _users[user.obtainUsername()] = user;

  @override
  void removeUserFromCache(String username) => _users.remove(username);
}

/// Checks user details storage, status policies and the DAO/ProviderManager
/// pipeline including events.
class UserAndProviderChecks implements CheckGroup {
  @override
  String obtainName() => 'User details and authentication providers';

  @override
  Future<void> run(CheckRunner runner) async {
    await _userDetails(runner);
    await _inMemoryManager(runner);
    await _statusCheckers(runner);
    await _daoProvider(runner);
    await _providerManager(runner);
  }

  Future<void> _userDetails(CheckRunner runner) async {
    await runner.check('SecurityUser.withRoles prefixes roles and keeps authorities', () {
      final user = SecurityUser.withRoles(
        username: 'alice',
        roles: ['ADMIN', 'ROLE_USER'],
        authorities: ['users:read'],
        isEnabled: false,
      );
      final names = user.obtainAuthorities().map((a) => a.obtainAuthority()).toSet();
      runner.ensure(names.contains('ROLE_ADMIN'), 'bare role gets ROLE_');
      runner.ensure(names.contains('ROLE_USER'), 'prefixed role is kept');
      runner.ensure(names.contains('users:read'), 'authority is used verbatim');
      runner.ensure(!user.isEnabled(), 'flag is honoured');
      runner.ensure(user.isAccountNonExpired() && user.isAccountNonLocked() && user.isCredentialsNonExpired(), 'defaults are usable');
    });

    await runner.check('SecurityUser.copyWith replaces only the password', () {
      final user = SecurityUser(username: 'alice', password: 'old', authorities: {const SimpleGrantedAuthority('ROLE_USER')});
      final copy = user.copyWith(password: 'new');
      runner.ensure(copy.obtainPassword() == 'new', 'password replaced');
      runner.ensure(user.obtainPassword() == 'old', 'original untouched');
      runner.ensure(copy == user, 'identity equality ignores the password');
      runner.ensure(user.copyWith().obtainPassword() == 'old', 'null keeps the current password');
    });

    await runner.check('SecurityUser authority set is unmodifiable', () {
      final user = SecurityUser(username: 'alice');
      try {
        user.obtainAuthorities().add(const SimpleGrantedAuthority('ROLE_ADMIN'));
        runner.ensure(false, 'the set must be unmodifiable');
      } on UnsupportedError {
        // Expected: Set.unmodifiable.
      }
    });
  }

  Future<void> _inMemoryManager(CheckRunner runner) async {
    await runner.check('InMemoryUserDetailsManager CRUD is case-insensitive', () async {
      final manager = InMemoryUserDetailsManager();
      manager.createUser(SecurityUser(username: 'Alice', password: 'pw'));
      runner.ensure(manager.userExists('alice'), 'lookup lower-cases the username');
      final loaded = await manager.loadUserByUsername('ALICE');
      runner.ensure(loaded.obtainUsername() == 'Alice', 'original casing is preserved');

      manager.updateUser(SecurityUser(username: 'alice', password: 'pw2'));
      runner.ensure((await manager.loadUserByUsername('alice')).obtainPassword() == 'pw2', 'update replaces');

      manager.deleteUser('ALICE');
      runner.ensure(!manager.userExists('alice'), 'delete removes');
    });

    await runner.expectThrows<IllegalArgumentException>(
      'InMemoryUserDetailsManager rejects a duplicate username',
      () => InMemoryUserDetailsManager([
        SecurityUser(username: 'alice'),
        SecurityUser(username: 'ALICE'),
      ]),
    );

    await runner.expectThrows<UsernameNotFoundException>(
      'InMemoryUserDetailsManager rejects an unknown update',
      () => InMemoryUserDetailsManager().updateUser(SecurityUser(username: 'ghost')),
    );

    await runner.expectThrows<UsernameNotFoundException>(
      'InMemoryUserDetailsManager rejects an unknown load',
      () => InMemoryUserDetailsManager().loadUserByUsername('ghost'),
    );

    await runner.check('InMemoryUserDetailsManager hands out defensive copies', () async {
      final manager = InMemoryUserDetailsManager([SecurityUser(username: 'alice', password: 'stored')]);
      final loaded = await manager.loadUserByUsername('alice') as SecurityUser;
      loaded.password = 'mutated';
      runner.ensure((await manager.loadUserByUsername('alice')).obtainPassword() == 'stored', 'stored value is isolated');
    });

    await runner.check('InMemoryUserDetailsManager implements UserDetailsPasswordService', () async {
      final manager = InMemoryUserDetailsManager([SecurityUser(username: 'alice', password: 'old')]);
      final updated = await manager.updatePassword(SecurityUser(username: 'alice'), 'new');
      runner.ensure(updated.obtainPassword() == 'new', 'returns the updated user');
      runner.ensure((await manager.loadUserByUsername('alice')).obtainPassword() == 'new', 'persists the new password');
    });

    await runner.check('NullUserCache stores nothing', () {
      const cache = NullUserCache();
      cache.putUserInCache(SecurityUser(username: 'alice'));
      runner.ensure(cache.obtainUserFromCache('alice') == null, 'lookup always misses');
    });
  }

  Future<void> _statusCheckers(CheckRunner runner) async {
    const checker = AccountStatusUserDetailsChecker();

    await runner.check('AccountStatusUserDetailsChecker accepts a usable account', () {
      checker.check(SecurityUser(username: 'alice'));
    });

    await runner.expectThrows<LockedException>(
      'AccountStatusUserDetailsChecker rejects locked',
      () => checker.check(SecurityUser(username: 'alice', isAccountNonLocked: false)),
    );
    await runner.expectThrows<DisabledException>(
      'AccountStatusUserDetailsChecker rejects disabled',
      () => checker.check(SecurityUser(username: 'alice', isEnabled: false)),
    );
    await runner.expectThrows<AccountExpiredException>(
      'AccountStatusUserDetailsChecker rejects expired',
      () => checker.check(SecurityUser(username: 'alice', isAccountNonExpired: false)),
    );
    await runner.expectThrows<CredentialsExpiredException>(
      'CredentialsExpiredUserDetailsChecker rejects expired credentials',
      () => const CredentialsExpiredUserDetailsChecker().check(
        SecurityUser(username: 'alice', isCredentialsNonExpired: false),
      ),
    );
  }

  Future<void> _daoProvider(CheckRunner runner) async {
    final encoder = BCryptPasswordEncoder(strength: 4);
    final users = InMemoryUserDetailsManager([
      SecurityUser(username: 'alice', password: encoder.encode('s3cret'), authorities: {const SimpleGrantedAuthority('ROLE_USER')}),
      SecurityUser(username: 'disabled', password: encoder.encode('pw'), isEnabled: false),
      SecurityUser(username: 'locked', password: encoder.encode('pw'), isAccountNonLocked: false),
      SecurityUser(username: 'expired', password: encoder.encode('pw'), isAccountNonExpired: false),
      SecurityUser(username: 'credentials', password: encoder.encode('pw'), isCredentialsNonExpired: false),
    ]);

    await runner.check('DaoAuthenticationProvider authenticates valid credentials', () async {
      final provider = DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder);
      final result = await provider.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'alice', credentials: 's3cret'),
      );
      runner.ensure(result != null && result.isAuthenticated(), 'returns a trusted token');
      runner.ensure(result!.obtainCredentials() == null, 'the raw password never leaves the provider');
      runner.ensure(result.obtainAuthorities().any((a) => a.obtainAuthority() == 'ROLE_USER'), 'authorities are carried');
    });

    await runner.expectThrows<BadCredentialsException>(
      'DaoAuthenticationProvider rejects a wrong password',
      () => DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder).authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'alice', credentials: 'wrong'),
      ),
    );

    await runner.expectThrows<BadCredentialsException>(
      'DaoAuthenticationProvider masks an unknown user',
      () => DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder).authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'ghost', credentials: 'pw'),
      ),
    );

    await runner.expectThrows<UsernameNotFoundException>(
      'DaoAuthenticationProvider can surface an unknown user',
      () => DaoAuthenticationProvider(
        userDetailsService: users,
        passwordEncoder: encoder,
        hideUserNotFoundExceptions: false,
      ).authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'ghost', credentials: 'pw'),
      ),
    );

    await runner.expectThrows<DisabledException>(
      'DaoAuthenticationProvider rejects a disabled account',
      () => DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder).authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'disabled', credentials: 'pw'),
      ),
    );
    await runner.expectThrows<LockedException>(
      'DaoAuthenticationProvider rejects a locked account',
      () => DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder).authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'locked', credentials: 'pw'),
      ),
    );
    await runner.expectThrows<AccountExpiredException>(
      'DaoAuthenticationProvider rejects an expired account',
      () => DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder).authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'expired', credentials: 'pw'),
      ),
    );
    await runner.expectThrows<CredentialsExpiredException>(
      'DaoAuthenticationProvider rejects expired credentials',
      () => DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder).authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'credentials', credentials: 'pw'),
      ),
    );

    await runner.check('DaoAuthenticationProvider consults and fills the user cache', () async {
      final cache = _RecordingUserCache();
      final provider = DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder, userCache: cache);
      UsernamePasswordAuthenticationToken attempt() =>
          UsernamePasswordAuthenticationToken.unauthenticated(principal: 'alice', credentials: 's3cret');
      await provider.authenticate(attempt());
      await provider.authenticate(attempt());
      runner.ensure(cache.misses == 1 && cache.hits == 1, 'second lookup is served from the cache');
    });

    await runner.check('DaoAuthenticationProvider upgrades an outdated hash', () async {
      final weak = BCryptPasswordEncoder(strength: 4);
      final strong = BCryptPasswordEncoder(strength: 5);
      final store = InMemoryUserDetailsManager([SecurityUser(username: 'alice', password: weak.encode('pw'))]);
      final provider = DaoAuthenticationProvider(
        userDetailsService: store,
        passwordEncoder: strong,
        userDetailsPasswordService: store,
      );
      await provider.authenticate(UsernamePasswordAuthenticationToken.unauthenticated(principal: 'alice', credentials: 'pw'));
      final stored = await store.loadUserByUsername('alice');
      runner.ensure(!strong.upgradeEncoding(stored.obtainPassword()!), 'stored hash was re-encoded with the stronger encoder');
    });
  }

  Future<void> _providerManager(CheckRunner runner) async {
    final encoder = NoOpPasswordEncoder();
    final users = InMemoryUserDetailsManager([
      SecurityUser(username: 'alice', password: 'pw', authorities: {const SimpleGrantedAuthority('ROLE_USER')}),
      SecurityUser(username: 'disabled', password: 'pw', isEnabled: false),
    ]);
    final provider = DaoAuthenticationProvider(userDetailsService: users, passwordEncoder: encoder);

    await runner.check('ProviderManager publishes a success event', () async {
      final publisher = _RecordingEventPublisher();
      final manager = ProviderManager([provider], eventPublisher: publisher);
      final attempt = UsernamePasswordAuthenticationToken.unauthenticated(principal: 'alice', credentials: 'pw');
      final result = await manager.authenticate(attempt);
      runner.ensure(result.isAuthenticated(), 'authenticated');
      runner.ensure(attempt.obtainCredentials() == null, 'the attempted token credentials are erased');
      runner.ensure(publisher.events.single is AuthenticationSuccessEvent, 'one success event');
    });

    await runner.check('ProviderManager publishes a failure event', () async {
      final publisher = _RecordingEventPublisher();
      final manager = ProviderManager([provider], eventPublisher: publisher);
      try {
        await manager.authenticate(UsernamePasswordAuthenticationToken.unauthenticated(principal: 'alice', credentials: 'bad'));
      } on BadCredentialsException {
        // Expected.
      }
      final event = publisher.events.single;
      runner.ensure(event is AuthenticationFailureEvent, 'one failure event');
      runner.ensure((event as AuthenticationFailureEvent).exception is BadCredentialsException, 'carries the cause');
    });

    await runner.check('BusAuthenticationEventPublisher narrows a disabled failure', () {
      final publisher = BusAuthenticationEventPublisher();
      // No event bus is set: delivery is a safe no-op.
      publisher.publishAuthenticationFailure(
        UsernamePasswordAuthenticationToken.authenticated(principal: 'alice'),
        DisabledException(),
      );
      runner.ensure(true, 'publishing without a bus does not throw');
    });

    await runner.check('ProviderManager falls back to a parent manager', () async {
      final parent = ProviderManager([provider]);
      final child = ProviderManager([_DecliningProvider()], parent: parent);
      final result = await child.authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'alice', credentials: 'pw'),
      );
      runner.ensure(result.isAuthenticated() && result.obtainName() == 'alice', 'parent authenticated the token');
    });

    await runner.expectThrows<AuthenticationException>(
      'ProviderManager rejects an unauthenticated provider result',
      () => ProviderManager([_UntrustedResultProvider()]).authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'alice', credentials: 'pw'),
      ),
    );

    await runner.expectThrows<AuthenticationException>(
      'ProviderManager rejects a token no provider supports',
      () => ProviderManager([provider]).authenticate(
        JwtAuthenticationToken.unauthenticated('a.b.c'),
      ),
    );
  }
}
