// ignore_for_file: use_super_parameters

import 'package:jetleaf_core/context.dart' show ApplicationEvent, ApplicationEventBus;
import 'package:jetleaf_core/core.dart' show ApplicationEventBusAware;
import 'package:jetleaf_core/lang.dart' show EqualsAndHashCode, Generic, PackageNames;

import '../../core/identity/authentication.dart';
import '../../core/shared/exceptions.dart';

/// {@template authentication_event}
/// Base type for events describing an authentication outcome.
///
/// AuthenticationEvent is sealed, so all event varieties are known at compile
/// time and can be handled exhaustively with a `switch`. Each event carries the
/// [Authentication] object that produced it, giving observers access to the
/// principal, authorities, and request details without re-running the
/// authentication pipeline.
///
/// ### Contract and invariants
/// - Instances are immutable; the carried [authentication] reference is fixed
///   at construction.
/// - Subclasses exist only within this library, so consumers pattern-match on
///   [AuthenticationSuccessEvent] and [AuthenticationFailureEvent].
///
/// ### Example
/// ```dart
/// void describe(AuthenticationEvent event) {
///   switch (event) {
///     case AuthenticationSuccessEvent():
///       print('welcome ${event.authentication.obtainName()}');
///     case AuthenticationFailureEvent(:final exception):
///       print('denied: ${exception.message}');
///   }
/// }
/// ```
///
/// ### See also
/// - [AuthenticationEventPublisher]
/// - [AuthenticationSuccessEvent]
/// - [AuthenticationFailureEvent]
/// {@endtemplate}
@Generic(AuthenticationEvent)
sealed class AuthenticationEvent extends ApplicationEvent {
  /// The authentication object whose processing produced this event.
  final Authentication authentication;

  /// {@macro authentication_event}
  const AuthenticationEvent(
    this.authentication, [
    Object? source,
    DateTime? timestamp,
  ]) : super(source ?? authentication, timestamp);

  @override
  String getPackageName() => PackageNames.SECURITY;
}

/// {@template authentication_success_event}
/// An [AuthenticationEvent] published after credentials were successfully
/// verified and a trusted [Authentication] object was produced.
///
/// ### Contract and invariants
/// - The embedded [authentication] is the successful result, including its
///   granted authorities; it is safe to audit or log.
/// - No password or other sensitive credential is retained by the event.
///
/// ### Example
/// ```dart
/// final event = AuthenticationSuccessEvent(authenticated);
/// publisher.publishAuthenticationSuccess(event.authentication);
/// ```
///
/// ### See also
/// - [AuthenticationEventPublisher.publishAuthenticationSuccess]
/// {@endtemplate}
@Generic(AuthenticationSuccessEvent)
final class AuthenticationSuccessEvent extends AuthenticationEvent with EqualsAndHashCode {
  /// {@macro authentication_success_event}
  const AuthenticationSuccessEvent(
    Authentication authentication, [
    Object? source,
    DateTime? timestamp,
  ]) : super(authentication, source, timestamp);

  /// Contributes the runtime type and [authentication] to equality and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, authentication];
}

/// {@template authentication_failure_event}
/// An [AuthenticationEvent] published when authentication could not be
/// completed.
///
/// This is the general failure event and the base for the more specific
/// subclasses that describe *why* authentication failed. A listener that
/// switches on the concrete subtype can react to a disabled account
/// differently from a wrong password, while a listener that only cares about
/// failure can handle this type.
///
/// ### Contract and invariants
/// - It carries both the attempted [authentication] and the [exception] that
///   caused the failure, so audit logs can explain *why* access was denied.
/// - A provider manager erases the attempted token's credentials before
///   publishing, but the event can still be constructed by hand with a token
///   that holds secrets; treat instances as sensitive and never serialize the
///   credentials field.
///
/// ### Example
/// ```dart
/// final event = AuthenticationFailureEvent(attempt, exception);
/// print(event.exception.message);
/// ```
///
/// ### See also
/// - [AuthenticationEventPublisher.publishAuthenticationFailure]
/// - [AuthenticationFailureBadCredentialsEvent]
/// - [AuthenticationFailureDisabledEvent]
/// - [AuthenticationFailureLockedEvent]
/// - [AuthenticationFailureExpiredEvent]
/// - [AuthenticationFailureCredentialsExpiredEvent]
/// {@endtemplate}
@Generic(AuthenticationFailureEvent)
class AuthenticationFailureEvent extends AuthenticationEvent with EqualsAndHashCode {
  /// The exception that caused the authentication to fail.
  final AuthenticationException exception;

