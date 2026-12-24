import 'package:jetleaf_core/lang.dart';
import 'package:meta/meta_meta.dart';

/// {@template enable_web_security}
/// Marks a configuration class as the entry point for web security setup.
///
/// Applying this annotation opts a configuration class into the web security
/// filter chain and method-level security configuration. The container reads
/// the marker during startup and installs the corresponding infrastructure.
///
/// - Targets classes only.
/// - [debug] enables verbose filter-chain diagnostics.
/// - Equality is based on the [debug] flag.
///
/// ### Example
/// ```dart
/// @EnableWebSecurity(debug: true)
/// class SecurityConfig {
///   // security Pods and filter configuration
/// }
/// ```
///
/// ### See also
/// - `EnableMethodSecurity` in `jetleaf_security` — opt in to method-level authorization.
/// {@endtemplate}
@Target({TargetKind.classType})
final class EnableWebSecurity extends ReflectableAnnotation with EqualsAndHashCode {
  /// Enables verbose security filter debugging when `true`.
  final bool debug;

  /// {@macro enable_web_security}
  const EnableWebSecurity({this.debug = false});

  @override
  Type get annotationType => EnableWebSecurity;

  @override
  List<Object?> equalizedProperties() => [runtimeType, debug];
}
