// ---------------------------------------------------------------------------
// 🍃 Jetleaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & Jetleaf Contributors. All rights reserved.
//
// This source file is part of the Jetleaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the Jetleaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'dart:async';
import 'dart:convert';

import 'package:googleapis_auth/auth_io.dart' show AccessCredentials;
import 'package:http/http.dart' as http;
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_firebase/firebase.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../firebase_credentials.dart';
import '../firebase_driver_config.dart';
import '../firebase_exception_translator.dart';
import '../firebase_http_error.dart';

/// {@template realtime_channel_factory}
/// Opens a [WebSocketChannel] for a Realtime Database URI.
///
/// The transport calls it with the fully built `ws(s)://.../.ws?v=5` URI and
/// awaits `channel.ready` before sending anything. It is a function so tests
/// can inject an in-memory channel instead of opening a socket, and so an
/// application can add headers or a proxy without subclassing the transport.
/// {@endtemplate}
typedef RealtimeChannelFactory = Future<WebSocketChannel> Function(Uri uri);

/// {@template realtime_rest_transport}
/// [RealtimeTransport] over the Firebase REST and WebSocket APIs.
///
/// Reads and writes use the REST interface: append `.json` to a database path
/// and send `GET`, `PUT`, `PATCH`, `POST` or `DELETE`. Live listening uses the
/// Realtime Database wire protocol over a WebSocket at `/.ws?v=5`, because
/// REST only offers server-sent events while the wire protocol delivers the
/// same `put`/`patch` notifications the Firebase SDKs use.
///
/// Authentication is optional at this layer. When an [accessToken] supplier is
/// given, REST requests carry `auth=<token>` and the WebSocket session sends an
/// `auth` frame with the token as `cred` after the server handshake; when it is
/// absent, requests rely on public security rules or an emulator. The token is
/// never put in the socket URI, so it does not appear in URI logs.
///
/// ### Contract and invariants
/// - Paths are relative to the database root and may be empty for the root;
///   leading, trailing and duplicate slashes are normalized.
/// - REST responses are decoded from JSON; an empty body (for example a
///   `204 No Content`) is returned as `null`.
/// - Non-success HTTP statuses are translated by
///   [FirebaseExceptionTranslator] into [DataAccessException] subtypes.
/// - Listeners are cold streams: each subscription opens its own WebSocket,
///   and cancelling it sends an `unlisten` request and closes the socket.
/// - [close] is idempotent and terminal: it ends active streams and later
///   operations throw [IllegalStateException].
/// - The wire protocol is undocumented and may change; parsing ignores unknown
///   frames and reacts only to documented data actions.
///
/// ### Example
/// ```dart
/// final transport = RealtimeRestTransport(
///   config: FirebaseConfig(projectId: 'demo'),
/// );
/// await transport.set('users/ada', {'name': 'Ada'});
/// print(await transport.get('users/ada'));
/// await for (final event in transport.onValue('users')) {
///   print(event.getValue());
/// }
/// ```
///
/// ### See Also
/// - [RealtimeEvent]
/// - [RealtimeChildEvent]
/// - [RealtimeChannelFactory]
/// {@endtemplate}
final class RealtimeRestTransport implements RealtimeTransport {
  /// {@template realtime_rest_transport_config}
  /// The adapter configuration providing database URL, namespace and emulator
  /// settings.
  /// {@endtemplate}
  final FirebaseConfig config;

  /// {@template realtime_rest_transport_client}
  /// HTTP client used for REST calls.
  ///
  /// It may already be authenticated, for example an auto-refreshing client
  /// from [FirebaseCredentials.createAuthClient]; [accessToken] is only needed
  /// when requests must add the token themselves.
  /// {@endtemplate}
  final http.Client client;

  /// {@template realtime_rest_transport_translator}
  /// Translator applied to HTTP and socket failures.
  /// {@endtemplate}
  final DatabaseExceptionTranslator translator;

