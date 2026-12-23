/// ⚙️ **Jetleaf Security Configuration & Auto-Configuration**
///
/// This library provides the lambda DSL used to describe web security and the
/// auto-configuration that supplies overridable defaults. [HttpSecurity]
/// collects settings through fluent callbacks and produces a security filter
/// chain; the builder turns CORS, CSRF, rate limiting, session, authentication
/// and authorization settings into concrete filters.
///
/// ---
///
/// ## 📦 Exports Categorization
///
/// ### 🧩 The lambda DSL
/// - [HttpSecurity] — entry point for configuring and building a security chain.
/// - [SecurityFilterChainBuilder] — assembles configured components into an ordered chain.
/// - [AuthorizeHttpRequestsConfigurer] — registry mapping request patterns to authorization managers.
/// - [AuthorizedUrl] — terminal builder choosing the policy for matched patterns.
/// - [CsrfConfigurer] — fluent CSRF settings.
/// - [CorsConfigurer] — fluent CORS settings.
/// - [ExceptionHandlingConfigurer] — authentication entry point and denial handler settings.
///
/// ### 📋 Configuration values
/// - [CorsConfiguration] — immutable cross-origin policy.
/// - [CsrfConfiguration] — immutable CSRF policy, with a disabled preset.
/// - [SessionCreationPolicy] — how sessions are created and used.
/// - [SessionManagementConfigurer] — sets the session policy inside the DSL.
///
/// ### 🚀 Auto-configuration
/// - [SecurityAutoConfiguration] — default web security Pods guarded by pod conditions.
/// - [MethodSecurityAutoConfiguration] — method interceptor Pods for annotation-driven checks.
///
/// ---
///
/// ## 🎯 Usage Example
///
/// ```dart
/// import 'package:jetleaf_security/config.dart';
///
/// final chain = HttpSecurity()
///   ..securityMatcher(PathPatternMatcher('/api/**'))
///   ..csrf((csrf) => csrf.disable())
///   ..cors((cors) => cors.configuration(const CorsConfiguration(
///         allowedOrigins: ['https://app.example.com'],
///       )))
///   ..rateLimit(const RateLimitConfig(capacity: 100, refillTokens: 100))
///   ..sessionManagement((session) {
///     session.sessionCreationPolicy(SessionCreationPolicy.stateless);
///   })
///   ..authorizeHttpRequests((auth) {
///     auth.requestMatchers(['/api/auth/**']).permitAll();
///     auth.requestMatcher('/api/admin/**').hasRole('ADMIN');
///     auth.anyRequest().authenticated();
///   })
///   ..build();
/// ```
library;

export './src/config/configurers/anonymous_configurer.dart';
export './src/config/policies/cors_configuration.dart';
export './src/config/policies/csrf_configuration.dart';
export './src/config/configurers/form_login_configurer.dart';
export './src/config/configurers/http_basic_configurer.dart';
export './src/config/core/http_security.dart';
export './src/config/configurers/logout_configurer.dart';
export './src/config/configurers/remember_me_configurer.dart';
export './src/config/configurers/request_cache_configurer.dart';
export './src/config/auto/method_security_auto_configuration.dart';
export './src/config/auto/method_security_enablement_post_processor.dart';
export './src/config/core/object_post_processor.dart';
export './src/config/auto/security_auto_configuration.dart';
export './src/config/core/security_configurer.dart';
export './src/config/core/security_filter_chain_builder.dart';
export './src/config/auto/security_pod_override_post_processor.dart';
export './src/config/policies/session_creation_policy.dart';
export './src/config/policies/session_management_filter.dart';
export './src/config/core/shared_objects.dart';
export './src/config/core/typedefs.dart';