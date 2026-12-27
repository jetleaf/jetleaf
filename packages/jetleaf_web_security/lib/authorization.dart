/// 🛡️ **Jetleaf Web Security Authorization**
///
/// Request-level authorization: the context handed to request rules, the
/// request predicate, the matcher-delegating manager, and the entry points and
/// denial handlers that render 401 and 403 responses. The decision contract and
/// the principal-based managers stay in
/// `package:jetleaf_security/authorization.dart`.
///
/// - [RequestAuthorizationContext] adapts a web request for authorization.
/// - [RequestPredicate] tests a request against a rule.
/// - [RequestMatcherDelegatingAuthorizationManager] picks the first matching
///   rule.
/// - [AuthenticationEntryPoint], [AccessDeniedHandler] and their implementations
///   write the challenge and denial responses.
library;

export './src/authorization/entry_point/access_denied_handler.dart';
export './src/authorization/entry_point/authentication_entry_point.dart';
export './src/authorization/request/request_matcher_delegating_authorization_manager.dart';
export './src/authorization/request/request_authorization_context.dart';