  /// {@template realtime_rest_transport_access_token}
  /// Optional supplier of the OAuth token used for auth, or `null` to send no
  /// credentials.
  /// {@endtemplate}
  final FirebaseAccessTokenSupplier? accessToken;

  /// {@template realtime_rest_transport_credentials}
  /// Optional credentials used to mint an `auth` token when [accessToken] is
  /// not supplied.
  ///
  /// It is the driver's [FirebaseCredentials] pod, so a replacement pod -
  /// including a subclass - authenticates Realtime requests too. The obtained
  /// token is cached until shortly before it expires.
  /// {@endtemplate}
  final FirebaseCredentials? credentials;

  /// {@template realtime_rest_transport_channel_factory}
  /// Opens the WebSocket used by [onValue] and [onChild].
  /// {@endtemplate}
  final RealtimeChannelFactory channelFactory;

  /// {@template realtime_rest_transport_connect_timeout}
  /// Maximum time to wait for the WebSocket handshake.
  /// {@endtemplate}
  final Duration connectTimeout;

  /// Whether [close] closes [client].
  final bool _ownsClient;

  /// Token obtained from [credentials], reused until it is about to expire.
  AccessCredentials? _accessCredentials;

  /// Whether [close] has run.
  bool _closed = false;

  /// Active listeners, closed together by [close].
  final Set<_RealtimeSubscription<Object?>> _subscriptions = {};

  /// {@template realtime_rest_transport_constructor}
  /// Creates a Realtime Database transport.
  ///
  /// ### Parameters
  /// - [config]: database URL, namespace and emulator settings.
  /// - [client]: HTTP client for REST calls; defaults to a new
  ///   `http.Client()`, which this transport then owns and closes.
  /// - [accessToken]: optional OAuth token supplier; wins over
  ///   [credentials].
  /// - [credentials]: optional credentials used to mint a token when
  ///   [accessToken] is absent.
  /// - [translator]: error translator; defaults to
  ///   [FirebaseExceptionTranslator].
  /// - [channelFactory]: WebSocket opener; defaults to
  ///   `WebSocketChannel.connect`.
  /// - [connectTimeout]: handshake timeout; defaults to 30 seconds.
  /// {@endtemplate}
  RealtimeRestTransport({
    required this.config,
    http.Client? client,
    this.accessToken,
    this.credentials,
    this.translator = const FirebaseExceptionTranslator(),
    RealtimeChannelFactory? channelFactory,
    this.connectTimeout = const Duration(seconds: 30),
  }) : client = client ?? http.Client(),
       _ownsClient = client == null,
       channelFactory = channelFactory ?? ((uri) async => WebSocketChannel.connect(uri));

  @override
  Future<Object?> get(String path) async {
    _ensureOpen();
    final uri = await _restUri(path);
    final response = await _send('GET', uri);
    return _decode(response.body, uri);
  }

  @override
  Future<void> set(String path, Object? value) async {
    _ensureOpen();
    final uri = await _restUri(path);
    await _send('PUT', uri, body: _encode(value, uri));
  }

  @override
  Future<void> update(String path, Map<String, Object?> values) async {
    _ensureOpen();
    final uri = await _restUri(path);
    await _send('PATCH', uri, body: _encode(values, uri));
  }

  @override
  Future<String> push(String path, Object? value) async {
    _ensureOpen();
    final uri = await _restUri(path);
    final response = await _send('POST', uri, body: _encode(value, uri));
    final decoded = _decode(response.body, uri);
    final name = decoded is Map ? decoded['name'] : null;
    if (name is! String || name.isEmpty) {
      throw DataAccessException(
        'The Realtime Database did not return a key for the pushed value at '
        '"$path".',
        decoded,
      );
    }
    return name;
  }

  @override
  Future<void> remove(String path) async {
    _ensureOpen();
    final uri = await _restUri(path);
    await _send('DELETE', uri);
  }

