import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_security/src/authentication/ldap/ldap_authentication_provider.dart';
import 'package:jetleaf_security/src/authentication/ldap/ldap_ber.dart';
import 'package:jetleaf_security/src/authentication/ldap/ldap_connection.dart';
import 'package:jetleaf_security/src/authentication/ldap/ldap_exception.dart';
import 'package:jetleaf_security/src/authentication/ldap/ldap_filter.dart';
import 'package:test/test.dart';

void main() {
  group('LdapBerWriter and LdapBerReader', () {
    test('round-trips nested elements', () {
      final writer = LdapBerWriter();
      writer.writeSequence((sequence) {
        sequence.writeInteger(42);
        sequence.writeEnumerated(2);
        sequence.writeOctetString('dc=example');
        sequence.writeBoolean(true);
        sequence.writeContextPrimitive(0, utf8.encode('secret'));
      });

      final bytes = writer.toBytes();
      final element = LdapBerReader(bytes).readElement();

      expect(element.tag, 0x30);
      expect(element.children, hasLength(5));
      expect(element.children[0].obtainIntegerValue(), 42);
      expect(element.children[1].obtainIntegerValue(), 2);
      expect(element.children[2].obtainStringValue(), 'dc=example');
      expect(element.children[3].obtainBooleanValue(), isTrue);
      expect(element.children[4].tag, 0x80);
      expect(element.children[4].obtainStringValue(), 'secret');
    });

    test('encodes negative and boundary integers', () {
      for (final value in [0, 1, 127, 128, 255, 256, -1, -128, -129]) {
        final writer = LdapBerWriter()..writeInteger(value);
        expect(
          LdapBerReader(writer.toBytes()).readElement().obtainIntegerValue(),
          value,
        );
      }
    });

    test('frames a complete message and waits for a partial one', () {
      final writer = LdapBerWriter()
        ..writeSequence((message) => message.writeInteger(7));
      final bytes = writer.toBytes();

      expect(LdapBerReader.frameLength(bytes), bytes.length);
      expect(
        LdapBerReader.frameLength(bytes.sublist(0, bytes.length - 1)),
        bytes.length,
      );
      expect(LdapBerReader.frameLength(const [0x30]), isNull);
    });

    test('rejects indefinite lengths and oversized frames', () {
      expect(
        () => LdapBerReader([0x30, 0x80, 0x00, 0x00]).readElement(),
        throwsA(isA<LdapProtocolException>()),
      );
      expect(
        () => LdapBerReader.frameLength(const [
          0x30,
          0x84,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
        ]),
        throwsA(isA<LdapProtocolException>()),
      );
    });

    test('rejects a truncated element', () {
      expect(
        () => LdapBerReader(const [0x30, 0x05, 0x02]).readElement(),
        throwsA(isA<LdapProtocolException>()),
      );
    });
  });

  group('LdapFilter', () {
    test('escapes assertion metacharacters', () {
      expect(LdapFilter.escapeValue(r'a*b(c)\d'), r'a\2ab\28c\29\5cd');
      expect(LdapFilter.escapeValue('plain'), 'plain');
    });

    test('writes equality and presence filters', () {
      final writer = LdapBerWriter();
      LdapAndFilter([
        const LdapPresenceFilter('objectClass'),
        const LdapEqualityFilter('uid', 'alice'),
      ]).writeTo(writer);

      final filter = LdapBerReader(writer.toBytes()).readElement();
      expect(filter.tag, 0xA0);
      expect(filter.children[0].tag, 0x87);
      expect(filter.children[0].obtainStringValue(), 'objectClass');
      expect(filter.children[1].tag, 0xA3);
      expect(filter.children[1].children[1].obtainStringValue(), 'alice');
    });
  });

  group('SocketLdapConnection', () {
    late _FakeLdapServer server;

    tearDown(() async {
      await server.close();
    });

    test('binds successfully', () async {
      server = await _FakeLdapServer.start(
        (id, operation) => [if (operation.tag == 0x60) _bindResponse(id, 0)],
      );
      final connection = await _factory(server).connect();
      addTearDown(connection.close);

      await connection.bind(
        distinguishedName: 'uid=alice,dc=example',
        password: 's3cret',
      );

      expect(server.operations.single.tag, 0x60);
      expect(
        server.operations.single.children[1].obtainStringValue(),
        'uid=alice,dc=example',
      );
      expect(utf8.decode(server.operations.single.children[2].value), 's3cret');
    });

    test('reports a rejected bind with the server result code', () async {
      server = await _FakeLdapServer.start(
        (id, operation) => [
          if (operation.tag == 0x60)
            _bindResponse(id, 49, 'invalid credentials'),
        ],
      );
      final connection = await _factory(server).connect();
      addTearDown(connection.close);

      await expectLater(
        connection.bind(
          distinguishedName: 'uid=alice,dc=example',
          password: 'wrong',
        ),
        throwsA(
          isA<LdapBindException>()
              .having((error) => error.resultCode, 'resultCode', 49)
              .having(
                (error) => error.diagnosticMessage,
                'diagnostic',
                'invalid credentials',
              ),
        ),
      );
    });

    test('collects search entries until the done message', () async {
      server = await _FakeLdapServer.start((id, operation) {
        if (operation.tag != 0x63) return const [];
        return [
          _searchEntry(id, 'uid=alice,dc=example', {
            'uid': ['alice'],
            'memberOf': ['admins', 'staff'],
          }),
          _searchEntry(id, 'uid=bob,dc=example', {
            'uid': ['bob'],
          }),
          _searchDone(id, 0),
        ];
      });
      final connection = await _factory(server).connect();
      addTearDown(connection.close);

      final entries = await connection.search(
        baseDn: 'dc=example',
        filter: const LdapEqualityFilter('uid', 'alice'),
      );

      expect(entries, hasLength(2));
      expect(entries.first.distinguishedName, 'uid=alice,dc=example');
      expect(entries.first.valuesFor('memberOf'), ['admins', 'staff']);
      expect(entries.last.firstValueFor('uid'), 'bob');
    });

    test('surfaces a non-success search result', () async {
      server = await _FakeLdapServer.start((id, operation) {
        if (operation.tag != 0x63) return const [];
        return [_searchDone(id, 32, 'no such object')];
      });
      final connection = await _factory(server).connect();
      addTearDown(connection.close);

      await expectLater(
        connection.search(
          baseDn: 'dc=missing',
          filter: const LdapPresenceFilter('objectClass'),
        ),
        throwsA(
          isA<LdapSearchException>().having(
            (error) => error.resultCode,
            'resultCode',
            32,
          ),
        ),
      );
    });

    test('times out when the server does not answer', () async {
      server = await _FakeLdapServer.start((id, operation) => const []);
      final connection = await SocketLdapConnectionFactory(
        host: '127.0.0.1',
        port: server.obtainPort(),
        timeout: const Duration(milliseconds: 100),
      ).connect();
      addTearDown(connection.close);

      await expectLater(
        connection.bind(distinguishedName: 'uid=alice', password: 'x'),
        throwsA(isA<LdapException>()),
      );
    });
  });

  group('LdapAuthenticationProvider', () {
    late _FakeLdapServer server;

    tearDown(() async {
      await server.close();
    });

    LdapAuthenticationProvider provider({String? managerDn}) =>
        LdapAuthenticationProvider(
          connectionFactory: _factory(server),
          userSearch: FilterLdapUserSearch(
            baseDn: 'ou=people,dc=example,dc=com',
            attributes: const ['uid', 'cn', 'memberOf'],
          ),
          managerDn: managerDn,
          managerPassword: managerDn == null ? null : 'manager-secret',
        );

    test('authenticates a user and maps memberOf roles', () async {
      server = await _FakeLdapServer.start((id, operation) {
        if (operation.tag == 0x63) {
          return [
            _searchEntry(id, 'uid=alice,ou=people,dc=example,dc=com', {
              'uid': ['alice'],
              'cn': ['Alice'],
              'memberOf': ['admins'],
            }),
            _searchDone(id, 0),
          ];
        }
        if (operation.tag == 0x60) {
          final dn = operation.children[1].obtainStringValue();
          final password = utf8.decode(operation.children[2].value);
          return [
            _bindResponse(
              id,
              dn.startsWith('uid=alice') && password == 's3cret' ? 0 : 49,
            ),
          ];
        }
        return const [];
      });

      final result = await provider().authenticate(
        LdapAuthenticationToken.unauthenticated(
          username: 'alice',
          password: 's3cret',
        ),
      );

      expect(result, isA<LdapAuthenticationToken>());
      expect(result!.isAuthenticated(), isTrue);
      expect(result.obtainName(), 'alice');
      expect(
        result.obtainAuthorities().map((authority) => authority.obtainAuthority()),
        contains('ROLE_admins'),
      );
    });

    test('binds the manager before searching when configured', () async {
      server = await _FakeLdapServer.start((id, operation) {
        if (operation.tag == 0x63) {
          return [
            _searchEntry(id, 'uid=alice,ou=people,dc=example,dc=com', {
              'uid': ['alice'],
            }),
            _searchDone(id, 0),
          ];
        }
        if (operation.tag == 0x60) return [_bindResponse(id, 0)];
        return const [];
      });

      await provider(managerDn: 'cn=manager,dc=example,dc=com').authenticate(
        LdapAuthenticationToken.unauthenticated(
          username: 'alice',
          password: 's3cret',
        ),
      );

      final binds = server.operations
          .where((operation) => operation.tag == 0x60)
          .toList();
      expect(binds, hasLength(2));
      expect(
        binds.first.children[1].obtainStringValue(),
        'cn=manager,dc=example,dc=com',
      );
      expect(utf8.decode(binds.first.children[2].value), 'manager-secret');
      expect(
        binds.last.children[1].obtainStringValue(),
        'uid=alice,ou=people,dc=example,dc=com',
      );
    });

    test('rejects a wrong password as bad credentials', () async {
      server = await _FakeLdapServer.start((id, operation) {
        if (operation.tag == 0x63) {
          return [
            _searchEntry(id, 'uid=alice,ou=people,dc=example,dc=com', {
              'uid': ['alice'],
            }),
            _searchDone(id, 0),
          ];
        }
        if (operation.tag == 0x60) return [_bindResponse(id, 49)];
        return const [];
      });

      await expectLater(
        provider().authenticate(
          LdapAuthenticationToken.unauthenticated(
            username: 'alice',
            password: 'wrong',
          ),
        ),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('masks an unknown user as bad credentials by default', () async {
      server = await _FakeLdapServer.start((id, operation) {
        if (operation.tag == 0x63) return [_searchDone(id, 0)];
        return const [];
      });

      await expectLater(
        provider().authenticate(
          LdapAuthenticationToken.unauthenticated(
            username: 'ghost',
            password: 'x',
          ),
        ),
        throwsA(isA<BadCredentialsException>()),
      );
    });

    test('reports an unknown user when masking is disabled', () async {
      server = await _FakeLdapServer.start((id, operation) {
        if (operation.tag == 0x63) return [_searchDone(id, 0)];
        return const [];
      });
      final ldap = LdapAuthenticationProvider(
        connectionFactory: _factory(server),
        userSearch: FilterLdapUserSearch(baseDn: 'dc=example'),
        hideUserNotFoundExceptions: false,
      );

      await expectLater(
        ldap.authenticate(
          LdapAuthenticationToken.unauthenticated(
            username: 'ghost',
            password: 'x',
          ),
        ),
        throwsA(isA<UsernameNotFoundException>()),
      );
    });
  });
}

SocketLdapConnectionFactory _factory(_FakeLdapServer server) =>
    SocketLdapConnectionFactory(
      host: '127.0.0.1',
      port: server.obtainPort(),
      timeout: const Duration(seconds: 5),
    );

List<int> _message(int id, void Function(LdapBerWriter operation) build) {
  final writer = LdapBerWriter();
  writer.writeSequence((message) {
    message.writeInteger(id);
    build(message);
  });
  return writer.toBytes();
}

List<int> _bindResponse(int id, int resultCode, [String diagnostic = '']) =>
    _message(id, (message) {
      message.writeApplication(1, (response) {
        response.writeEnumerated(resultCode);
        response.writeOctetString('');
        response.writeOctetString(diagnostic);
      });
    });

List<int> _searchEntry(
  int id,
  String distinguishedName,
  Map<String, List<String>> attributes,
) => _message(id, (message) {
  message.writeApplication(4, (entry) {
    entry.writeOctetString(distinguishedName);
    entry.writeSequence((sequence) {
      attributes.forEach((name, values) {
        sequence.writeSequence((attribute) {
          attribute.writeOctetString(name);
          attribute.writeSet((set) {
            for (final value in values) {
              set.writeOctetString(value);
            }
          });
        });
      });
    });
  });
});

List<int> _searchDone(int id, int resultCode, [String diagnostic = '']) =>
    _message(id, (message) {
      message.writeApplication(5, (done) {
        done.writeEnumerated(resultCode);
        done.writeOctetString('');
        done.writeOctetString(diagnostic);
      });
    });

/// A minimal LDAP server for tests, bound to a loopback port.
///
/// It decodes complete BER frames with [LdapBerReader], records every request
/// and lets the test decide which response messages to send.
class _FakeLdapServer {
  final ServerSocket _server;
  final List<StreamSubscription<Object?>> _subscriptions = [];

  /// Every request operation received, in order.
  final List<LdapBerElement> operations = [];

  _FakeLdapServer._(
    this._server,
    List<List<int>> Function(int id, LdapBerElement operation) handler,
  ) {
    _server.listen((socket) {
      final buffer = <int>[];
      _subscriptions.add(
        socket.listen((chunk) {
          buffer.addAll(chunk);
          while (true) {
            final length = LdapBerReader.frameLength(buffer);
            if (length == null || buffer.length < length) break;
            final message = buffer.sublist(0, length);
            buffer.removeRange(0, length);
            final element = LdapBerReader(message).readElement();
            final id = element.children[0].obtainIntegerValue();
            final operation = element.children[1];
            operations.add(operation);
            for (final response in handler(id, operation)) {
              socket.add(response);
            }
          }
        }),
      );
    });
  }

  static Future<_FakeLdapServer> start(
    List<List<int>> Function(int id, LdapBerElement operation) handler,
  ) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    return _FakeLdapServer._(server, handler);
  }

  int obtainPort() => _server.port;

  Future<void> close() async {
    await _server.close();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
  }
}