  /// {@macro authentication_failure_event}
  const AuthenticationFailureEvent(
    Authentication authentication,
    this.exception, [
    Object? source,
    DateTime? timestamp,
  ]) : super(authentication, source, timestamp);

  /// Contributes the runtime type, [authentication] and [exception] to equality
  /// and hashing.
  ///
  /// ### Returns
  /// The ordered list of properties used by [EqualsAndHashCode].
  @override
  List<Object?> equalizedProperties() => [runtimeType, authentication, exception];
}

/// {@template authentication_failure_bad_credentials_event}
/// An [AuthenticationFailureEvent] published when the supplied credentials are
/// rejected.
///
/// It covers both a wrong password and an unknown username, because a provider
/// masks the latter as [BadCredentialsException] to avoid revealing which
/// accounts exist.
///
/// ### See also
/// - [AuthenticationFailureEvent] — the general failure event.
/// {@endtemplate}
@Generic(AuthenticationFailureBadCredentialsEvent)
final class AuthenticationFailureBadCredentialsEvent extends AuthenticationFailureEvent {
  /// {@macro authentication_failure_bad_credentials_event}
  const AuthenticationFailureBadCredentialsEvent(
    Authentication authentication,
    AuthenticationException exception, [
    Object? source,
    DateTime? timestamp,
  ]) : super(authentication, exception, source, timestamp);
}

/// {@template authentication_failure_disabled_event}
/// An [AuthenticationFailureEvent] published when the account exists but is
/// disabled.
///
/// ### See also
/// - [AuthenticationFailureEvent] — the general failure event.
/// {@endtemplate}
@Generic(AuthenticationFailureDisabledEvent)
final class AuthenticationFailureDisabledEvent extends AuthenticationFailureEvent {
  /// {@macro authentication_failure_disabled_event}
  const AuthenticationFailureDisabledEvent(
    Authentication authentication,
    AuthenticationException exception, [
    Object? source,
    DateTime? timestamp,
  ]) : super(authentication, exception, source, timestamp);
}

/// {@template authentication_failure_locked_event}
/// An [AuthenticationFailureEvent] published when the account is locked.
///
/// ### See also
/// - [AuthenticationFailureEvent] — the general failure event.
/// {@endtemplate}
@Generic(AuthenticationFailureLockedEvent)
final class AuthenticationFailureLockedEvent extends AuthenticationFailureEvent {
  /// {@macro authentication_failure_locked_event}
  const AuthenticationFailureLockedEvent(
    Authentication authentication,
    AuthenticationException exception, [
    Object? source,
    DateTime? timestamp,
  ]) : super(authentication, exception, source, timestamp);
}

/// {@template authentication_failure_expired_event}
/// An [AuthenticationFailureEvent] published when the account itself has
/// expired.
///
/// ### See also
/// - [AuthenticationFailureEvent] — the general failure event.
/// - [AuthenticationFailureCredentialsExpiredEvent] — when only the credentials expired.
/// {@endtemplate}
@Generic(AuthenticationFailureExpiredEvent)
final class AuthenticationFailureExpiredEvent extends AuthenticationFailureEvent {
  /// {@macro authentication_failure_expired_event}
  const AuthenticationFailureExpiredEvent(
    Authentication authentication,
    AuthenticationException exception, [
    Object? source,
    DateTime? timestamp,
  ]) : super(authentication, exception, source, timestamp);
}

