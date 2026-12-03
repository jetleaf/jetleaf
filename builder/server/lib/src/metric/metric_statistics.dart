import 'dart:convert';

import 'package:googleapis_auth/auth_io.dart' as auth;
import 'package:jetleaf/core.dart';

/// Normalizes a Firebase service-account private key into a real PEM string.
///
/// Secrets injected through environment variables often arrive with literal
/// `\n` / `\r\n` sequences or double-encoded JSON string escaping.
/// `googleapis_auth` splits the PEM with `LineSplitter`, so every line break
/// must be a real newline before it is handed over.
String normalizePemKey(String privateKey) {
  var keyText = privateKey.trim();

  if (keyText.startsWith('"') && keyText.endsWith('"')) {
    try {
      final decodedAgain = jsonDecode(keyText);
      if (decodedAgain is String) keyText = decodedAgain;
    } catch (_) {
      // Not double-encoded; keep the original text.
    }
  }

  var rawPem = keyText
      .replaceAll(r'\r\n', '\n')
      .replaceAll(r'\n', '\n')
      .replaceAll(r'\r', '\n')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');

  final pemMatch = RegExp(
    r'-----BEGIN (?:RSA |EC |ENCRYPTED )?PRIVATE KEY-----'
    r'[\s\S]*?'
    r'-----END (?:RSA |EC |ENCRYPTED )?PRIVATE KEY-----',
  ).firstMatch(rawPem);

  if (pemMatch == null) {
    throw StateError(
      'Firebase private_key is not a valid PEM (missing BEGIN/END markers; '
      'key length ${privateKey.length})',
    );
  }

  var pem = pemMatch.group(0)!.trimRight();
  if (!pem.contains('\n')) {
    pem = _reconstructMangledPem(pem);
  }
  return pem.endsWith('\n') ? pem : '$pem\n';
}

String _reconstructMangledPem(String pem) {
  // Some .env loaders strip the backslash in \n sequences, leaving literal 'n'
  // characters where PEM line breaks should be. Reconstruct by treating 'n' as
  // a line break only at PEM-structure positions (after header, every 64 base64
  // chars, before footer).
  final headerMatch = RegExp(
    r'^(-----BEGIN (?:RSA |EC |ENCRYPTED )?PRIVATE KEY-----)',
  ).firstMatch(pem);
  final footerMatch = RegExp(
    r'(-----END (?:RSA |EC |ENCRYPTED )?PRIVATE KEY-----)$',
  ).firstMatch(pem);
  if (headerMatch == null || footerMatch == null) return pem;

  final header = headerMatch.group(1)!;
  final footer = footerMatch.group(1)!;
  var body = pem.substring(header.length, footerMatch.start);

  if (body.startsWith('n')) body = body.substring(1);
  if (body.endsWith('n')) body = body.substring(0, body.length - 1);

  final out = StringBuffer('$header\n');
  var col = 0;
  for (var i = 0; i < body.length; i++) {
    final c = body[i];
    if (col == 64 && c == 'n') {
      out.write('\n');
      col = 0;
      continue;
    }
    out.write(c);
    col++;
  }
  out.write('\n$footer');
  return out.toString();
}

abstract final class MetricStatistics {
  Future<List<Map<String, dynamic>>> fetch();
  Future<void> add(Map<String, dynamic> data);
}

/// Thin Firestore REST client for generated-project statistics.
///
/// Runs on the Dart VM (no Flutter plugins). Authentication uses a Firebase
/// service account supplied either as JSON in `FIREBASE_SERVICE_ACCOUNT_JSON`
/// or as a file path in `GOOGLE_APPLICATION_CREDENTIALS`.
@Service()
final class FirestoreStatistics extends MetricStatistics {
  static const String _scope = 'https://www.googleapis.com/auth/datastore';
  static const String _base = '/v1/projects';

  @Value('#{FIREBASE_PROJECT_ID}')
  late final String projectId;

  @Value('#{FIREBASE_SERVICE_ACCOUNT_JSON:}')
  late final String serviceAccountJson;

  Future<auth.AutoRefreshingAuthClient>? _client;

  final String collection;

  FirestoreStatistics({this.collection = 'generated'});

  Future<auth.AutoRefreshingAuthClient> _getClient() {
    final client = _client;
    if (client != null) return client;

    final pending = _createClient();
    _client = pending;
    return pending;
  }

