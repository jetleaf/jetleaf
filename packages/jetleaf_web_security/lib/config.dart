/// ⚙️ **Jetleaf Web Security Configuration**
///
/// The lambda DSL for describing web security, the configurers that turn it
/// into filters, the policy objects it reads, and the auto-configuration that
/// supplies overridable web defaults. Generic defaults such as the trust
/// resolver, password encoder, role hierarchy, event publisher and ACL Pods
/// live in `package:jetleaf_security/config.dart`.
///
/// - [HttpSecurity] collects settings through fluent callbacks.
/// - [SecurityFilterChainBuilder] assembles them into an ordered chain.
/// - [CorsConfiguration], [CsrfConfiguration] and [SessionCreationPolicy] are
///   immutable policy values.
/// - [WebSecurityAutoConfiguration] registers the default context repository,
///   filter chain, proxy, entry point, denial handler and exception resolver.
library;

export './src/config/web_security_auto_configuration.dart';
export './src/config/configurers/anonymous_configurer.dart';
export './src/config/configurers/authentication_configurer_orders.dart';
export './src/config/configurers/form_login_configurer.dart';
export './src/config/configurers/http_basic_configurer.dart';
export './src/config/configurers/logout_configurer.dart';
export './src/config/configurers/oauth2_login_configurer.dart';
export './src/config/configurers/remember_me_configurer.dart';
export './src/config/configurers/request_cache_configurer.dart';
export './src/config/core/http_security.dart';
export './src/config/core/object_post_processor.dart';
export './src/config/core/security_configurer.dart';
export './src/config/core/security_filter_chain_builder.dart';
export './src/config/core/shared_objects.dart';
export './src/config/core/typedefs.dart';
export './src/config/policies/cors_configuration.dart';
export './src/config/policies/csrf_configuration.dart';
export './src/config/policies/session_creation_policy.dart';
export './src/config/policies/session_management_filter.dart';