/// {@template authentication_failure_credentials_expired_event}
/// An [AuthenticationFailureEvent] published when the account is valid but its
/// credentials have expired and must be changed.
///
/// ### See also
/// - [AuthenticationFailureEvent] — the general failure event.
/// - [AuthenticationFailureExpiredEvent] — when the account itself expired.
/// {@endtemplate}
@Generic(AuthenticationFailureCredentialsExpiredEvent)
final class AuthenticationFailureCredentialsExpiredEvent extends AuthenticationFailureEvent {
  /// {@macro authentication_failure_credentials_expired_event}
  const AuthenticationFailureCredentialsExpiredEvent(
    Authentication authentication,
    AuthenticationException exception, [
    Object? source,
    DateTime? timestamp,
  ]) : super(authentication, exception, source, timestamp);
}

/// {@template authentication_event_publisher}
/// An observability seam for reporting authentication successes and failures.
///
/// Implementations forward outcomes to an application event bus, an audit
/// trail, or a metrics backend. Publishing is a side channel: a failure in the
/// publisher must never change whether an authentication attempt succeeds.
///
/// ### Contract
/// - [publishAuthenticationSuccess] is called once with the trusted result after
///   authentication completes.
/// - [publishAuthenticationFailure] is called with the attempted token and the
///   [AuthenticationException] that rejected it.
/// - Implementations should be safe to call from concurrent requests and
///   should swallow their own delivery errors, or guarantee delivery cannot
///   fail, so callers never need to guard the call.
///
/// ### Example
/// ```dart
/// final class AuditPublisher implements AuthenticationEventPublisher {
///   const AuditPublisher(this.auditLog);
///
///   final void Function(String message) auditLog;
///
///   @override
///   void publishAuthenticationSuccess(Authentication authentication) {
///     auditLog('login: ${authentication.obtainName()}');
///   }
///
///   @override
///   void publishAuthenticationFailure(
///     Authentication authentication,
///     AuthenticationException exception,
///   ) {
///     auditLog('rejected: ${exception.message}');
///   }
/// }
/// ```
///
/// ### See also
/// - [AuthenticationSuccessEvent]
/// - [AuthenticationFailureEvent]
/// - [NoOpAuthenticationEventPublisher]
/// {@endtemplate}
abstract interface class AuthenticationEventPublisher {
  /// Publishes a successful authentication.
  ///
  /// Called with the fully populated [Authentication] returned by an
  /// authentication manager, after authorities have been resolved and
  /// credentials (optionally) erased.
  ///
  /// ### Parameters
  /// - [authentication] — the trusted result of a successful authentication.
  ///
  /// ### Returns
  /// Nothing; delivery failures must be handled by the implementation.
  void publishAuthenticationSuccess(Authentication authentication);

  /// Publishes a failed authentication.
  ///
  /// Called with the token that was attempted and the exception that rejected
  /// it. `ProviderManager` erases the attempted token's credentials before
  /// publishing, but a publisher invoked by other code may still receive one
  /// that holds credentials, so implementations must not persist the
  /// credentials field.
  ///
  /// ### Parameters
  /// - [authentication] — the untrusted token that failed authentication.
  /// - [exception] — the [AuthenticationException] describing the failure.
  ///
  /// ### Returns
  /// Nothing; delivery failures must be handled by the implementation.
  void publishAuthenticationFailure(Authentication authentication, AuthenticationException exception);
}

