import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

import './ldap_ber.dart';
import './ldap_exception.dart';
import './ldap_filter.dart';

/// {@template ldap_search_scope}
/// How deep a search descends from its base entry.
///
/// The numeric [code] is the LDAP wire value.
/// {@endtemplate}
enum LdapSearchScope {
  /// Only the base entry.
  base(0),

  /// The direct children of the base entry.
  oneLevel(1),

  /// The base entry and every descendant.
  wholeSubtree(2);

  /// {@macro ldap_search_scope}
  ///
  /// ### Parameters
  /// - [code] — the LDAP wire value.
  const LdapSearchScope(this.code);

  /// LDAP wire value.
  final int code;
}

/// {@template ldap_entry}
/// One entry returned by an LDAP search.
///
/// [distinguishedName] identifies the entry and [attributes] holds the
/// requested attribute values. LDAP values are octet strings; they are decoded
/// as UTF-8 with replacement for malformed bytes, which suits directory text
/// but loses binary data. A caller that needs raw values should search with a
/// custom connection implementation.
///
/// ### Contract and invariants
/// - [attributes] and its lists are unmodifiable.
/// - Equality compares the distinguished name and the attributes.
///
/// ### Example
/// ```dart
/// final entry = entries.first;
/// print(entry.distinguishedName);
/// print(entry.firstValueFor('cn'));
/// ```
/// {@endtemplate}
final class LdapEntry with EqualsAndHashCode {
  /// The entry's distinguished name.
  final String distinguishedName;

  /// Attribute name to decoded values.
  final Map<String, List<String>> attributes;

  /// {@macro ldap_entry}
  ///
  /// ### Parameters
  /// - [distinguishedName] — the entry DN.
  /// - [attributes] — the attribute values; copied into an unmodifiable
  ///   structure.
  LdapEntry({
    required this.distinguishedName,
    Map<String, List<String>> attributes = const {},
  }) : attributes = Map<String, List<String>>.unmodifiable({
         for (final entry in attributes.entries)
           entry.key: List<String>.unmodifiable(entry.value),
       });

  /// {@template ldap_entry.values_for}
  /// Returns all values of [name], or an empty list.
  ///
  /// ### Parameters
  /// - [name] — the attribute name, case-sensitive as returned by the server.
  ///
  /// ### Returns
  /// An unmodifiable list, possibly empty.
  /// {@endtemplate}
  List<String> valuesFor(String name) => attributes[name] ?? const [];

  /// {@template ldap_entry.first_value_for}
  /// Returns the first value of [name], or `null`.
  ///
  /// ### Parameters
  /// - [name] — the attribute name.
  ///
  /// ### Returns
  /// The first value, or `null`.
  /// {@endtemplate}
  String? firstValueFor(String name) {
    final values = attributes[name];
    return values == null || values.isEmpty ? null : values.first;
  }

  @override
  List<Object?> equalizedProperties() => [
    runtimeType,
    distinguishedName,
    attributes,
  ];
}

/// {@template ldap_connection}
/// One LDAP v3 connection.
///
/// A connection is stateful: a successful [bind] authenticates the session, and
/// later searches run as that identity until [close]. Implementations are not
/// required to be safe for concurrent operations; use one connection per
/// request or serialize calls.
///
/// ### Contract and invariants
/// - [bind] throws [LdapBindException] when the server rejects the credentials.
/// - [search] throws [LdapSearchException] for a non-success result.
/// - Both throw [LdapProtocolException] for malformed replies and
///   [LdapException] for transport failures.
/// - [close] is idempotent and releases the socket.
///
/// ### See Also
/// - [SocketLdapConnection] — the `dart:io` implementation.
/// - [LdapConnectionFactory] — creates connections.
/// {@endtemplate}
abstract interface class LdapConnection {
  /// {@template ldap_connection.bind}
  /// Authenticates the connection with a DN and password.
  ///
  /// An empty DN and password perform an anonymous bind, which some servers
  /// allow.
  ///
  /// ### Parameters
  /// - [distinguishedName] — the bind DN.
  /// - [password] — the password.
  ///
  /// ### Throws
  /// [LdapBindException] when the server returns a non-success result.
  /// {@endtemplate}
  Future<void> bind({
    required String distinguishedName,
    required String password,
  });