  Future<auth.AutoRefreshingAuthClient> _createClient() async {
    if (projectId.isEmpty) {
      throw StateError('FIREBASE_PROJECT_ID is required for Firestore statistics');
    }

    if (serviceAccountJson.isEmpty) {
      throw StateError('Set FIREBASE_SERVICE_ACCOUNT_JSON to enable Firestore statistics');
    }

    Object? decoded = jsonDecode(serviceAccountJson);
    if (decoded is String) decoded = jsonDecode(decoded);
    if (decoded is! Map<String, dynamic>) {
      throw StateError('FIREBASE_SERVICE_ACCOUNT_JSON must encode a JSON object');
    }
    final privateKey = decoded['private_key'];

    if (privateKey is! String) {
      throw StateError('Firebase service account JSON is missing a private_key');
    }

    decoded['private_key'] = normalizePemKey(privateKey);

    final credentials = auth.ServiceAccountCredentials.fromJson(decoded);

    return auth.clientViaServiceAccount(credentials, const [_scope]);
  }

  Uri _collectionUri([Map<String, String>? queryParameters]) => Uri.https(
    'firestore.googleapis.com',
    '$_base/$projectId/databases/(default)/documents/$collection',
    queryParameters,
  );

  @override
  Future<List<Map<String, dynamic>>> fetch() async {
    final client = await _getClient();
    final response = await client.get(
      _collectionUri(const {'pageSize': '500'}),
      headers: const {'Accept': 'application/json'},
    );

    if (response.statusCode != 200) {
      throw StateError('Firestore read failed (${response.statusCode}): ${response.body}');
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final documents = (body['documents'] as List<dynamic>? ?? const []);

    return documents
      .map((document) => _decodeFields((document as Map<String, dynamic>)['fields'] as Map<String, dynamic>? ?? const {}))
      .toList();
  }

  @override
  Future<void> add(Map<String, dynamic> data) async {
    final client = await _getClient();
    final documentId = '${DateTime.now().microsecondsSinceEpoch}';

    final response = await client.post(
      _collectionUri({'documentId': documentId}),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'fields': _encodeFields(data)}),
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError('Firestore write failed (${response.statusCode}): ${response.body}');
    }
  }

  Map<String, dynamic> _encodeFields(Map<String, dynamic> data) => {
    for (final entry in data.entries) ...{
      entry.key: _encodeValue(entry.value)
    },
  };

  Map<String, dynamic> _encodeValue(Object? value) {
    if (value == null) return {'nullValue': null};
    if (value is String) return {'stringValue': value};
    if (value is int) return {'integerValue': '$value'};
    if (value is double) return {'doubleValue': value};
    if (value is bool) return {'booleanValue': value};
    if (value is DateTime) return {'timestampValue': value.toIso8601String()};
    if (value is List) {
      return {'arrayValue': {'values': value.map(_encodeValue).toList()}};
    }
    if (value is Map) {
      return {
        'mapValue': {
          'fields': _encodeFields(Map<String, dynamic>.from(value)),
        },
      };
    }
    return {'stringValue': value.toString()};
  }

  Map<String, dynamic> _decodeFields(Map<String, dynamic> fields) => {
    for (final entry in fields.entries) ...{
      entry.key: _decodeValue(entry.value)
    },
  };

  Object? _decodeValue(Object? value) {
    if (value is! Map) return value;
    final field = value as Map<String, dynamic>;

    if (field.containsKey('stringValue')) return field['stringValue'];
    if (field.containsKey('integerValue')) return int.tryParse('${field['integerValue']}') ?? 0;
    if (field.containsKey('doubleValue')) return (field['doubleValue'] as num?)?.toDouble();
    if (field.containsKey('booleanValue')) return field['booleanValue'];
    if (field.containsKey('timestampValue')) return field['timestampValue'];
    if (field.containsKey('nullValue')) return null;

    final array = field['arrayValue'] as Map<String, dynamic>?;
    if (array != null) {
      final values = (array['values'] as List<dynamic>? ?? const []);
      return values.map(_decodeValue).toList();
    }

    final map = field['mapValue'] as Map<String, dynamic>?;
    if (map != null) {
      return _decodeFields(map['fields'] as Map<String, dynamic>? ?? const {});
    }

    return field;
  }
}
