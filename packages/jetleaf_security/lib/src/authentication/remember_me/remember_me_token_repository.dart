import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode;

/// One persistent remember-me token record.
///
/// A persistent token is split in two: an opaque [series] that identifies the
/// record and a [tokenValue] that is rotated on every successful auto-login.
/// Storing them separately means a stolen cookie can be used once at most, and
/// the rotated value no longer matches the stolen one.
///
/// ### Contract and invariants
/// - [series] is stable for the lifetime of the record.
/// - [tokenValue] changes on every use.
/// - [date] is the last time the record was issued or rotated.
/// - Equality includes every field, so a rotated record is a different value.
///
/// ### Example
/// ```dart
/// final token = RememberMeToken(
///   username: 'alice',
///   series: 'series',
///   tokenValue: 'secret',
///   date: DateTime.now(),
/// );
/// ```
///
/// ### See also
/// - [PersistentTokenRepository]
/// - `PersistentTokenBasedRememberMeServices`
class RememberMeToken with EqualsAndHashCode {
  /// User the record belongs to.
  final String username;

  /// Stable identifier stored in the cookie.
  final String series;

  /// Rotating secret stored in the cookie.
  final String tokenValue;

  /// When the record was created or last rotated.
  final DateTime date;

  /// Creates a token record.
  ///
  /// ### Parameters
  /// - [username]: the owner.
  /// - [series]: the stable series identifier.
  /// - [tokenValue]: the current rotating secret.
  /// - [date]: the issue or rotation time.
  RememberMeToken({
    required this.username,
    required this.series,
    required this.tokenValue,
    required this.date,
  });

  @override
  List<Object?> equalizedProperties() => [runtimeType, username, series, tokenValue, date];
}

/// Storage for [RememberMeToken] records.
///
/// The contract is deliberately small so an application can back it with a
/// database table, a cache or a test double without depending on the remember-me
/// filters. Rotating a token is two steps: read the record, then [updateToken]
/// with a new value.
///
/// ### Contract
/// - [createNewToken] inserts a record; creating a duplicate series replaces it.
/// - [updateToken] rotates the secret of an existing series and stamps the new
///   time; an unknown series is ignored.
/// - [obtainTokenForSeries] returns `null` for an unknown series.
/// - [removeUserTokens] deletes every record of a user, for example on logout or
///   password change.
/// - Implementations must be safe for concurrent requests, or document their
///   transaction boundaries.
///
/// ### Example
/// ```dart
/// final repository = InMemoryTokenRepositoryImpl();
/// await repository.createNewToken(token);
/// final stored = await repository.obtainTokenForSeries(token.series);
/// ```
///
/// ### See also
/// - [InMemoryTokenRepositoryImpl]
/// - [RememberMeToken]
abstract interface class PersistentTokenRepository {
  /// Stores a new token record.
  ///
  /// ### Parameters
  /// - [token]: the record to insert.
  ///
  /// ### Returns
  /// A future completing when the record is stored.
  Future<void> createNewToken(RememberMeToken token);

  /// Replaces the secret and timestamp of [series].
  ///
  /// ### Parameters
  /// - [series]: the record to rotate.
  /// - [tokenValue]: the new secret.
  /// - [lastUsed]: the rotation time.
  ///
  /// ### Returns
  /// A future completing when the record is updated.
  Future<void> updateToken(String series, String tokenValue, DateTime lastUsed);

  /// Returns the record for [seriesId], or `null`.
  ///
  /// ### Parameters
  /// - [seriesId]: the stable series identifier.
  ///
  /// ### Returns
  /// The stored token, or `null` when absent.
  Future<RememberMeToken?> obtainTokenForSeries(String seriesId);

  /// Deletes every record belonging to [username].
  ///
  /// ### Parameters
  /// - [username]: the owner whose tokens are removed.
  ///
  /// ### Returns
  /// A future completing when the records are gone.
  Future<void> removeUserTokens(String username);
}

/// In-memory [PersistentTokenRepository].
///
/// It keeps records in a map keyed by series, which makes it suitable for tests
/// and single-process applications. Entries are lost when the process exits, so
/// users are logged out after a restart.
///
/// ### Contract and invariants
/// - Records are keyed by [RememberMeToken.series]; a later insert for the same
///   series replaces the earlier one.
/// - [removeUserTokens] removes every series owned by the user.
/// - The map is not synchronized across isolates.
///
/// ### Example
/// ```dart
/// final repository = InMemoryTokenRepositoryImpl();
/// await repository.createNewToken(token);
/// ```
///
/// ### See also
/// - [PersistentTokenRepository]
final class InMemoryTokenRepositoryImpl implements PersistentTokenRepository {
  /// Stored records keyed by series.
  final Map<String, RememberMeToken> _tokens = {};

  /// Creates an empty repository.
  InMemoryTokenRepositoryImpl();

  @override
  Future<void> createNewToken(RememberMeToken token) async {
    _tokens[token.series] = token;
  }

  @override
  Future<void> updateToken(String series, String tokenValue, DateTime lastUsed) async {
    final existing = _tokens[series];
    if (existing == null) return;
    _tokens[series] = RememberMeToken(
      username: existing.username,
      series: series,
      tokenValue: tokenValue,
      date: lastUsed,
    );
  }

  @override
  Future<RememberMeToken?> obtainTokenForSeries(String seriesId) async => _tokens[seriesId];

  @override
  Future<void> removeUserTokens(String username) async {
    _tokens.removeWhere((_, token) => token.username == username);
  }
}
