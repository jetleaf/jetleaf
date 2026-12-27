import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/shared/exceptions.dart';
import '../../core/identity/simple_granted_authority.dart';
import '../core/oauth2_authentication_token.dart';
import '../core/oauth2_user.dart';

/// {@template github_user_info_validator}
/// Contract for provider-side checks over a GitHub user-info response before
/// its body is turned into an authenticated principal.
///
/// The user-info endpoint answers with the profile of whoever owns the access
/// token, so a `200` alone proves neither which scopes the token holds nor
/// which application it was issued to. Implementations inspect the response
/// headers (and, if they need it, the body) and throw an
/// [AuthenticationException] when the token is not acceptable.
///
/// ### See also
/// - [GitHubScopeValidator] — the built-in scope check.
/// - [GitHubOAuth2Provider] — the caller.
/// {@endtemplate}
abstract interface class GitHubUserInfoValidator {
  /// {@template github_user_info_validator.validate}
  /// Validates [response] from the user-info endpoint.
  ///
  /// ### Parameters
  /// - [response] — the already-received HTTP response.
  ///
  /// ### Throws
  /// [AuthenticationException] when the token lacks a required property.
  /// {@endtemplate}
  void validate(http.Response response);
}

/// {@template github_scope_validator}
/// [GitHubUserInfoValidator] that requires every scope in [requiredScopes] to
/// be present in the `X-OAuth-Scopes` response header.
///
/// GitHub reports the scopes granted to an OAuth app token as a
/// comma-separated header. An empty [requiredScopes] disables the check, and a
/// missing header is treated as an empty grant so a token with no scopes can
/// never satisfy a non-empty requirement.
///
/// ### See also
/// - [GitHubUserInfoValidator] — the contract.
/// {@endtemplate}
final class GitHubScopeValidator implements GitHubUserInfoValidator {
  /// Scopes the token must hold.
  final Set<String> requiredScopes;

  /// {@macro github_scope_validator}
  ///
  /// ### Parameters
  /// - [requiredScopes] — scopes that must all be granted.
  const GitHubScopeValidator(this.requiredScopes);

  @override
  void validate(http.Response response) {
    if (requiredScopes.isEmpty) return;

    final header = response.headers['x-oauth-scopes'];
    final granted = header == null
        ? const <String>{}
        : header
            .split(',')
            .map((scope) => scope.trim())
            .where((scope) => scope.isNotEmpty)
            .toSet();

    final missing = requiredScopes.difference(granted);
    if (missing.isNotEmpty) {
      throw BadCredentialsException(
        'GitHub access token is missing required scopes',
      );
    }
  }
}

/// {@template github_oauth2_provider}
/// OAuth2 user-info provider for GitHub (`https://api.github.com/user`).
///
/// Unlike the OIDC providers, this verifier exchanges an already-obtained
/// access token for a user profile; it does not verify a signed identity token.
/// The token is sent only to [userInfoUri] as a bearer credential, every
/// non-200 response or malformed payload is reported as a
/// [BadCredentialsException], and [userInfoValidator] runs before the body is
/// trusted.
///
/// - **Token scope:** pass [requiredScopes] to require scopes from the
///   `X-OAuth-Scopes` header; a `200` response is not accepted on its own.
/// - **Email verification:** the GitHub user endpoint does not expose a
///   verified-email claim, so [OAuth2User.emailVerified] is always `false`.
/// - **Fail-closed:** an empty access token is rejected before any request is
///   made, a non-string `email` is rejected instead of leaking a cast error,
///   and an unusable response never yields an authenticated token.
///
/// ### See also
/// - [OAuth2AuthenticationToken] — the authentication object produced here.
/// - [GitHubUserInfoValidator] — the extension seam for app-identity checks.
///
/// ### Example
/// ```dart
/// final provider = GitHubOAuth2Provider(requiredScopes: {'read:user'});
/// final authentication = await provider.authenticateAccessToken(accessToken);
/// ```
/// {@endtemplate}
class GitHubOAuth2Provider {
  /// GitHub's user API endpoint.
  static final Uri DEFAULT_USER_INFO_URI = Uri.parse('https://api.github.com/user');

  final Uri userInfoUri;
  final http.Client _httpClient;
  final GitHubUserInfoValidator _userInfoValidator;

  /// {@macro github_oauth2_provider}
  ///
  /// ### Parameters
  /// - [userInfoUri] — user-info endpoint; defaults to [DEFAULT_USER_INFO_URI].
  /// - [httpClient] — optional client for injecting test transport.
  /// - [requiredScopes] — scopes the token must hold when [userInfoValidator]
  ///   is not supplied.
  /// - [userInfoValidator] — optional validator replacing the default
  ///   [GitHubScopeValidator]; use it to add an app-identity check.
  GitHubOAuth2Provider({
    Uri? userInfoUri,
    http.Client? httpClient,
    Set<String> requiredScopes = const {},
    GitHubUserInfoValidator? userInfoValidator,
  })  : userInfoUri = userInfoUri ?? DEFAULT_USER_INFO_URI,
        _httpClient = httpClient ?? http.Client(),
        _userInfoValidator =
            userInfoValidator ?? GitHubScopeValidator(requiredScopes);

  /// Fetches the GitHub user profile and builds an authenticated principal.
  ///
  /// The access token is attached as a bearer header to [userInfoUri]. The
  /// response must be a JSON object with HTTP 200 and must pass
  /// [GitHubUserInfoValidator]; `id` supplies the user id, `login` (or `name`,
  /// or the id) supplies the display name, and a string `email` is optional.
  /// The resulting user is granted `ROLE_USER`.
  ///
  /// ### Parameters
  /// - [accessToken] — the OAuth2 access token; must not be empty.
  /// - [details] — optional request context.
  ///
  /// ### Returns
  /// An authenticated [OAuth2AuthenticationToken] for provider `'github'`,
  /// carrying [accessToken] as its credential.
  ///
  /// ### Throws
  /// [BadCredentialsException] for an empty token, a failed request, a scope
  /// failure, or an invalid response body.
  Future<OAuth2AuthenticationToken> authenticateAccessToken(String accessToken, {
    Object? details,
  }) async {
    if (accessToken.isEmpty) {
      throw BadCredentialsException('GitHub access token must not be empty');
    }

    final response = await _httpClient.get(
      userInfoUri,
      headers: {
        'Authorization': 'Bearer $accessToken',
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'jetleaf-security',
      },
    );

    if (response.statusCode != 200) {
      throw BadCredentialsException('GitHub userinfo request failed with status ${response.statusCode}');
    }

    _userInfoValidator.validate(response);

    final Object? data;
    try {
      data = jsonDecode(response.body);
    } on FormatException catch (error) {
      throw BadCredentialsException('Invalid GitHub userinfo response', error);
    }
    if (data is! Map<String, dynamic>) {
      throw BadCredentialsException('Invalid GitHub userinfo response');
    }

    final id = (data['id'] ?? '').toString();
    final login = (data['login'] ?? data['name'] ?? id).toString();
    final rawEmail = data['email'];
    if (rawEmail != null && rawEmail is! String) {
      throw BadCredentialsException('Invalid GitHub userinfo response');
    }

    final user = OAuth2User(
      id: id,
      name: login,
      email: rawEmail is String ? rawEmail : null,
      // GitHub does not expose a verified-email claim here; never assert one.
      emailVerified: false,
      attributes: data,
      authorities: {SimpleGrantedAuthority('ROLE_USER')},
    );

    return OAuth2AuthenticationToken(
      user: user,
      authorizedClientRegistrationId: 'github',
      accessToken: accessToken,
      details: details,
    );
  }
}
