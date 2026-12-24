// ignore_for_file: constant_identifier_names

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

import 'check.dart';

// ---------------------------------------------------------------------------
// Shared fakes
// ---------------------------------------------------------------------------

/// Fake HTTP transport that records requests and answers from a handler.
final class _FakeHttpClient extends http.BaseClient {
  final List<http.Request> requests = [];
  final http.Response Function(http.Request request) handler;

  _FakeHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final recorded = request as http.Request;
    requests.add(recorded);
    final response = handler(recorded);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }
}

/// Revocation checker with a fixed answer.
final class _FixedRevocationChecker implements X509RevocationChecker {
  final bool revoked;

  const _FixedRevocationChecker(this.revoked);

  @override
  Future<bool> isRevoked(X509Certificate certificate) async => revoked;
}

/// SAML validator that returns a prepared assertion.
final class _FakeSamlValidator implements Saml2AssertionValidator {
  final Saml2Assertion assertion;

  const _FakeSamlValidator(this.assertion);

  @override
  Future<Saml2Assertion> validate({
    required String samlResponse,
    required Saml2RelyingPartyRegistration registration,
  }) async {
    return assertion;
  }
}

/// Provider that records its invocation and runs a scripted body.
final class _ScriptedProvider implements AuthenticationProvider {
  final String label;
  final Future<Authentication?> Function() body;
  final List<String> log;

  _ScriptedProvider(this.label, this.body, this.log);

  @override
  bool supports(Authentication authentication) => true;

  @override
  Future<Authentication?> authenticate(Authentication authentication) {
    log.add(label);
    return body();
  }
}

/// In-process LDAP server speaking just enough BER for the security client.
final class _FakeLdapServer {
  final ServerSocket _server;
  final List<String> boundDns = [];

  _FakeLdapServer._(this._server) {
    _server.listen(_handle);
  }

  static Future<_FakeLdapServer> start() async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    return _FakeLdapServer._(socket);
  }

  int obtainPort() => _server.port;

  Future<void> close() => _server.close();

  void _handle(Socket socket) {
    final buffer = <int>[];
    socket.listen((chunk) {
      buffer.addAll(chunk);
      while (true) {
        final length = LdapBerReader.frameLength(buffer);
        if (length == null || buffer.length < length) break;
        final message = buffer.sublist(0, length);
        buffer.removeRange(0, length);
        _respond(socket, message);
      }
    });
  }

  void _respond(Socket socket, List<int> message) {
    final outer = LdapBerReader(message).readElement();
    final id = outer.children[0].obtainIntegerValue();
    final operation = outer.children[1];

    switch (operation.tag) {
      case 0x60: // bind request
        final dn = operation.children.length > 1 ? operation.children[1].obtainStringValue() : '';
        boundDns.add(dn);
        socket.add(_message(id, 1, (response) {
          response.writeEnumerated(0);
          response.writeOctetString('');
          response.writeOctetString('');
        }));
      case 0x63: // search request
        socket.add(_entry(id));
        socket.add(_message(id, 5, (done) {
          done.writeEnumerated(0);
          done.writeOctetString('');
          done.writeOctetString('');
        }));
      case 0x42: // unbind request
        socket.destroy();
      default:
        socket.add(_message(id, 1, (response) {
          response.writeEnumerated(0);
          response.writeOctetString('');
          response.writeOctetString('');
        }));
    }
  }

  List<int> _entry(int id) {
    final writer = LdapBerWriter();
    writer.writeSequence((message) {
      message.writeInteger(id);
      message.writeApplication(4, (entry) {
        entry.writeOctetString('uid=alice,ou=people,dc=example,dc=com');
        entry.writeSequence((attributes) {
          attributes.writeSequence((attribute) {
            attribute.writeOctetString('uid');
            attribute.writeSet((values) => values.writeOctetString('alice'));
          });
          attributes.writeSequence((attribute) {
            attribute.writeOctetString('memberOf');
            attribute.writeSet((values) => values.writeOctetString('admins'));
          });
        });
      });
    });
    return writer.toBytes();
  }

  List<int> _message(int id, int application, void Function(LdapBerWriter writer) body) {
    final writer = LdapBerWriter();
    writer.writeSequence((message) {
      message.writeInteger(id);
      message.writeApplication(application, body);
    });
    return writer.toBytes();
  }
}

// ---------------------------------------------------------------------------
// Checks
// ---------------------------------------------------------------------------

