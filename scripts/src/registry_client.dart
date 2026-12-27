import 'dart:convert';
import 'dart:io';

import 'package:jetleaf_core/jetleaf_core.dart';
import 'package:meta/meta.dart';

/// What pub.dev currently knows about one package.
///
/// [versions] is every version the registry has accepted, in the order the
/// registry returned them. [contains] answers the only question the publisher
/// asks: has this exact pubspec version already been uploaded?
@internal
class PackagePublication with EqualsAndHashCode {
  /// The package name reported by the registry.
  final String packageName;

  /// Every published version, oldest to newest as returned by pub.dev.
  final List<String> versions;

  /// Creates a registry snapshot.
  const PackagePublication({required this.packageName, required this.versions});

  /// The most recently published version, or `null` when the package has no
  /// published versions.
  String? get latestVersion => versions.isEmpty ? null : versions.last;

  /// Whether [version] is already on pub.dev.
  bool contains(String version) => versions.contains(version);

  /// Builds a publication from the JSON body of
  /// `https://pub.dev/api/packages/<name>`.
  ///
  /// ### Throws
  /// - [IllegalStateException] when [body] is not a JSON object with a
  ///   `versions` list of objects carrying a `version` string.
  factory PackagePublication.fromJson(String packageName, Object? body) {
    final Map<String, dynamic> json;
    try {
      final decoded = body is String ? jsonDecode(body) : body;
      if (decoded is! Map<String, dynamic>) {
        throw IllegalStateException('Unexpected pub.dev response for $packageName: expected a JSON object.');
      }
      json = decoded;
    } on FormatException catch (error) {
      throw IllegalStateException(
        'Could not decode the pub.dev response for $packageName.',
        cause: error,
      );
    }

    final rawVersions = json['versions'];
    if (rawVersions is! List) {
      throw IllegalStateException('Unexpected pub.dev response for $packageName: missing "versions".');
    }

    final versions = <String>[];
    for (final entry in rawVersions) {
      if (entry is Map && entry['version'] is String) {
        versions.add(entry['version'] as String);
      }
    }

    final name = json['name'];
    return PackagePublication(
      packageName: name is String ? name : packageName,
      versions: List.unmodifiable(versions),
    );
  }

  @override
  List<Object?> equalizedProperties() => [packageName, versions];
}

/// Looks up what pub.dev has published for a package.
@internal
abstract interface class RegistryClient {
  /// Returns the current publication for [packageName], or `null` when pub.dev
  /// has never seen the package (HTTP 404).
  ///
  /// ### Throws
  /// - [IllegalStateException] when the registry cannot be reached or answers
  ///   with an unexpected status.
  Future<PackagePublication?> lookup(String packageName);
}

/// A [RegistryClient] that talks to the public pub.dev JSON API.
///
/// ### Notes
/// - The HTTP client is created per lookup and always closed.
/// - A 404 is a normal answer: the package is not published yet.
@internal
class PubDevRegistryClient implements RegistryClient {
  /// The pub.dev origin used when none is supplied.
  static final Uri defaultOrigin = Uri.parse('https://pub.dev');

  /// Origin used to build the API URL.
  final Uri origin;

  final HttpClient Function() _clientFactory;

  /// Creates a client.
  ///
  /// [clientFactory] exists for tests; production code uses [HttpClient].
  PubDevRegistryClient({Uri? origin, HttpClient Function()? clientFactory})
    : origin = origin ?? defaultOrigin,
      _clientFactory = clientFactory ?? (() => HttpClient());

  @override
  Future<PackagePublication?> lookup(String packageName) async {
    final uri = origin.resolve('/api/packages/$packageName');
    final client = _clientFactory();
    try {
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();

      if (response.statusCode == HttpStatus.notFound) return null;
      if (response.statusCode != HttpStatus.ok) {
        throw IllegalStateException('pub.dev answered HTTP ${response.statusCode} for $packageName.');
      }

      return PackagePublication.fromJson(packageName, body);
    } on SocketException catch (error) {
      throw IllegalStateException(
        'Could not reach pub.dev to check $packageName.',
        cause: error,
      );
    } on HttpException catch (error) {
      throw IllegalStateException(
        'pub.dev request for $packageName failed.',
        cause: error,
      );
    } finally {
      client.close(force: true);
    }
  }
}
