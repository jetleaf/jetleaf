import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jetleaf_core/lang.dart' show IllegalArgumentException;
import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:test/test.dart';

const String _successBody = '''
{
  "serviceResponse": {
    "authenticationSuccess": {
      "user": "alice",
      "attributes": {
        "memberOf": ["admin", "staff"],
        "email": "alice@example.com"
      },
      "proxyGrantingTicket": "PGT-1",
      "proxies": ["https://proxy.example.com"]
    }
  }
}
''';

const String _failureBody = '''
{
  "serviceResponse": {
    "authenticationFailure": {
      "code": "INVALID_TICKET",
      "description": "Ticket ST-1 is not recognized"
    }
  }
}
''';

void main() {
  group('JsonCasResponseParser', () {
    const parser = JsonCasResponseParser();

    test('parses a successful response with attributes and proxy data', () {
      final assertion = parser.parse(_successBody);

      expect(assertion.principal.name, 'alice');
      expect(assertion.principal.valuesFor('memberOf'), ['admin', 'staff']);
      expect(assertion.principal.firstValueFor('email'), 'alice@example.com');
      expect(assertion.proxyGrantingTicket, 'PGT-1');
      expect(assertion.proxies, ['https://proxy.example.com']);
    });

    test('parses a flat success response and normalizes scalar attributes', () {
      final assertion = parser.parse(
        '{"authenticationSuccess": {"user": "bob", "attributes": {"role": "user"}}}',
      );

      expect(assertion.principal.name, 'bob');
      expect(assertion.principal.valuesFor('role'), ['user']);
    });

    test('reports a server failure with its code and description', () {
      expect(
        () => parser.parse(_failureBody),
        throwsA(
          isA<CasAuthenticationException>()
              .having((error) => error.code, 'code', 'INVALID_TICKET')
              .having(
                (error) => error.description,
                'description',
                contains('ST-1'),
              ),
        ),
      );
    });

    test('rejects malformed or unrecognised bodies', () {
      expect(
        () => parser.parse('not json'),
        throwsA(isA<CasAuthenticationException>()),
      );
      expect(
        () => parser.parse('{}'),
        throwsA(isA<CasAuthenticationException>()),
      );
      expect(
        () =>
            parser.parse('{"serviceResponse": {"authenticationSuccess": {}}}'),
        throwsA(isA<CasAuthenticationException>()),
      );
    });
  });

  group('DefaultCasTicketValidator', () {
    late Uri requested;

    DefaultCasTicketValidator validator({
      String body = _successBody,
      int status = 200,
      CasProtocolVersion version = CasProtocolVersion.v2,
    }) {
      return DefaultCasTicketValidator(
        casServerUrlPrefix: Uri.parse('https://cas.example.com/cas/'),
        serviceUrl: 'https://app.example.com/login',
        protocolVersion: version,
        httpClient: MockClient((request) async {
          requested = request.url;
          return http.Response(body, status);
        }),
      );
    }

    test('requests serviceValidate with ticket and service', () async {
      final assertion = await validator().validateServiceTicket('ST-1');

      expect(assertion.principal.name, 'alice');
      expect(requested.path, '/cas/serviceValidate');
      expect(requested.queryParameters['ticket'], 'ST-1');
      expect(
        requested.queryParameters['service'],
        'https://app.example.com/login',
      );
    });

    test('uses the CAS 3.0 path when configured', () async {
      await validator(
        version: CasProtocolVersion.v3,
      ).validateServiceTicket('ST-1');

      expect(requested.path, '/cas/p3/serviceValidate');
    });

    test('requests proxyValidate with target service and pgt', () async {
      await validator().validateProxyTicket(
        'PT-1',
        targetService: 'https://backend.example.com',
        proxyGrantingTicket: 'PGT-1',
      );

      expect(requested.path, '/cas/proxyValidate');
      expect(requested.queryParameters['ticket'], 'PT-1');
      expect(
        requested.queryParameters['targetService'],
        'https://backend.example.com',
      );
      expect(requested.queryParameters['pgt'], 'PGT-1');
    });

    test('rejects an empty ticket and a missing service url', () {
      final cas = validator();

      expect(
        () => cas.validateServiceTicket(''),
        throwsA(isA<BadCredentialsException>()),
      );
      expect(
        () => DefaultCasTicketValidator(
          casServerUrlPrefix: Uri.parse('https://cas.example.com/cas'),
        ).validateServiceTicket('ST-1'),
        throwsA(isA<IllegalArgumentException>()),
      );
    });

    test('translates a non-2xx status into a CAS failure', () {
      expect(
        () => validator(status: 500).validateServiceTicket('ST-1'),
        throwsA(isA<CasAuthenticationException>()),
      );
    });

    test('translates a transport error into a CAS failure', () async {
      final failing = DefaultCasTicketValidator(
        casServerUrlPrefix: Uri.parse('https://cas.example.com/cas'),
        serviceUrl: 'https://app.example.com/login',
        httpClient: MockClient(
          (request) async => throw http.ClientException('offline'),
        ),
      );

      await expectLater(
        failing.validateServiceTicket('ST-1'),
        throwsA(isA<CasAuthenticationException>()),
      );
    });
  });

  group('CasAuthenticationProvider', () {
    CasServiceTicketAuthenticationToken token({
      String ticket = 'ST-1',
      String? targetService,
      String? serviceUrl = 'https://app.example.com/login',
    }) => CasServiceTicketAuthenticationToken(
      ticket: ticket,
      serviceUrl: serviceUrl,
      targetService: targetService,
    );

    CasAuthenticationProvider provider() =>
        CasAuthenticationProvider(ticketValidator: _FakeValidator());

    test('validates a service ticket and maps role attributes', () async {
      final result = await provider().authenticate(token());

      expect(result, isA<CasServiceTicketAuthenticationToken>());
      expect(result!.isAuthenticated(), isTrue);
      expect(result.obtainName(), 'alice');
      expect(result.obtainPrincipal(), isA<CasPrincipal>());
      expect(
        result.obtainAuthorities().map((authority) => authority.obtainAuthority()),
        containsAll(['ROLE_admin', 'ROLE_staff']),
      );
    });

    test('routes a proxy token through proxy validation', () async {
      final validator = _RecordingValidator();
      final cas = CasAuthenticationProvider(ticketValidator: validator);

      await cas.authenticate(
        token(targetService: 'https://backend.example.com'),
      );

      expect(validator.proxyTarget, 'https://backend.example.com');
      expect(validator.serviceUrl, isNull);
    });

    test('rejects an empty ticket', () async {
      await expectLater(
        provider().authenticate(token(ticket: '')),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('returns null for an unsupported token', () async {
      expect(
        await provider().authenticate(
          UsernamePasswordAuthenticationToken.unauthenticated(
            principal: 'alice',
            credentials: 'x',
          ),
        ),
        isNull,
      );
    });

    test('propagates a CAS failure', () async {
      final failing = CasAuthenticationProvider(
        ticketValidator: _FailingValidator(),
      );

      await expectLater(
        failing.authenticate(token()),
        throwsA(isA<CasAuthenticationException>()),
      );
    });
  });
}

CasAssertion _assertion() => CasAssertion(
  principal: CasPrincipal(
    name: 'alice',
    attributes: const {
      'memberOf': ['admin', 'staff'],
    },
  ),
  proxyGrantingTicket: 'PGT-1',
);

class _FakeValidator implements CasTicketValidator {
  @override
  Future<CasAssertion> validateServiceTicket(
    String ticket, {
    String? serviceUrl,
  }) async => _assertion();

  @override
  Future<CasAssertion> validateProxyTicket(
    String ticket, {
    required String targetService,
    String? proxyGrantingTicket,
  }) async => _assertion();
}

class _RecordingValidator implements CasTicketValidator {
  String? serviceUrl;
  String? proxyTarget;

  @override
  Future<CasAssertion> validateServiceTicket(
    String ticket, {
    String? serviceUrl,
  }) async {
    this.serviceUrl = serviceUrl;
    return _assertion();
  }

  @override
  Future<CasAssertion> validateProxyTicket(
    String ticket, {
    required String targetService,
    String? proxyGrantingTicket,
  }) async {
    proxyTarget = targetService;
    return _assertion();
  }
}

class _FailingValidator implements CasTicketValidator {
  @override
  Future<CasAssertion> validateServiceTicket(
    String ticket, {
    String? serviceUrl,
  }) async => throw CasAuthenticationException('INVALID_TICKET');

  @override
  Future<CasAssertion> validateProxyTicket(
    String ticket, {
    required String targetService,
    String? proxyGrantingTicket,
  }) async => throw CasAuthenticationException('INVALID_TICKET');
}