/// X.509, CAS, LDAP, SAML and JAAS mechanism checks.
class MechanismChecks implements CheckGroup {
  static const String CERTIFICATE_PEM = '''
-----BEGIN CERTIFICATE-----
MIICSDCCAbGgAwIBAgIUZNookAGhNxLhw5PpSpZ6VxVnIRQwDQYJKoZIhvcNAQEL
BQAwNjEVMBMGA1UEAwwMc2VjdXJpdHktYXBwMRAwDgYDVQQKDAdIYXBuaXVtMQsw
CQYDVQQGEwJVUzAeFw0yNjEyMjMyMTQzMjRaFw0yNzAxMjIyMTQzMjRaMDYxFTAT
BgNVBAMMDHNlY3VyaXR5LWFwcDEQMA4GA1UECgwHSGFwbml1bTELMAkGA1UEBhMC
VVMwgZ8wDQYJKoZIhvcNAQEBBQADgY0AMIGJAoGBAPAK7PBebntYV/FvwAxL9rBp
Qqucx8JVmnWFtW2ArTIv5pc4voHTIkfo3gz8HCnh6EQDALJLNScaD1SUQgbLSB68
MevQhmh13083S2UkExvHAHYGx/a2b8Asyg/DiMsR/WM9cM0zo+rFA9m9nU8itaKU
ANeA/tpksZxJYQAgzLsJAgMBAAGjUzBRMB0GA1UdDgQWBBQVR5P+NkRuCPJm2UKe
nCn+YVe4YTAfBgNVHSMEGDAWgBQVR5P+NkRuCPJm2UKenCn+YVe4YTAPBgNVHRMB
Af8EBTADAQH/MA0GCSqGSIb3DQEBCwUAA4GBAEadSwOgt59UBEwiHzcyUfKJP8kv
ozbAY/EchrnsNu7JgjtYARUCPM5o5bbaM4lTJbsv5yrP2tt5nVh6dYVbbjD7MH6R
g28smAfM/7Dlpwttq39cUuuzn1ATdO/pplFNS59oEl2uGXRgNf/+gzwJIJ/oiOxH
n+71YgEZsbPcI5Hl
-----END CERTIFICATE-----
''';

  @override
  String obtainName() => 'X.509, CAS, LDAP, SAML, JAAS';

  @override
  Future<void> run(CheckRunner runner) async {
    await _x509(runner);
    await _cas(runner);
    await _ldap(runner);
    await _saml(runner);
    await _jaas(runner);
  }

  Future<void> _x509(CheckRunner runner) async {
    final certificate = const Asn1X509CertificateDecoder().decodePem(CERTIFICATE_PEM);

    await runner.check('X.509: a fixture certificate decodes with its names and window', () {
      runner.ensure(certificate.subject.obtainCommonName() == 'security-app', 'subject common name');
      runner.ensure(certificate.subject.obtainOrganization() == 'Hapnium', 'organization');
      runner.ensure(certificate.subject.obtainCountry() == 'US', 'country');
      runner.ensure(certificate.issuer == certificate.subject, 'self-issued');
      runner.ensure(certificate.isSelfIssued(), 'isSelfIssued agrees');
      runner.ensure(certificate.der.isNotEmpty, 'DER retained');
      runner.ensure(RegExp(r'^[0-9A-F]+$').hasMatch(certificate.serialNumber), 'serial is uppercase hex');
    });

    await runner.check('X.509: validity window classification', () {
      final now = DateTime.now().toUtc();
      runner.ensure(certificate.notBefore.isBefore(certificate.notAfter), 'window is ordered');
      runner.ensure(certificate.isValidAt(now), 'valid now');
      runner.ensure(!certificate.isValidAt(certificate.notBefore.subtract(const Duration(days: 1))), 'invalid before');
      runner.ensure(!certificate.isValidAt(certificate.notAfter.add(const Duration(days: 1))), 'invalid after');
      runner.ensure(certificate.isExpiredAt(certificate.notAfter.add(const Duration(days: 1))), 'expired after');
      runner.ensure(certificate.isNotYetValidAt(certificate.notBefore.subtract(const Duration(days: 1))), 'not yet valid');
    });

    await runner.check('X.509: token factories, revocation and erasure', () {
      final attempt = X509AuthenticationToken.unauthenticated(certificate);
      runner.ensure(!attempt.isAuthenticated(), 'unauthenticated factory');
      runner.ensure(identical(attempt.obtainPrincipal(), certificate.subject), 'principal defaults to subject');
      runner.ensure(attempt.obtainCredentials() != null, 'certificate is the credential');
      attempt.eraseCredentials();
      runner.ensure(attempt.obtainCredentials() == null, 'credential erased');
      final trusted = X509AuthenticationToken.authenticated(certificate: certificate);
      runner.ensure(trusted.isAuthenticated(), 'authenticated factory');
      trusted.updateAuthenticated(false);
      runner.ensure(!trusted.isAuthenticated(), 'revocation works');
      try {
        trusted.updateAuthenticated(true);
        runner.ensure(false, 'granting trust must throw');
      } on IllegalArgumentException {
        // Expected.
      }
    });

    await runner.check('X.509: the provider validates the certificate and maps authorities', () async {
      final provider = X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(
          attributeType: X509ObjectIdentifiers.ORGANIZATION,
        ),
      );
      final result = await provider.authenticate(X509AuthenticationToken.unauthenticated(certificate));
      runner.ensure(result != null && result.isAuthenticated(), 'authenticated');
      runner.ensure(
        result!.obtainAuthorities().any((authority) => authority.obtainAuthority() == 'ROLE_Hapnium'),
        'organization mapped to an authority',
      );
      runner.ensure(result.obtainName() == 'security-app', 'name is the common name');
    });

