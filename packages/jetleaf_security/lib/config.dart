/// ⚙️ **Jetleaf Security Auto-Configuration**
///
/// This library exposes the auto-configuration and post-processors that supply
/// overridable security defaults. [SecurityAutoConfiguration] registers the
/// generic Pods (trust resolver, password encoder, role hierarchy, event
/// publisher and ACL storage), [MethodSecurityAutoConfiguration] registers the
/// method interceptors, and [SecurityPodOverridePostProcessor] removes defaults
/// an application replaces. The web security DSL, its configurers and the web
/// Pods live in the web security package.
///
/// ---
///
/// ## 📦 Exports Categorization
///
/// ### 🚀 Auto-configuration
/// - [SecurityAutoConfiguration] — generic security Pods guarded by pod conditions.
/// - [MethodSecurityAutoConfiguration] — method interceptor Pods for annotation-driven checks.
/// - [MethodSecurityEnablementPostProcessor] — enables method security only when annotated.
///
/// ### 🔧 Override support
/// - [SecurityPodOverridePostProcessor] and [PodOverride] — drop a framework default when the application provides the same contract.
///
/// ---
///
/// ## 🎯 Usage Example
///
/// ```dart
/// import 'package:jetleaf_security/config.dart';
///
/// @Configuration()
/// class ApplicationSecurity {
///   @Pod()
///   PasswordEncoder passwordEncoder() => BCryptPasswordEncoder();
/// }
/// ```
library;

export './src/config/auto/method_security_auto_configuration.dart';
export './src/config/auto/method_security_enablement_post_processor.dart';
export './src/config/auto/security_auto_configuration.dart';
export './src/config/auto/security_pod_override_post_processor.dart';
