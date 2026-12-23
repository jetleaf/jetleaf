import 'package:jetleaf_web/jetleaf_web.dart';

import '../../core/identity/security_context_holder.dart';
import './authentication_filter_orders.dart';
import '../chain/security_filter.dart';

/// Renders a minimal login page when the application has no view of its own.
///
/// The generated page is a plain HTML form posting to [loginProcessingUrl] with
/// the configured username and password field names. It exists so a chain with
/// form login enabled is usable without a template engine; an application that
/// wants its own page sets a custom login page URL on the form login
/// configurer and this filter is not installed.
///
/// ### Contract and invariants
/// - Only `GET` requests for [loginPage] are handled.
/// - An already authenticated request is passed through, so a logged-in user
///   visiting `/login` is not shown the form again.
/// - The response is `text/html` and the filter terminates the chain for the
///   page it renders.
/// - Query values echoed into the page (`error`, `logout`) are HTML-escaped.
///
/// ### Example
/// ```dart
/// final filter = DefaultLoginPageGeneratingFilter(loginPage: '/signin');
/// ```
///
/// ### See also
/// - `UsernamePasswordAuthenticationFilter`
class DefaultLoginPageGeneratingFilter extends SecurityFilter {
  /// Path that renders the page.
  final String loginPage;

  /// Form action.
  final String loginProcessingUrl;

  /// Username field name.
  final String usernameParameter;

  /// Password field name.
  final String passwordParameter;

  /// Whether a remember-me checkbox is rendered.
  final bool includeRememberMe;

  /// Remember-me field name.
  final String rememberMeParameter;

  /// Whether form login is enabled at all.
  final bool formLoginEnabled;

  /// {@macro default_login_page_generating_filter}
  DefaultLoginPageGeneratingFilter({
    this.loginPage = '/login',
    this.loginProcessingUrl = '/login',
    this.usernameParameter = 'username',
    this.passwordParameter = 'password',
    this.includeRememberMe = false,
    this.rememberMeParameter = 'remember-me',
    this.formLoginEnabled = true,
  });

  @override
  int get order => AuthenticationFilterOrders.loginPage;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    final authentication = SecurityContextHolder.getContext().authentication;
    final alreadyAuthenticated = authentication != null && authentication.isAuthenticated;
    final isLoginPage = request.getMethod() == HttpMethod.GET && request.getRequestURI().path == loginPage;

    if (!formLoginEnabled || !isLoginPage || alreadyAuthenticated) {
      await chain.next(request, response);
      return;
    }

    response.setStatus(HttpStatus.OK);
    response.getHeaders().setContentType(MediaType.TEXT_HTML);
    final output = response.getBody();
    await output.writeString(render(request));
    await output.close();
  }

  /// Builds the HTML document for [request].
  ///
  /// ### Parameters
  /// - [request]: read for the `error` and `logout` query parameters.
  ///
  /// ### Returns
  /// A complete HTML document.
  String render(ServerHttpRequest request) {
    final error = request.getParameter('error') != null;
    final loggedOut = request.getParameter('logout') != null;
    final rememberMe = includeRememberMe
        ? '<label><input type="checkbox" name="${_escape(rememberMeParameter)}" value="true"> Remember me</label>'
        : '';
    final message = error
        ? '<p role="alert">Invalid credentials.</p>'
        : loggedOut
            ? '<p role="status">You have been signed out.</p>'
            : '';

    return '<!doctype html>'
        '<html lang="en"><head><meta charset="utf-8"><title>Sign in</title></head>'
        '<body><main><h1>Sign in</h1>$message'
        '<form method="post" action="${_escape(loginProcessingUrl)}">'
        '<label>Username <input name="${_escape(usernameParameter)}" autocomplete="username" required></label>'
        '<label>Password <input type="password" name="${_escape(passwordParameter)}" autocomplete="current-password" required></label>'
        '$rememberMe'
        '<button type="submit">Sign in</button>'
        '</form></main></body></html>';
  }

  /// Escapes text for safe inclusion in HTML.
  ///
  /// ### Parameters
  /// - [value]: untrusted text.
  ///
  /// ### Returns
  /// The text with `&`, `<`, `>`, `"` and `'` replaced by entities.
  String _escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}