/// {@template no_op_authentication_event_publisher}
/// An [AuthenticationEventPublisher] that intentionally discards every event.
///
/// It is the default used when no publisher is configured, keeping publishing
/// free of side effects for applications that do not need observability.
///
/// ### Contract and invariants
/// - Both publishing methods are no-ops and always return normally.
/// - The class is stateless and has a `const` constructor, so a single instance
///   can be shared safely.
///
/// ### Example
/// ```dart
/// const publisher = NoOpAuthenticationEventPublisher();
/// publisher.publishAuthenticationSuccess(token); // nothing happens
/// ```
///
/// ### See also
/// - [AuthenticationEventPublisher]
/// {@endtemplate}
final class NoOpAuthenticationEventPublisher implements AuthenticationEventPublisher {
  /// {@macro no_op_authentication_event_publisher}
  const NoOpAuthenticationEventPublisher();

  @override
  void publishAuthenticationSuccess(Authentication authentication) {}

  @override
  void publishAuthenticationFailure(Authentication authentication, AuthenticationException exception) {}
}

/// {@template bus_authentication_event_publisher}
/// An [AuthenticationEventPublisher] that forwards outcomes to Jetleaf's
/// [ApplicationEventBus].
///
/// Registering this publisher as a pod lets application `@EventListener`
/// methods observe [AuthenticationSuccessEvent] and
/// [AuthenticationFailureEvent] without coupling to the authentication code.
/// The bus is injected through [ApplicationEventBusAware] when the publisher is
/// created by the container.
///
/// ### Contract and invariants
/// - Delivery is fire-and-forget: the publishing methods are synchronous and
///   never wait for listeners.
/// - Listener failures are swallowed so observability cannot change the
///   authentication outcome.
/// - [publishAuthenticationFailure] narrows the exception to the most specific
///   failure event: bad credentials (including an unknown username), disabled,
///   locked, account expired, or credentials expired; anything else becomes a
///   plain [AuthenticationFailureEvent].
/// {@endtemplate}
final class BusAuthenticationEventPublisher implements AuthenticationEventPublisher, ApplicationEventBusAware {
  /// {@macro bus_authentication_event_publisher}
  BusAuthenticationEventPublisher({ApplicationEventBus? eventBus})
      : _eventBus = eventBus;

  ApplicationEventBus? _eventBus;

  @override
  void setApplicationEventBus(ApplicationEventBus applicationEventBus) => _eventBus = applicationEventBus;

  @override
  void publishAuthenticationSuccess(Authentication authentication) {
    _emit(AuthenticationSuccessEvent(authentication, this));
  }

  @override
  void publishAuthenticationFailure(Authentication authentication, AuthenticationException exception) {
    _emit(_failureEvent(authentication, exception));
  }

  /// Maps [exception] to the most specific [AuthenticationFailureEvent].
  ///
  /// The mapping mirrors the exception hierarchy: an unknown username is
  /// reported as bad credentials because that is how providers mask it, while
  /// each account-status exception gets its own event. Unrecognized
  /// [AuthenticationException]s fall back to the general event.
  AuthenticationFailureEvent _failureEvent(
    Authentication authentication,
    AuthenticationException exception,
  ) {
    if (exception is BadCredentialsException || exception is UsernameNotFoundException) {
      return AuthenticationFailureBadCredentialsEvent(authentication, exception, this);
    }
    if (exception is DisabledException) {
      return AuthenticationFailureDisabledEvent(authentication, exception, this);
    }
    if (exception is LockedException) {
      return AuthenticationFailureLockedEvent(authentication, exception, this);
    }
    if (exception is AccountExpiredException) {
      return AuthenticationFailureExpiredEvent(authentication, exception, this);
    }
    if (exception is CredentialsExpiredException) {
      return AuthenticationFailureCredentialsExpiredEvent(authentication, exception, this);
    }
    return AuthenticationFailureEvent(authentication, exception, this);
  }

  void _emit(AuthenticationEvent event) {
    final bus = _eventBus;
    if (bus == null) return;
    try {
      bus.onEvent(event).catchError((Object _) {});
    } catch (_) {
      // Observability must never change the authentication outcome.
    }
  }
}