  /// {@template ldap_connection.search}
  /// Runs a search and collects every matching entry.
  ///
  /// ### Parameters
  /// - [baseDn] — the search base.
  /// - [filter] — the filter tree.
  /// - [scope] — how deep to descend; defaults to
  ///   [LdapSearchScope.wholeSubtree].
  /// - [attributes] — attributes to return; empty means all user attributes.
  /// - [sizeLimit] — a server-side limit; `0` means no limit.
  /// - [timeout] — overrides the connection read timeout for this call.
  ///
  /// ### Returns
  /// The matching entries, possibly empty.
  ///
  /// ### Throws
  /// [LdapSearchException] for a non-success result and
  /// [LdapProtocolException] for malformed replies.
  /// {@endtemplate}
  Future<List<LdapEntry>> search({
    required String baseDn,
    required LdapFilter filter,
    LdapSearchScope scope = LdapSearchScope.wholeSubtree,
    List<String> attributes = const [],
    int sizeLimit = 0,
    Duration? timeout,
  });

  /// {@template ldap_connection.close}
  /// Sends an unbind when possible and closes the transport.
  ///
  /// The unbind is best effort: a peer that already disconnected does not make
  /// closing fail.
  /// {@endtemplate}
  Future<void> close();
}

/// {@template ldap_connection_factory}
/// Creates [LdapConnection]s.
///
/// The factory is the seam a provider depends on, so a deployment can supply
/// pooled, TLS-configured or test connections without changing the provider.
///
/// ### See Also
/// - [SocketLdapConnectionFactory] — the `dart:io` implementation.
/// {@endtemplate}
abstract interface class LdapConnectionFactory {
  /// {@template ldap_connection_factory.connect}
  /// Opens a new connection.
  ///
  /// ### Returns
  /// An unbound connection.
  ///
  /// ### Throws
  /// [LdapException] when the server cannot be reached.
  /// {@endtemplate}
  Future<LdapConnection> connect();
}

/// {@template socket_ldap_connection_factory}
/// [LdapConnectionFactory] that opens plain or TLS sockets with `dart:io`.
///
/// ### Contract and invariants
/// - [useTls] selects [SecureSocket]; the system trust store is used unless
///   [securityContext] supplies another.
/// - A failed connection throws [LdapException] wrapping the socket error.
/// - Each [connect] call opens a fresh connection.
///
/// ### Example
/// ```dart
/// final factory = SocketLdapConnectionFactory(host: 'ldap.example.com');
/// final connection = await factory.connect();
/// ```
///
/// ### See Also
/// - [LdapConnectionFactory] — the contract.
/// {@endtemplate}
final class SocketLdapConnectionFactory implements LdapConnectionFactory {
  /// Server host name or address.
  final String host;

  /// Server port; defaults to 389.
  final int port;

  /// Whether to use TLS (LDAPS) instead of a plain socket.
  final bool useTls;

  /// Connect and read timeout; defaults to 30 seconds.
  final Duration timeout;

  /// TLS context used when [useTls] is true.
  final SecurityContext? securityContext;

  /// {@macro socket_ldap_connection_factory}
  ///
  /// ### Parameters
  /// - [host] and [port] — the server endpoint.
  /// - [useTls] and [securityContext] — TLS options.
  /// - [timeout] — connect and read timeout.
  const SocketLdapConnectionFactory({
    required this.host,
    this.port = 389,
    this.useTls = false,
    this.timeout = const Duration(seconds: 30),
    this.securityContext,
  });

