/// 🛡️ **Jetleaf Web Security**
///
/// Web security for Jetleaf applications: the ordered filter chain that runs
/// before a request reaches a controller, the HTTP security DSL that builds it,
/// and the request-bound authentication, authorization and session pieces.
///
/// This package depends on `jetleaf_web` for the HTTP request/response model
/// and on `jetleaf_security` for the identity, authorization, JWT, OAuth2 and
/// password-hashing contracts. It never re-exports the generic security layer;
/// import both when you need both.
///
/// ---
///
/// ## 📦 Subsystems
///
/// ### 🚿 Filters
/// [SecurityFilter], [SecurityFilterChain] and [FilterChainProxy] run the
/// ordered filters: CORS, CSRF, headers, rate limiting, exception translation,
/// context binding, authentication, anonymous principals and final
/// authorization.
///
/// ### ⚙️ Configuration
/// [HttpSecurity] describes a chain; the configurers translate each section
/// into filters; [WebSecurityAutoConfiguration] supplies overridable defaults.
///
/// ### 🧭 Request-bound layers
/// [RequestAuthorizationContext], the session context repositories and the
/// remember-me/session strategies bridge HTTP requests to the generic security
/// contracts.
///
/// ---
///
/// ## 🎯 Usage Example
///
/// ```dart
/// import 'package:jetleaf_web_security/jetleaf_web_security.dart';
///
/// @EnableWebSecurity()
/// class WebSecurityConfiguration {
///   @Pod()
///   SecurityFilterChain apiChain() => HttpSecurity()
///     ..securityMatcher(PathPatternMatcher('/api/**'))
///     ..csrf((csrf) => csrf.disable())
///     ..authorizeHttpRequests((auth) {
///       auth.requestMatchers(['/api/auth/**']).permitAll();
///       auth.anyRequest().authenticated();
///     })
///     ..build();
/// }
/// ```
library;

export './annotation.dart';
export './authentication.dart';
export './authorization.dart';
export './config.dart';
export './core.dart';
export './filter.dart';