    await runner.expectThrows<CredentialsExpiredException>(
      'X.509: an expired certificate is rejected',
      () => X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(),
        clock: () => certificate.notAfter.add(const Duration(days: 1)),
      ).authenticate(X509AuthenticationToken.unauthenticated(certificate)),
    );

    await runner.expectThrows<CredentialsExpiredException>(
      'X.509: a revoked certificate is rejected',
      () => X509AuthenticationProvider(
        authorityMapper: const SubjectAttributeX509AuthorityMapper(),
        revocationChecker: const _FixedRevocationChecker(true),
      ).authenticate(X509AuthenticationToken.unauthenticated(certificate)),
    );

    await runner.check('X.509: distinguished-name helpers', () {
      runner.ensureEquals(X509ObjectIdentifiers.shortNameOf(X509ObjectIdentifiers.COMMON_NAME), 'CN', 'short name');
      runner.ensure(certificate.subject.obtainRendered().contains('security-app'), 'rendered subject');
    });
  }

  Future<void> _cas(CheckRunner runner) async {
    const successBody = '''
      {"serviceResponse":{"authenticationSuccess":{"user":"alice",
      "attributes":{"memberOf":["admins"],"email":["alice@example.com"]},
      "proxyGrantingTicket":"PGT-1"}}}
    ''';

    await runner.check('CAS: the response parser reads a success document', () {
      final assertion = const JsonCasResponseParser().parse(successBody);
      runner.ensure(assertion.principal.name == 'alice', 'principal name');
      runner.ensure(assertion.principal.valuesFor('memberOf').contains('admins'), 'attribute values');
      runner.ensure(assertion.principal.firstValueFor('email') == 'alice@example.com', 'first value');
      runner.ensure(assertion.proxyGrantingTicket == 'PGT-1', 'proxy ticket');
    });

    await runner.check('CAS: the response parser reports a failure document', () {
      try {
        const JsonCasResponseParser().parse(
          '{"serviceResponse":{"authenticationFailure":{"code":"INVALID_TICKET","description":"bad"}}}',
        );
        runner.ensure(false, 'a failure document must throw');
      } on CasAuthenticationException catch (error) {
        runner.ensureEquals(error.code, 'INVALID_TICKET', 'error code');
      }
    });

    await runner.check('CAS: the validator exchanges a ticket over the transport', () async {
      final client = _FakeHttpClient((request) => http.Response(successBody, 200));
      final validator = DefaultCasTicketValidator(
        casServerUrlPrefix: Uri.parse('https://cas.test/cas'),
        serviceUrl: 'https://app.test/login',
        httpClient: client,
      );
      final assertion = await validator.validateServiceTicket('ST-1');
      runner.ensure(assertion.principal.name == 'alice', 'assertion parsed');
      runner.ensure(client.requests.single.url.queryParameters['ticket'] == 'ST-1', 'ticket sent');
      runner.ensure(client.requests.single.url.path.endsWith('/serviceValidate'), 'serviceValidate endpoint');
    });

    await runner.check('CAS: the provider authenticates a ticket and maps authorities', () async {
      final assertion = const JsonCasResponseParser().parse(successBody);
      final provider = CasAuthenticationProvider(
        ticketValidator: _FixedCasValidator(assertion),
        authoritiesPopulator: const AttributeCasAuthoritiesPopulator(),
      );
      final result = await provider.authenticate(
        CasServiceTicketAuthenticationToken(ticket: 'ST-1', serviceUrl: 'https://app.test/login'),
      );
      runner.ensure(result != null && result.isAuthenticated(), 'authenticated');
      runner.ensure(result!.obtainName() == 'alice', 'principal name');
      runner.ensure(
        result.obtainAuthorities().any((authority) => authority.obtainAuthority() == 'ROLE_admins'),
        'memberOf mapped to a role',
      );
    });

    await runner.check('CAS: token proxy flag, erasure and revocation', () {
      final attempt = CasServiceTicketAuthenticationToken(ticket: 'ST-1', targetService: 'https://target');
      runner.ensure(attempt.isProxy(), 'target service marks a proxy flow');
      attempt.eraseCredentials();
      runner.ensure(attempt.obtainCredentials() == null, 'ticket erased');
      final trusted = CasServiceTicketAuthenticationToken.authenticated(
        assertion: const JsonCasResponseParser().parse(successBody),
      );
      runner.ensure(trusted.isAuthenticated(), 'authenticated factory');
      trusted.updateAuthenticated(false);
      runner.ensure(!trusted.isAuthenticated(), 'revocation works');
    });
  }

  Future<void> _ldap(CheckRunner runner) async {
    await runner.check('LDAP: filter escaping and BER round-trip', () {
      final escaped = LdapFilter.escapeValue('a*b(c)\\d');
      runner.ensure(escaped != 'a*b(c)\\d', 'special characters are escaped');
      runner.ensure(!escaped.contains('*'), 'wildcard removed');

      final writer = LdapBerWriter();
      writer.writeSequence((message) {
        message.writeInteger(7);
        message.writeOctetString('alice');
        message.writeBoolean(true);
      });
      final element = LdapBerReader(writer.toBytes()).readElement();
      runner.ensureEquals(element.children[0].obtainIntegerValue(), 7, 'integer');
      runner.ensureEquals(element.children[1].obtainStringValue(), 'alice', 'string');
      runner.ensure(element.children[2].obtainBooleanValue(), 'boolean');
    });

    await runner.check('LDAP: entry mapping to user details', () {
      final entry = LdapEntry(
        distinguishedName: 'uid=alice,ou=people',
        attributes: {
          'uid': ['alice'],
          'memberOf': ['admins'],
        },
      );
      runner.ensureEquals(entry.firstValueFor('uid'), 'alice', 'first value');
      runner.ensure(entry.valuesFor('missing').isEmpty, 'missing attribute is empty');
      final user = const AttributeLdapUserDetailsMapper().map(entry);
      runner.ensureEquals(user.obtainUsername(), 'alice', 'mapped username');
      runner.ensure(
        user.obtainAuthorities().any((authority) => authority.obtainAuthority() == 'ROLE_admins'),
        'mapped authority',
      );
    });

    final server = await _FakeLdapServer.start();
    try {
      await runner.check('LDAP: provider binds and searches over a real socket', () async {
        final provider = LdapAuthenticationProvider(
          connectionFactory: SocketLdapConnectionFactory(host: '127.0.0.1', port: server.obtainPort()),
          userSearch: FilterLdapUserSearch(baseDn: 'ou=people,dc=example,dc=com'),
        );
        final result = await provider.authenticate(
          LdapAuthenticationToken.unauthenticated(username: 'alice', password: 's3cret'),
        );
        runner.ensure(result != null && result.isAuthenticated(), 'authenticated');
        runner.ensure(result!.obtainName() == 'alice', 'mapped principal');
        runner.ensure(
          server.boundDns.any((dn) => dn == 'uid=alice,ou=people,dc=example,dc=com'),
          'the server saw the user bind',
        );
      });

      await runner.check('LDAP: an empty password is rejected before connecting', () async {
        final provider = LdapAuthenticationProvider(
          connectionFactory: SocketLdapConnectionFactory(host: '127.0.0.1', port: server.obtainPort()),
          userSearch: FilterLdapUserSearch(baseDn: 'ou=people,dc=example,dc=com'),
        );
        try {
          await provider.authenticate(LdapAuthenticationToken.unauthenticated(username: 'alice', password: ''));
          runner.ensure(false, 'empty password must throw');
        } on BadCredentialsException {
          // Expected.
        }
      });
    } finally {
      await server.close();
    }
  }

  Future<void> _saml(CheckRunner runner) async {
    final registration = Saml2RelyingPartyRegistration(
      registrationId: 'saml-test',
      entityId: 'sp-entity',
      assertionConsumerServiceUrl: Uri.parse('https://app.test/saml'),
      assertingPartyEntityId: 'idp-entity',
    );

    await runner.check('SAML: assertion window, audience and attributes', () {
      final now = DateTime.now().toUtc();
      final assertion = Saml2Assertion(
        id: 'assertion-1',
        issuer: 'idp-entity',
        nameId: 'alice',
        audiences: {'sp-entity'},
        notBefore: now.subtract(const Duration(minutes: 1)),
        notOnOrAfter: now.add(const Duration(minutes: 5)),
        attributes: {
          'roles': ['admin'],
        },
      );
      runner.ensure(assertion.isValidAt(now), 'valid now');
      runner.ensure(!assertion.isValidAt(now.add(const Duration(hours: 1))), 'invalid later');
      runner.ensure(assertion.isForAudience('sp-entity'), 'audience matches');
      runner.ensure(assertion.valuesFor('roles').contains('admin'), 'attributes read');
    });

    await runner.check('SAML: replay cache', () {
      var now = DateTime.utc(2026);
      final cache = InMemorySaml2ReplayCache(clock: () => now);
      cache.add('id-1', now.add(const Duration(minutes: 1)));
      runner.ensure(cache.contains('id-1'), 'id recorded');
      now = now.add(const Duration(minutes: 2));
      runner.ensure(!cache.contains('id-1'), 'id expires');
    });

    await runner.check('SAML: the provider validates and authenticates', () async {
      final provider = _samlProvider(registration, _validAssertion());
      final result = await provider.authenticate(
        Saml2AuthenticationToken(samlResponse: 'base64-response', registrationId: 'saml-test'),
      );
      runner.ensure(result != null && result.isAuthenticated(), 'authenticated');
      runner.ensure(result!.obtainName() == 'alice', 'principal is the assertion');
      runner.ensure(
        result.obtainAuthorities().any((authority) => authority.obtainAuthority() == 'ROLE_admin'),
        'attribute mapped to a role',
      );
    });

    await runner.check('SAML: the provider rejects a replayed assertion', () async {
      final provider = _samlProvider(registration, _validAssertion());
      final token = Saml2AuthenticationToken(samlResponse: 'base64-response', registrationId: 'saml-test');
      await provider.authenticate(token);
      try {
        await provider.authenticate(token);
        runner.ensure(false, 'replay must throw');
      } on Saml2AuthenticationException catch (error) {
        runner.ensureEquals(error.code, 'replay', 'replay code');
      }
    });

    await runner.check('SAML: the provider rejects a wrong audience', () async {
      final assertion = Saml2Assertion(
        id: 'audience-mismatch',
        issuer: 'idp-entity',
        nameId: 'alice',
        audiences: {'another-sp'},
        notOnOrAfter: DateTime.now().toUtc().add(const Duration(minutes: 5)),
      );
      final provider = _samlProvider(registration, assertion);
      try {
        await provider.authenticate(
          Saml2AuthenticationToken(samlResponse: 'base64-response', registrationId: 'saml-test'),
        );
        runner.ensure(false, 'audience mismatch must throw');
      } on Saml2AuthenticationException catch (error) {
        runner.ensureEquals(error.code, 'audience_mismatch', 'audience code');
      }
    });

    await runner.check('SAML: authenticated token factory and revocation', () {
      final trusted = Saml2AuthenticationToken.authenticated(
        assertion: _validAssertion(),
        registrationId: 'saml-test',
      );
      runner.ensure(trusted.isAuthenticated(), 'authenticated factory');
      trusted.eraseCredentials();
      runner.ensure(trusted.obtainCredentials() == null, 'response erased');
      trusted.updateAuthenticated(false);
      runner.ensure(!trusted.isAuthenticated(), 'revocation works');
    });
  }

  Saml2Assertion _validAssertion() => Saml2Assertion(
        id: 'assertion-${DateTime.now().microsecondsSinceEpoch}',
        issuer: 'idp-entity',
        nameId: 'alice',
        audiences: {'sp-entity'},
        notOnOrAfter: DateTime.now().toUtc().add(const Duration(minutes: 5)),
        attributes: {
          'roles': ['admin'],
        },
      );

  Saml2AuthenticationProvider _samlProvider(Saml2RelyingPartyRegistration registration, Saml2Assertion assertion) {
    return Saml2AuthenticationProvider(
      validator: _FakeSamlValidator(assertion),
      registrations: InMemorySaml2RelyingPartyRegistrationRepository([registration]),
    );
  }

  Future<void> _jaas(CheckRunner runner) async {
    Authentication trusted() => UsernamePasswordAuthenticationToken.authenticated(principal: 'jaas-user');

    await runner.check('JAAS: control flags compose a module stack', () async {
      final log = <String>[];
      final provider = JaasAuthenticationProvider([
        JaasLoginModule(_ScriptedProvider('sufficient', () async => trusted(), log), JaasControlFlag.sufficient),
        JaasLoginModule(_ScriptedProvider('required', () async => trusted(), log), JaasControlFlag.required),
      ]);
      final result = await provider.authenticate(UsernamePasswordAuthenticationToken.unauthenticated(principal: 'u', credentials: 'p'));
      runner.ensure(result != null && result.isAuthenticated(), 'stack authenticated');
      runner.ensureEquals(log.length, 2, 'both modules ran');
    });

    await runner.check('JAAS: a requisite failure stops the stack', () async {
      final log = <String>[];
      final provider = JaasAuthenticationProvider([
        JaasLoginModule(
          _ScriptedProvider('requisite', () async => throw BadCredentialsException('requisite failed'), log),
          JaasControlFlag.requisite,
        ),
        JaasLoginModule(_ScriptedProvider('optional', () async => trusted(), log), JaasControlFlag.optional),
      ]);
      try {
        await provider.authenticate(UsernamePasswordAuthenticationToken.unauthenticated(principal: 'u', credentials: 'p'));
        runner.ensure(false, 'requisite failure must throw');
      } on BadCredentialsException {
        // Expected.
      }
      runner.ensureEquals(log.length, 1, 'later modules did not run');
    });

    await runner.check('JAAS: a required failure is remembered while later modules run', () async {
      final log = <String>[];
      final provider = JaasAuthenticationProvider([
        JaasLoginModule(
          _ScriptedProvider('required', () async => throw BadCredentialsException('required failed'), log),
          JaasControlFlag.required,
        ),
        JaasLoginModule(_ScriptedProvider('optional', () async => trusted(), log), JaasControlFlag.optional),
      ]);
      try {
        await provider.authenticate(UsernamePasswordAuthenticationToken.unauthenticated(principal: 'u', credentials: 'p'));
        runner.ensure(false, 'required failure must fail the login');
      } on BadCredentialsException {
        // Expected.
      }
      runner.ensureEquals(log.length, 2, 'later modules still ran');
    });

    await runner.check('JAAS: an optional success supplies the result when nothing else did', () async {
      final log = <String>[];
      final provider = JaasAuthenticationProvider([
        JaasLoginModule(_ScriptedProvider('optional', () async => trusted(), log), JaasControlFlag.optional),
      ]);
      final result = await provider.authenticate(UsernamePasswordAuthenticationToken.unauthenticated(principal: 'u', credentials: 'p'));
      runner.ensure(result != null && result.isAuthenticated(), 'optional result used');
    });

    await runner.expectThrows<IllegalArgumentException>(
      'JAAS: an empty module stack is rejected',
      () => JaasAuthenticationProvider([]).authenticate(
        UsernamePasswordAuthenticationToken.unauthenticated(principal: 'u', credentials: 'p'),
      ),
    );

    await runner.check('JAAS: login-module value equality', () {
      final provider = _ScriptedProvider('p', () async => null, []);
      runner.ensureEquals(
        JaasLoginModule(provider, JaasControlFlag.required),
        JaasLoginModule(provider, JaasControlFlag.required),
        'same provider and flag',
      );
      runner.ensure(
        JaasLoginModule(provider, JaasControlFlag.required) != JaasLoginModule(provider, JaasControlFlag.optional),
        'flags differ',
      );
    });
  }
}

/// CAS validator that returns a prepared assertion.
final class _FixedCasValidator implements CasTicketValidator {
  final CasAssertion assertion;

  const _FixedCasValidator(this.assertion);

  @override
  Future<CasAssertion> validateServiceTicket(String ticket, {String? serviceUrl}) async => assertion;

  @override
  Future<CasAssertion> validateProxyTicket(
    String ticket, {
    required String targetService,
    String? proxyGrantingTicket,
  }) async =>
      assertion;
}