  @override
  Stream<RealtimeEvent> onValue(String path) {
    _ensureOpen();
    return _listen(path, (path, previous, next) => [RealtimeEvent(path, next)]);
  }

  @override
  Stream<RealtimeChildEvent> onChild(String path) {
    _ensureOpen();
    return _listen(path, _diffChildren);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final subscriptions = _subscriptions.toList(growable: false);
    _subscriptions.clear();
    for (final subscription in subscriptions) {
      await subscription.close();
    }
    if (_ownsClient) {
      client.close();
    }
  }

  /// Builds the REST URI for [path], including namespace and auth.
  ///
  /// The path is normalized and `.json` appended, as the REST API requires.
  /// Emulator sessions always carry `ns`; a token, when available, is sent as
  /// `auth`.
  Future<Uri> _restUri(String path) async {
    final normalized = _normalize(path);
    final base = config.realtimeRestBaseUri;
    final basePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    final parameters = <String, String>{
      if (config.usesDatabaseEmulator) 'ns': config.realtimeNamespace,
    };
    final token = await _token();
    if (token != null && token.isNotEmpty) {
      parameters['auth'] = token;
    }
    final suffix = normalized.isEmpty ? '/.json' : '/$normalized.json';
    return base.replace(
      path: '$basePath$suffix',
      queryParameters: parameters.isEmpty ? null : parameters,
    );
  }

  /// Builds the WebSocket URI for the wire protocol.
  ///
  /// It targets `/.ws` with protocol version `5`; emulator sessions add the
  /// namespace. Credentials are not part of the URI - they are sent as an
  /// `auth` frame after the server handshake.
  Uri _webSocketUri() {
    final base = config.realtimeWebSocketUri;
    return base.replace(
      path: '/.ws',
      queryParameters: {
        'v': '5',
        if (config.usesDatabaseEmulator) 'ns': config.realtimeNamespace,
      },
    );
  }

  /// Returns the current access token.
  ///
  /// A configured [accessToken] supplier wins. Otherwise, when [credentials]
  /// are present, a token is obtained through
  /// [FirebaseCredentials.obtainAccessCredentials] and cached until a minute
  /// before it expires. Without either, no token is sent, which public rules
  /// and emulators accept.
  ///
  /// ### Throws
  /// A Jetleaf exception when the token exchange fails: Jetleaf errors are
  /// rethrown unchanged and everything else is translated by [translator].
  Future<String?> _token() async {
    final supplier = accessToken;
    if (supplier != null) return supplier();

    final source = credentials;
    if (source == null) return null;

    final cached = _accessCredentials;
    final now = DateTime.now().toUtc();
    if (cached != null &&
        cached.accessToken.expiry.isAfter(now.add(const Duration(minutes: 1)))) {
      return cached.accessToken.data;
    }

    try {
      final obtained = await source.obtainAccessCredentials(client);
      _accessCredentials = obtained;
      return obtained.accessToken.data;
    } on RuntimeException {
      rethrow;
    } on Object catch (error) {
      throw translator.translate(
        error,
        sql: 'obtaining a Firebase access token',
      );
    }
  }

