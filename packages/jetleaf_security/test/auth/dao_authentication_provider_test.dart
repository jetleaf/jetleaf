import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/crypto.dart';
import 'package:test/test.dart';

class _RecordingEncoder implements PasswordEncoder {
  _RecordingEncoder({this.upgrade = false});

  final bool upgrade;
  int encodeCalls = 0;
  int matchCalls = 0;

  @override
  String encode(String rawPassword) {
    encodeCalls++;
    return upgrade ? 'strong:$rawPassword' : 'enc:$rawPassword';
  }

  @override
  bool matches(String rawPassword, String encodedPassword) {
    matchCalls++;
    return encodedPassword == 'enc:$rawPassword' || encodedPassword == 'strong:$rawPassword';
  }

  @override
  bool upgradeEncoding(String encodedPassword) => upgrade;

  @override
  Future<String> encodeAsync(String rawPassword) async => encode(rawPassword);

  @override
  Future<bool> matchesAsync(String rawPassword, String encodedPassword) async =>
      matches(rawPassword, encodedPassword);
}

class _StubUserDetailsService implements UserDetailsService {
  _StubUserDetailsService([this.user]);

  UserDetails? user;
  int loads = 0;
  String? lastUsername;

  @override
  Future<UserDetails> loadUserByUsername(String username) async {
    loads++;
    lastUsername = username;
    final stored = user;
    if (stored == null || stored.obtainUsername() != username) {
      throw UsernameNotFoundException(username);
    }
    return stored;
  }
}

class _MemoryUserCache implements UserCache {
  final Map<String, UserDetails> store = {};

  @override
  UserDetails? obtainUserFromCache(String username) => store[username];

  @override
  void putUserInCache(UserDetails user) => store[user.obtainUsername()] = user;

  @override
  void removeUserFromCache(String username) => store.remove(username);
}

class _RecordingChecker implements UserDetailsChecker {
  _RecordingChecker({this.error});

  final AccountStatusException? error;
  int checks = 0;

  @override
  void check(UserDetails user) {
    checks++;
    final failure = error;
    if (failure != null) {
      throw failure;
    }
  }
}

class _RecordingPasswordService implements UserDetailsPasswordService {
  UserDetails? lastUser;
  String? lastPassword;

  @override
  Future<UserDetails> updatePassword(UserDetails user, String newPassword) async {
    lastUser = user;
    lastPassword = newPassword;
    return user is SecurityUser ? user.copyWith(password: newPassword) : user;
  }
}

SecurityUser _user({String username = 'alice', String password = 'enc:secret'}) =>
    SecurityUser(username: username, password: password);

UsernamePasswordAuthenticationToken _attempt({
  Object? principal = 'alice',
  Object? credentials = 'secret',
}) =>
    UsernamePasswordAuthenticationToken.unauthenticated(
      principal: principal,
      credentials: credentials,
    );

void main() {
  group('DaoAuthenticationProvider', () {
    test('unwraps a UserDetails principal for the lookup', () async {
      final service = _StubUserDetailsService(_user());
      final provider = DaoAuthenticationProvider(
        userDetailsService: service,
        passwordEncoder: _RecordingEncoder(),
      );

      await provider.authenticate(_attempt(principal: _user()));

      expect(service.lastUsername, 'alice');
    });

    test('runs a dummy match when the username is not found', () async {
      final encoder = _RecordingEncoder();
      final provider = DaoAuthenticationProvider(
        userDetailsService: _StubUserDetailsService(),
        passwordEncoder: encoder,
      );

      await expectLater(
        provider.authenticate(_attempt()),
        throwsA(isA<BadCredentialsException>()),
      );

      expect(encoder.matchCalls, greaterThan(0));
    });

    test('returns the stored username-not-found exception when not hiding', () async {
      final provider = DaoAuthenticationProvider(
        userDetailsService: _StubUserDetailsService(),
        passwordEncoder: _RecordingEncoder(),
        hideUserNotFoundExceptions: false,
      );

      await expectLater(
        provider.authenticate(_attempt()),
        throwsA(isA<UsernameNotFoundException>()),
      );
    });

    test('uses a cached user instead of the user service', () async {
      final cache = _MemoryUserCache()..store['alice'] = _user();
      final service = _StubUserDetailsService();
      final provider = DaoAuthenticationProvider(
        userDetailsService: service,
        passwordEncoder: _RecordingEncoder(),
        userCache: cache,
      );

      final result = await provider.authenticate(_attempt());

      expect(service.loads, 0);
      expect(result, isNotNull);
    });

    test('populates the cache after a miss', () async {
      final cache = _MemoryUserCache();
      final provider = DaoAuthenticationProvider(
        userDetailsService: _StubUserDetailsService(_user()),
        passwordEncoder: _RecordingEncoder(),
        userCache: cache,
      );

      await provider.authenticate(_attempt());

      expect(cache.store['alice'], isNotNull);
    });

    test('runs injectable pre-authentication checks before matching', () async {
      final checker = _RecordingChecker(error: LockedException());
      final encoder = _RecordingEncoder();
      final provider = DaoAuthenticationProvider(
        userDetailsService: _StubUserDetailsService(_user()),
        passwordEncoder: encoder,
        preAuthenticationChecks: checker,
      );

      await expectLater(provider.authenticate(_attempt()), throwsA(isA<LockedException>()));
      expect(checker.checks, 1);
      expect(encoder.matchCalls, 0);
    });

    test('runs injectable post-authentication checks after matching', () async {
      final checker = _RecordingChecker(error: CredentialsExpiredException());
      final encoder = _RecordingEncoder();
      final provider = DaoAuthenticationProvider(
        userDetailsService: _StubUserDetailsService(_user()),
        passwordEncoder: encoder,
        postAuthenticationChecks: checker,
      );

      await expectLater(
        provider.authenticate(_attempt()),
        throwsA(isA<CredentialsExpiredException>()),
      );
      expect(checker.checks, 1);
      expect(encoder.matchCalls, 1);
    });

    test('upgrades a legacy hash through the password service', () async {
      final encoder = _RecordingEncoder(upgrade: true);
      final passwordService = _RecordingPasswordService();
      final provider = DaoAuthenticationProvider(
        userDetailsService: _StubUserDetailsService(_user()),
        passwordEncoder: encoder,
        userDetailsPasswordService: passwordService,
      );

      final result = await provider.authenticate(_attempt());

      expect(passwordService.lastPassword, 'strong:secret');
      expect((result!.obtainPrincipal() as UserDetails).obtainPassword(), 'strong:secret');
    });

    test('does not upgrade without a password service', () async {
      final provider = DaoAuthenticationProvider(
        userDetailsService: _StubUserDetailsService(_user()),
        passwordEncoder: _RecordingEncoder(upgrade: true),
      );

      final result = await provider.authenticate(_attempt());

      expect((result!.obtainPrincipal() as UserDetails).obtainPassword(), 'enc:secret');
    });

    test('rejects an empty password before loading a user', () async {
      final service = _StubUserDetailsService(_user());
      final provider = DaoAuthenticationProvider(
        userDetailsService: service,
        passwordEncoder: _RecordingEncoder(),
      );

      await expectLater(
        provider.authenticate(_attempt(credentials: '')),
        throwsA(isA<BadCredentialsException>()),
      );
      expect(service.loads, 0);
    });
  });
}
