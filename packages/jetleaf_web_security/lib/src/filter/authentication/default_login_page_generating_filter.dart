import 'package:jetleaf_web/jetleaf_web.dart';
import 'package:jetleaf_security/core.dart';

import './authentication_filter_orders.dart';
import '../chain/security_filter.dart';

/// Renders a login page when the application has no view of its own.
///
/// The page is the framework resource [LOGIN_TEMPLATE_PATH], rendered through
/// JTL with a [PageView] carrying the configured form attributes. It exists so
/// a chain with form login enabled is usable without an application template;
/// an application that wants its own page sets a custom login page URL on the
/// form login configurer and this filter is not installed.
///
/// ### Contract and invariants
/// - Only `GET` requests for [loginPage] are handled.
/// - An already authenticated request is passed through, so a logged-in user
///   visiting `/login` is not shown the form again.
/// - The response is `text/html` and the filter terminates the chain for the
///   page it renders.
/// - Values echoed into the page (`loginProcessingUrl`, the field names) are
///   HTML-escaped by JTL variable rendering.
/// - The error notice takes precedence over the signed-out notice when both
///   query parameters are present.
///
/// ### Example
/// ```dart
/// final filter = DefaultLoginPageGeneratingFilter(
///   jtl: JtlFactory(),
///   template: JtlTemplate.create(),
///   loginPage: '/signin',
/// );
/// ```
///
/// ### See also
/// - `UsernamePasswordAuthenticationFilter`
class DefaultLoginPageGeneratingFilter extends SecurityFilter {
  /// Framework resource path of the login template.
  static const String LOGIN_TEMPLATE_PATH = 'jetleaf_web_security/resources/security/login.html';

  /// The JTL engine used to render the login template.
  final Jtl _jtl;

  /// Prototype used to create the per-request login [Template].
  final Template _template;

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
  ///
  /// ### Parameters
  /// - [jtl]: the template engine rendering the login page. Defaults to a
  ///   [JtlFactory] with the framework asset resolution.
  /// - [template]: prototype used to bind the login template path and its
  ///   attributes for each render. Defaults to [JtlTemplate.create].
  DefaultLoginPageGeneratingFilter({
    Jtl? jtl,
    Template? template,
    this.loginPage = '/login',
    this.loginProcessingUrl = '/login',
    this.usernameParameter = 'username',
    this.passwordParameter = 'password',
    this.includeRememberMe = false,
    this.rememberMeParameter = 'remember-me',
    this.formLoginEnabled = true,
  })  : _jtl = jtl ?? JtlFactory(),
        _template = template ?? JtlTemplate.create();

  @override
  int get order => AuthenticationFilterOrders.LOGIN_PAGE;

  @override
  Future<void> doFilter(ServerHttpRequest request, ServerHttpResponse response, FilterChain chain) async {
    final authentication = SecurityContextHolder.obtainContext().authentication;
    final alreadyAuthenticated = authentication != null && authentication.isAuthenticated();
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
  ///
  /// ### Throws
  /// [ViewResolutionException] when the framework login template cannot be
  /// resolved by the engine's asset builder.
  String render(ServerHttpRequest request) {
    final error = request.getParameter('error') != null;
    final loggedOut = request.getParameter('logout') != null;
    final pageView = PageView(LOGIN_TEMPLATE_PATH, HttpStatus.OK)
      ..addAttribute('loginProcessingUrl', loginProcessingUrl)
      ..addAttribute('usernameParameter', usernameParameter)
      ..addAttribute('passwordParameter', passwordParameter)
      ..addAttribute('includeRememberMe', includeRememberMe)
      ..addAttribute('rememberMeParameter', rememberMeParameter)
      ..addAttribute('error', error)
      ..addAttribute('loggedOut', loggedOut && !error);

    final asset = _jtl.getAssetBuilder().build(pageView.getPath());
    if (!asset.exists()) {
      throw ViewResolutionException(
        'No view template found for "${pageView.getPath()}". '
        'Ensure that the template file exists and is accessible.',
      );
    }

    final template = _template.create(pageView.getPath(), pageView.getAttributes());
    // The JTL cache is keyed by template location only, so a cached render
    // would freeze the error/logout state of the first request. Evict this
    // template's entry so each request renders with its own attributes.
    _jtl.getCache().remove(pageView.getPath());
    final result = _jtl.render(template, asset);
    return result.getRenderedContent();
  }
}