  /// Sends one REST request and returns the response.
  ///
  /// HTTP failures are translated here; connection errors surface as
  /// [http.ClientException] and are translated too, so callers only see
  /// [DataAccessException].
  Future<http.Response> _send(String method, Uri uri, {String? body}) async {
    final request = http.Request(method, uri);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = body;
    }
    final http.Response response;
    try {
      response = await http.Response.fromStream(await client.send(request));
    } on Object catch (error) {
      throw translator.translate(error, sql: '$method $uri');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw translator.translate(
        FirebaseHttpError(
          response.statusCode,
          response.reasonPhrase ?? response.body,
          uri,
        ),
        sql: '$method $uri',
      );
    }
    return response;
  }

  /// Encodes [value] as JSON, translating encoding failures.
  ///
  /// `jsonEncode` rejects non-encodable objects with a
  /// `JsonUnsupportedObjectError`, which is not a Jetleaf exception, so it is
  /// wrapped in [IllegalArgumentException].
  String _encode(Object? value, Uri uri) {
    if (value == null) return 'null';
    try {
      return jsonEncode(value);
    } on JsonUnsupportedObjectError catch (error) {
      throw IllegalArgumentException('The value for $uri cannot be encoded as JSON: ${error.cause ?? error}');
    }
  }

  /// Decodes a JSON response body.
  ///
  /// An empty body means "no content" and yields `null`. Malformed JSON is a
  /// server or proxy failure, reported as [DataAccessException] rather than a
  /// raw [FormatException].
  Object? _decode(String body, Uri uri) {
    if (body.trim().isEmpty) return null;
    try {
      return jsonDecode(body);
    } on FormatException catch (error) {
      throw DataAccessException(
        'The Realtime Database returned invalid JSON from $uri: '
        '${error.message}',
        error,
      );
    }
  }

  /// Creates the cold stream behind [onValue] and [onChild].
  ///
  /// Each subscription gets its own socket and is tracked so [close] can end
  /// it. [map] turns a snapshot transition into the concrete event types the
  /// caller expects.
  Stream<T> _listen<T>(
    String path,
    Iterable<T> Function(String path, Object? previous, Object? next) map,
  ) {
    late StreamController<T> controller;
    _RealtimeSubscription<T>? subscription;
    controller = StreamController<T>(
      onListen: () {
        subscription = _RealtimeSubscription<T>(
          this,
          _normalize(path),
          map,
          controller,
        );
        unawaited(subscription!.start());
      },
      onCancel: () async {
        final active = subscription;
        subscription = null;
        if (active != null) {
          _untrack(active);
          await active.close();
        }
      },
    );
    return controller.stream;
  }

  /// Registers a subscription so [close] can end it.
  void _track(_RealtimeSubscription<Object?> subscription) =>
      _subscriptions.add(subscription);

  /// Unregisters a finished subscription.
  void _untrack(_RealtimeSubscription<Object?> subscription) =>
      _subscriptions.remove(subscription);

  /// Throws when the transport has been closed.
  void _ensureOpen() {
    if (_closed) {
      throw IllegalStateException('This RealtimeRestTransport has been closed');
    }
  }
}

/// {@template realtime_subscription}
/// One active WebSocket listen used by [RealtimeRestTransport.onValue] or
/// [RealtimeTransport.onChild].
///
/// It owns the socket, the local mirror of the listened subtree and the diffing
/// that turns server messages into events. It is private because the
/// transport's streams are the public contract; the class keeps one
/// subscription's state (request ids, snapshot, socket) out of the transport.
///
/// ### Protocol behaviour
/// After the server sends its `h` (hello) control frame, it answers an `auth`
/// frame with a status and the listen request as `{"r": n, "b": {"s": "ok"}}`.
/// Data arrives as `{"a": "d", "b": {"p": path, "d": data}}` for a put and
/// `{"a": "m", "b": {"p": path, "d": data}}` for a merge. Keep-alives and
/// unknown actions are ignored; `{"a": "c"}` (listen cancelled) and
/// `{"a": "ac"}` (auth revoked) end the stream with an error.
/// {@endtemplate}
final class _RealtimeSubscription<T> {
  /// Transport that owns configuration, token supplier and translator.
  final RealtimeRestTransport _transport;

  /// Normalized listened path without a leading slash.
  final String _path;

  /// Turns a snapshot transition into the events of the caller's stream.
  final Iterable<T> Function(String path, Object? previous, Object? next) _map;

  /// Sink for emitted events and terminal errors.
  final StreamController<T> _controller;

  /// Request number of the listen frame, echoed by the server in responses.
  int _listenRequest = 0;

  /// Request number of the auth frame, or `0` when no token was sent.
  int _authRequest = 0;

