/// 🛡️ **Jetleaf Security Core Subsystem**
///
/// This library defines the domain model shared by every security mechanism in
/// Jetleaf: principals and their authorities, the context that carries the
/// current identity, and the repository strategies that persist it between
/// requests.
///
/// - **Authentication & Authorities:** token contracts and trust classification.
/// - **Context Propagation:** zone-scoped storage for the active identity.
/// - **Repositories:** session-backed and stateless persistence live in
///   the web security package.
/// - **User Details:** provider contracts and ready-to-use implementations.
/// - **Failures:** a typed hierarchy of security and authentication exceptions.
///
/// ---
///
/// ## 📦 Exports Categorization
///
/// ### 🔐 Identity & Trust
/// - [Authentication] — the token contract for a request or authenticated principal.
/// - [GrantedAuthority], [SimpleGrantedAuthority] — individual permissions held by a principal.
/// - [AuthenticationTrustResolver], [AuthenticationTrustResolverImpl] — classify anonymous, remembered, and fully authenticated tokens.
///
/// ### 🧭 Context & Propagation
/// - [SecurityContext] — mutable holder for the current authentication.
/// - [SecurityContextHolder] — binds a context to an asynchronous zone.
/// - `DeferredSecurityContext` in the web security package — lazy loader that
///   resolves a context at most once.
///
/// ### 👤 User Information
/// - [UserDetails], [SecurityUser] — account information and account-state flags.
/// - [UserDetailsService], [InMemoryUserDetailsManager] — provider contract and in-memory implementation.
///
/// ### ⚠️ Security Failures
/// - [SecurityException], [AuthenticationException], [AccountStatusException], [AccessDeniedException] — base failure categories.
/// - [BadCredentialsException], [UsernameNotFoundException], [DisabledException], [LockedException] — specific authentication failures.
/// - [AccountExpiredException], [CredentialsExpiredException], [InsufficientAuthenticationException], [InvalidCsrfTokenException] — additional denial reasons.
///
/// ---
///
/// ## 🎯 Usage Example
///
/// ```dart
/// import 'package:jetleaf_security/core.dart';
///
/// void main() {
///   final authentication = UsernamePasswordAuthenticationToken.authenticated(
///     principal: 'alice',
///     credentials: null,
///     authorities: {SimpleGrantedAuthority('ROLE_USER')},
///   );
///
///   SecurityContextHolder.obtainContext().authentication = authentication;
///   print('Welcome, ${SecurityContextHolder.obtainContext().authentication?.name}');
/// }
/// ```
library;

export './src/core/identity/authentication.dart';
export './src/core/identity/authentication_trust_resolver.dart';
export './src/core/shared/exceptions.dart';
export './src/core/shared/security_request.dart';
export './src/core/identity/granted_authority.dart';
export './src/core/user/in_memory_user_details_manager.dart';
export './src/core/identity/security_context.dart';
export './src/core/identity/security_context_holder.dart';
export './src/core/identity/simple_granted_authority.dart';
export './src/core/user/user_details.dart';
export './src/core/user/user_details_service.dart';
export './src/core/shared/typedefs.dart';