  @override
  Future<LdapConnection> connect() async {
    try {
      final socket = useTls
          ? await SecureSocket.connect(
              host,
              port,
              context: securityContext,
              timeout: timeout,
            )
          : await Socket.connect(host, port, timeout: timeout);
      socket.setOption(SocketOption.tcpNoDelay, true);
      return SocketLdapConnection._(socket, timeout);
    } on Object catch (error) {
      throw LdapException('Cannot connect to LDAP server $host:$port', error);
    }
  }
}

/// {@template socket_ldap_connection}
/// [LdapConnection] over a `dart:io` [Socket].
///
/// It encodes LDAP v3 messages with [LdapBerWriter], frames replies with
/// [LdapBerReader.frameLength] and decodes them with [LdapBerReader]. One
/// operation runs at a time; the class is not designed for concurrent requests
/// on the same connection.
///
/// ### Notes
/// Messages whose id does not match the outstanding request (for example
/// unsolicited notifications) are skipped. The connection does not implement
/// StartTLS or SASL; [SocketLdapConnectionFactory.useTls] provides LDAPS and
/// [bind] implements simple authentication.
///
/// ### See Also
/// - [LdapConnection] — the contract.
/// - [LdapBerReader] and [LdapBerWriter] — the codec.
/// {@endtemplate}
final class SocketLdapConnection implements LdapConnection {
  final Socket _socket;
  final StreamIterator<List<int>> _input;
  final Duration _timeout;
  final List<int> _buffer = [];

  int _messageId = 0;
  bool _closed = false;

  /// Wraps an open [socket].
  ///
  /// ### Parameters
  /// - [socket] — a connected socket.
  /// - [timeout] — read timeout per message.
  SocketLdapConnection._(this._socket, this._timeout)
    : _input = StreamIterator<List<int>>(_socket);

  @override
  Future<void> bind({
    required String distinguishedName,
    required String password,
  }) async {
    final id = ++_messageId;
    final writer = LdapBerWriter();
    writer.writeSequence((message) {
      message.writeInteger(id);
      message.writeApplication(0, (request) {
        request.writeInteger(3);
        request.writeOctetString(distinguishedName);
        request.writeContextPrimitive(0, utf8.encode(password));
      });
    });
    await _send(writer.toBytes());

    final response = await _readOperation(id);
    if (response.tag != 0x61) {
      throw LdapProtocolException(
        'Expected a bind response (0x61) but received 0x${response.tag.toRadixString(16)}',
      );
    }
    final resultCode = _resultCode(response);
    if (resultCode != 0) {
      throw LdapBindException(resultCode, _diagnostic(response));
    }
  }

  @override
  Future<List<LdapEntry>> search({
    required String baseDn,
    required LdapFilter filter,
    LdapSearchScope scope = LdapSearchScope.wholeSubtree,
    List<String> attributes = const [],
    int sizeLimit = 0,
    Duration? timeout,
  }) async {
    final id = ++_messageId;
    final writer = LdapBerWriter();
    writer.writeSequence((message) {
      message.writeInteger(id);
      message.writeApplication(3, (request) {
        request.writeOctetString(baseDn);
        request.writeEnumerated(scope.code);
        request.writeEnumerated(3); // never dereference aliases
        request.writeInteger(sizeLimit);
        request.writeInteger(0); // no server-side time limit
        request.writeBoolean(false); // typesOnly
        filter.writeTo(request);
        request.writeSequence((requested) {
          for (final attribute in attributes) {
            requested.writeOctetString(attribute);
          }
        });
      });
    });
    await _send(writer.toBytes());

    final entries = <LdapEntry>[];
    while (true) {
      final operation = await _readOperation(id, timeout: timeout);
      switch (operation.tag) {
        case 0x64: // searchResEntry
          entries.add(_readEntry(operation));
          break;
        case 0x73: // searchResRef
          continue;
        case 0x65: // searchResDone
          final resultCode = _resultCode(operation);
          if (resultCode != 0) {
            throw LdapSearchException(resultCode, _diagnostic(operation));
          }
          return entries;
        default:
          throw LdapProtocolException(
            'Unexpected search operation 0x${operation.tag.toRadixString(16)}',
          );
      }
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      final writer = LdapBerWriter();
      writer.writeSequence((message) {
        message.writeInteger(++_messageId);
        message.writeApplicationPrimitive(2, const []);
      });
      _socket.add(writer.toBytes());
      await _socket.flush();
    } on Object {
      // The peer may already be gone; closing the socket below is what matters.
    } finally {
      await _input.cancel();
      try {
        await _socket.close();
      } on Object {
        _socket.destroy();
      }
    }
  }