  /// Next request number for frames sent on this socket.
  int _nextRequest = 0;

  /// The open socket, once connected.
  WebSocketChannel? _channel;

  /// Subscription to the socket's incoming messages.
  StreamSubscription<Object?>? _messages;

  /// Latest mirrored value at [_path].
  Object? _snapshot;

  /// Whether the stream has been cancelled or has failed.
  bool _closed = false;

  /// Creates a subscription; call [start] to open the socket.
  _RealtimeSubscription(
    this._transport,
    this._path,
    this._map,
    this._controller,
  );

  /// Opens the socket, authenticates and registers the listen.
  ///
  /// Any failure - connection, timeout, handshake or permission - is reported
  /// on the stream as a translated [DataAccessException] and closes it. The
  /// method never throws to its caller, because it runs from `onListen` where
  /// there is nobody to catch it.
  Future<void> start() async {
    _transport._track(this);
    try {
      final uri = _transport._webSocketUri();
      final channel = await _transport.channelFactory(uri);
      if (_closed) {
        await channel.sink.close();
        return;
      }
      _channel = channel;
      await channel.ready.timeout(_transport.connectTimeout);
      if (_closed) {
        await close();
        return;
      }
      _messages = channel.stream.listen(
        _onFrame,
        onError: (Object error, StackTrace stack) => _fail(error, stack),
        onDone: _onDone,
        cancelOnError: false,
      );
      final token = await _transport._token();
      if (token != null && token.isNotEmpty) {
        _authRequest = _send({
          'a': 'auth',
          'b': {'cred': token},
        });
      }
      _listenRequest = _send({
        'a': 'q',
        'b': {'p': '/$_path', 'h': ''},
      });
    } on Object catch (error, stack) {
      _fail(error, stack);
    }
  }

  /// Sends one data frame and returns its request number.
  ///
  /// The wire format wraps every payload in `{"t": "d", "d": {...}}`; the
  /// request number is assigned here so responses can be matched.
  int _send(Map<String, Object?> payload) {
    final request = ++_nextRequest;
    final frame = jsonEncode({
      't': 'd',
      'd': {'r': request, ...payload},
    });
    _channel?.sink.add(frame);
    return request;
  }

