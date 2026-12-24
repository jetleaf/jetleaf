import './shared_objects.dart';

/// {@template security_builder}
/// Contract for an object that assembles a finished security artifact from
/// configuration accumulated by [SecurityConfigurer]s.
///
/// ### Type parameters
/// | Name | Meaning |
/// | --- | --- |
/// | `O` | The artifact produced by [build], for example a security filter chain. |
///
/// ### See also
/// - [SecurityConfigurer] - the unit of configuration applied before a build.
/// {@endtemplate}
abstract interface class SecurityBuilder<O> {
  /// Runs the configured phases and returns the finished artifact.
  ///
  /// ### Returns
  /// A new artifact reflecting the current configuration.
  O build();
}

/// {@template security_configurer}
/// A unit of security configuration with a two-phase lifecycle.
///
/// A configurer first receives the shared collaborators in [init], then the
/// object under construction in [configure]. Splitting the phases lets one
/// configurer publish a collaborator that a later configurer consumes, and
/// lets every configurer read the same [SharedObjects] before any of them
/// mutates the object being built.
///
/// Configurers are registered on `HttpSecurity` (or on a
/// `SecurityFilterChainBuilder` directly) and run in ascending [obtainOrder].
/// Applications add their own through the registry, and replace a built-in one
/// by registering a configurer with the same order.
///
/// ### Contract and invariants
/// - [init] runs for every configurer before the first [configure] call.
/// - [configure] may run more than once when the same builder is built again;
///   implementations must keep it idempotent.
/// - A configurer must not depend on another configurer's [configure] side
///   effects during [init]; publish and consume through [SharedObjects].
///
/// ### Type parameters
/// | Name | Meaning |
/// | --- | --- |
/// | `O` | The object configured, usually the mutable security builder. |
///
/// ### Example
/// ```dart
/// final class RequestIdConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
///   const RequestIdConfigurer();
///
///   @override
///   int get order => 900;
///
///   @override
///   void configure(SecurityFilterChainBuilder builder) {
///     builder.addFilter(RequestIdFilter());
///   }
/// }
/// ```
///
/// ### See also
/// - [SharedObjects] - the collaborator bag passed to [init].
/// - [SecurityConfigurerOrders] - the built-in ordering.
/// {@endtemplate}
abstract class SecurityConfigurer<O> {
  /// {@macro security_configurer}
  const SecurityConfigurer();

  /// Position of this configurer in the configuration sequence.
  ///
  /// Lower values run first. The default is zero, which places an unannotated
  /// custom configurer before every built-in one; override it to slot between
  /// built-ins.
  int obtainOrder() => 0;

  /// Reads shared collaborators before any object is configured.
  ///
  /// ### Parameters
  /// - [sharedObjects]: The collaborators published by the application or by
  ///   earlier configurers during this build.
  ///
  /// ### Behavior
  /// The default does nothing. Override it to resolve optional collaborators
  /// once instead of on every [configure] call.
  void init(SharedObjects sharedObjects) {}

  /// Applies this configurer's settings to [object].
  ///
  /// ### Parameters
  /// - [object]: The object under construction.
  void configure(O object);
}

/// {@template security_configurer_orders}
/// Canonical order values for the built-in HTTP security configurers.
///
/// The gaps between values leave room for application configurers to slot
/// before, between or after the built-ins. A configurer that must observe the
/// final authorization rules uses an order greater than [AUTHORIZE_REQUESTS].
///
/// ### Example
/// ```dart
/// final class AuditConfigurer extends SecurityConfigurer<SecurityFilterChainBuilder> {
///   const AuditConfigurer();
///
///   @override
///   int get order => SecurityConfigurerOrders.AUTHORIZE_REQUESTS + 1;
///
///   @override
///   void configure(SecurityFilterChainBuilder builder) {}
/// }
/// ```
/// {@endtemplate}
abstract final class SecurityConfigurerOrders {
  /// {@macro security_configurer_orders}
  const SecurityConfigurerOrders._();

  /// CORS policy.
  static const int CORS = 100;

  /// Response security headers.
  static const int HEADERS = 200;

  /// Rate limiting.
  static const int RATE_LIMIT = 300;

  /// CSRF policy.
  static const int CSRF = 400;

  /// Request cache; publishes the cache for entry points and handlers.
  static const int REQUEST_CACHE = 450;

  /// Remember-me; publishes its services for the form login configurer.
  static const int REMEMBER_ME = 470;

  /// Session creation policy and context repository.
  static const int SESSION_MANAGEMENT = 500;

  /// Anonymous principal; replaces the builder's default contributor.
  ///
  /// It runs after [SESSION_MANAGEMENT] so the context policy is already fixed
  /// when the synthetic principal is installed.
  static const int ANONYMOUS = 510;

  /// Authentication manager and credential converters.
  static const int AUTHENTICATION_MANAGER = 600;

  /// OAuth2 resource server; installs a provider manager and converters.
  ///
  /// It runs before [AUTHENTICATION_MANAGER] so an explicitly supplied manager
  /// can still replace the one built from the resource-server settings.
  static const int OAUTH2_RESOURCE_SERVER = 590;

  /// Form login; reads the manager and the remember-me services.
  static const int FORM_LOGIN = 620;

  /// HTTP Basic.
  static const int HTTP_BASIC = 630;

  /// Logout.
  static const int LOGOUT = 640;

  /// OAuth2/OIDC login.
  ///
  /// It runs after the other login mechanisms so the entry point it installs
  /// wins when the application asked for an OAuth2 login. Its filters claim
  /// only their own endpoints, so the other mechanisms keep working.
  static const int OAUTH2_LOGIN = 650;

  /// Exception handling entry point and denial handler.
  static const int EXCEPTION_HANDLING = 700;

  /// URL authorization rules.
  static const int AUTHORIZE_REQUESTS = 800;
}