  /// Sends one encoded message.
  Future<void> _send(List<int> message) async {
    if (_closed) {
      throw LdapException('LDAP connection is closed');
    }
    try {
      _socket.add(message);
      await _socket.flush();
    } on Object catch (error) {
      throw LdapException('Failed to send the LDAP request', error);
    }
  }

  /// Reads one complete LDAP message.
  Future<Uint8List> _readMessage() async {
    while (true) {
      final length = LdapBerReader.frameLength(_buffer);
      if (length != null && _buffer.length >= length) {
        final message = Uint8List.fromList(_buffer.sublist(0, length));
        _buffer.removeRange(0, length);
        return message;
      }

      final bool hasNext;
      try {
        hasNext = await _input.moveNext().timeout(_timeout);
      } on TimeoutException catch (error) {
        throw LdapException('Timed out waiting for an LDAP response', error);
      } on Object catch (error) {
        throw LdapException('Failed to read from the LDAP connection', error);
      }
      if (!hasNext) {
        throw LdapProtocolException('LDAP server closed the connection');
      }
      _buffer.addAll(_input.current);
    }
  }

  /// Reads the next operation whose message id is [id].
  Future<LdapBerElement> _readOperation(int id, {Duration? timeout}) async {
    final effectiveTimeout = timeout ?? _timeout;
    while (true) {
      final message = await _readMessage().timeout(
        effectiveTimeout,
        onTimeout: () =>
            throw LdapException('Timed out waiting for an LDAP response'),
      );
      final element = LdapBerReader(message).readElement();
      if (element.tag != 0x30 || element.children.length < 2) {
        throw LdapProtocolException(
          'LDAP message is not a two-element SEQUENCE',
        );
      }
      final messageId = element.children[0].obtainIntegerValue();
      if (messageId == id) {
        return element.children[1];
      }
      // Unsolicited notification or a late response for another request.
    }
  }

  /// Reads a search result entry.
  static LdapEntry _readEntry(LdapBerElement operation) {
    if (operation.children.length < 2) {
      throw LdapProtocolException(
        'Search result entry is missing its attributes',
      );
    }
    final distinguishedName = operation.children[0].obtainStringValue();
    final attributes = <String, List<String>>{};
    for (final attribute in operation.children[1].children) {
      if (attribute.children.length < 2) {
        throw LdapProtocolException('Search attribute is missing its values');
      }
      final name = attribute.children[0].obtainStringValue();
      attributes[name] = [
        for (final value in attribute.children[1].children) value.obtainStringValue(),
      ];
    }
    return LdapEntry(
      distinguishedName: distinguishedName,
      attributes: attributes,
    );
  }

  /// Reads the result code from a response operation.
  static int _resultCode(LdapBerElement operation) {
    if (operation.children.isEmpty) {
      throw LdapProtocolException('LDAP response has no result code');
    }
    return operation.children[0].obtainIntegerValue();
  }

  /// Reads the diagnostic message from a response operation, if present.
  static String? _diagnostic(LdapBerElement operation) {
    if (operation.children.length < 3) return null;
    final diagnostic = operation.children[2].obtainStringValue();
    return diagnostic.isEmpty ? null : diagnostic;
  }
}