  /// Handles one incoming WebSocket frame.
  ///
  /// Text frames are JSON; binary frames are decoded as UTF-8 first. Frames
  /// that are not objects, or that use an unknown protocol layer, are ignored
  /// on purpose so a protocol addition cannot break an established listener.
  void _onFrame(Object? frame) {
    if (_closed) return;
    final String text;
    if (frame is String) {
      text = frame;
    } else if (frame is List<int>) {
      try {
        text = utf8.decode(frame);
      } on FormatException catch (error) {
        _fail(
          DataAccessException(
            'The Realtime Database sent a binary frame that is not UTF-8.',
            error,
          ),
        );
        return;
      }
    } else {
      return;
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on FormatException catch (error) {
      _fail(
        DataAccessException(
          'The Realtime Database sent a frame that is not JSON.',
          error,
        ),
      );
      return;
    }
    if (decoded is! Map) return;

    final layer = decoded['t'];
    if (layer == 'c') {
      _onControl(decoded['d']);
    } else if (layer == 'd') {
      _onData(decoded['d']);
    }
  }

  /// Handles a control frame (`t: "c"`).
  ///
  /// The server hello needs no reply, but a server ping is answered with a
  /// pong so long-lived listens stay open behind proxies.
  void _onControl(Object? payload) {
    if (payload is! Map) return;
    if (payload['t'] == 'p') {
      _channel?.sink.add(
        jsonEncode({
          't': 'c',
          'd': {'t': 'o', 'd': {}},
        }),
      );
    }
  }

  /// Handles a data frame (`t: "d"`).
  ///
  /// Three shapes exist: a response carrying `r` and `b`, a push carrying `a`
  /// and `b`, and a keep-alive carrying `t: "k"`. Responses to the auth and
  /// listen requests are checked for their `ok` status; pushes are applied to
  /// the snapshot.
  void _onData(Object? payload) {
    if (payload is! Map) return;
    if (payload['t'] == 'k') return;

    final body = payload['b'];
    final request = payload['r'];
    if (body is Map && request is int) {
      final status = body['s'];
      if (request == _authRequest && status is String && status != 'ok') {
        _fail(
          DataAccessException(
            'Realtime Database authentication failed: '
            '${body['d'] ?? status}',
          ),
        );
        return;
      }
      if (request == _listenRequest && status is String && status != 'ok') {
        _fail(
          DataAccessException(
            'Realtime Database refused to listen at "$_path": '
            '${body['d'] ?? status}',
          ),
        );
        return;
      }
      return;
    }

    final action = payload['a'];
    if (body is! Map || action is! String) return;
    switch (action) {
      case 'd':
        _apply(body, merge: false);
        return;
      case 'm':
        _apply(body, merge: true);
        return;
      case 'c':
        _fail(
          DataAccessException(
            'The Realtime Database cancelled the listener at "$_path"; '
            'the security rules may deny access.',
          ),
        );
        return;
      case 'ac':
        _fail(
          DataAccessException('The Realtime Database revoked the credential: ${body['s'] ?? 'unknown'} ${body['d'] ?? ''}'.trim()),
        );
        return;
      default:
        return;
    }
  }

  /// Applies a put or merge push to the snapshot and emits events.
  ///
  /// [body] carries `p` (absolute path of the change) and `d` (data). A put
  /// replaces the subtree; a merge writes each child of `d` at `p`. Events are
  /// emitted after the snapshot is updated so listeners always see a
  /// consistent value.
  void _apply(Map body, {required bool merge}) {
    final rawPath = body['p'];
    final absolute = rawPath is String ? _segments(rawPath) : const <String>[];
    final path = _relativeTo(_segments(_path), absolute);
    if (path == null) return;
    final data = body['d'];
    final previous = _snapshot;

    if (merge && data is Map) {
      var next = _snapshot;
      for (final entry in data.entries) {
        next = _write(next, [...path, '${entry.key}'], entry.value);
      }
      _snapshot = next;
    } else {
      _snapshot = _write(_snapshot, path, data);
    }

    if (_closed) return;
    for (final event in _map(_path, previous, _snapshot)) {
      _controller.add(event);
    }
  }

  /// Closes the socket and the stream, optionally with an error.
  ///
  /// It is idempotent and sends an `unlisten` request before closing when the
  /// listen was registered, so the server frees the subscription immediately
  /// instead of waiting for the socket to drop.
  Future<void> close({Object? error, StackTrace? stackTrace}) async {
    if (_closed) return;
    _closed = true;
    if (_listenRequest > 0) {
      try {
        _send({
          'a': 'n',
          'b': {'p': '/$_path'},
        });
      } on Object {
        // The socket may already be gone; closing is best effort.
      }
    }
    await _messages?.cancel();
    _messages = null;
    try {
      await _channel?.sink.close();
    } on Object {
      // A socket that failed to close must not mask the original error.
    }
    _channel = null;
    if (error != null) {
      _controller.addError(error, stackTrace);
    }
    await _controller.close();
  }

  /// Reports a terminal failure on the stream.
  void _fail(Object error, [StackTrace? stackTrace]) {
    final translated = error is DataAccessException
      ? error
      : _transport.translator.translate(
          error,
          sql: 'listening at Realtime Database path "$_path"',
        );
    unawaited(close(error: translated, stackTrace: stackTrace));
  }

  /// Handles the server closing the socket.
  void _onDone() {
    if (_closed) return;
    _closed = true;
    _transport._untrack(this);
    unawaited(_controller.close());
  }
}

/// Normalizes a database path by trimming and collapsing slashes.
///
/// The REST API wants relative paths (`users/ada.json`) while the wire protocol
/// wants absolute ones (`/users/ada`); keeping paths slash-free internally
/// makes both conversions a single interpolation.
String _normalize(String path) {
  final segments = _segments(path);
  return segments.join('/');
}

/// Splits a path into non-empty segments.
List<String> _segments(String path) => [
  for (final segment in path.split('/'))
    if (segment.isNotEmpty) segment,
];

/// Returns [absolute] without the [base] prefix, or `null` when it is outside.
///
/// The wire protocol reports absolute paths from the database root while a
/// listener mirrors only its own subtree, so pushes for other subtrees are
/// ignored and pushes below the listened path are applied relatively.
List<String>? _relativeTo(List<String> base, List<String> absolute) {
  if (absolute.length < base.length) return null;
  for (var index = 0; index < base.length; index++) {
    if (absolute[index] != base[index]) return null;
  }
  return absolute.sublist(base.length);
}

/// Writes [value] at [path] in a copy of [root] and returns the new root.
///
/// Maps are copied at every level so the previous snapshot stays intact for
/// diffing; a non-map parent becomes a map, matching Firebase's tree model
/// where a location cannot hold both a value and children. A `null` value
/// removes the key, which is how Firebase expresses deletion.
Object? _write(Object? root, List<String> path, Object? value) {
  if (path.isEmpty) return value;
  final head = path.first;
  final base = root is Map
      ? Map<String, Object?>.from(root)
      : <String, Object?>{};
  final child = _write(base[head], path.sublist(1), value);
  if (child == null) {
    base.remove(head);
  } else {
    base[head] = child;
  }
  return base;
}

/// Computes child events between two snapshots.
///
/// Maps are compared key by key: new keys are `added`, changed values
/// `changed` and missing keys `removed`. A non-map snapshot is treated as one
/// child with a `null` key so scalar locations still produce events.
Iterable<RealtimeChildEvent> _diffChildren(
  String path,
  Object? previous,
  Object? next,
) sync* {
  final before = previous is Map ? previous : const <String, Object?>{};
  final after = next is Map ? next : const <String, Object?>{};

  for (final entry in after.entries) {
    final key = '${entry.key}';
    if (!before.containsKey(entry.key)) {
      yield RealtimeChildEvent(
        RealtimeChildEventType.added,
        path,
        key,
        entry.value,
      );
    } else if (!_deepEquals(before[entry.key], entry.value)) {
      yield RealtimeChildEvent(
        RealtimeChildEventType.changed,
        path,
        key,
        entry.value,
      );
    }
  }
  for (final entry in before.entries) {
    if (!after.containsKey(entry.key)) {
      yield RealtimeChildEvent(
        RealtimeChildEventType.removed,
        path,
        '${entry.key}',
        entry.value,
      );
    }
  }

  if (previous is! Map && next is! Map && !_deepEquals(previous, next)) {
    if (previous == null && next != null) {
      yield RealtimeChildEvent(RealtimeChildEventType.added, path, '', next);
    } else {
      yield RealtimeChildEvent(RealtimeChildEventType.changed, path, '', next);
    }
  } else if (previous is! Map && previous != null && next is Map) {
    yield RealtimeChildEvent(
      RealtimeChildEventType.removed,
      path,
      '',
      previous,
    );
  } else if (previous is Map && next is! Map && next != null) {
    yield RealtimeChildEvent(RealtimeChildEventType.added, path, '', next);
  }
}

/// Compares JSON-shaped values structurally.
///
/// Maps compare their keys and values recursively, lists element by element,
/// and scalars with `==`. It avoids emitting child events for snapshots that
/// did not actually change.
bool _deepEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key)) return false;
      if (!_deepEquals(entry.value, b[entry.key])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (!_deepEquals(a[index], b[index])) return false;
    }
    return true;
  }
  return a == b;
}
