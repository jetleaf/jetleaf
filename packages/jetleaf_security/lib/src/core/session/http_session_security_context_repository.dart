import 'package:jetleaf_web/jetleaf_web.dart';

import '../identity/authentication_trust_resolver.dart';
import '../identity/security_context.dart';
import './security_context_repository.dart';

/// {@template http_session_security_context_repository}
/// Stores the [SecurityContext] as an attribute of the HTTP session.
///
/// A stateful repository: an existing session is read on demand, and a new
/// session is created only when a non-empty context must be saved and
/// [allowSessionCreation] permits it. Set [allowSessionCreation] to `false`
/// for a `never` creation policy: stored contexts are still loaded and an
/// already existing session is still updated or cleared, but no new session is
/// requested.
///
/// ### Behavior
/// - Loading asks the request for its existing session (`getSession(false)`)
///   and never creates one.
/// - Saving a non-empty context calls `getSession(allowSessionCreation)`; with
///   creation disallowed and no existing session the context is not persisted.
/// - Saving an empty context removes the stored attribute from an existing
///   session only; it never creates a session just to clear it.
/// - Attributes written through one transport wrapper are visible through the
///   next because [HttpSession] shares storage with the native session.
///
/// ### Example
/// ```dart
/// const repository = HttpSessionSecurityContextRepository(
///   allowSessionCreation: false,
/// );
/// final deferred = repository.loadDeferredContext(request);
/// final context = await deferred.get();
/// ```
///
/// ### See also
/// - [SecurityContextRepository] — the strategy contract.
/// - [DeferredSecurityContext] — the lazy loader returned on read.
/// {@endtemplate}
final class HttpSessionSecurityContextRepository implements SecurityContextRepository {
  /// Default session attribute name used to store the security context.
  static const String SECURITY_CONTEXT_KEY = 'JETLEAF_SECURITY_CONTEXT';

  /// Whether a new session may be created when saving a non-empty context.
  final bool allowSessionCreation;

  /// Session attribute under which the context is stored.
  final String contextAttributeName;

  /// Resolver used to recognise anonymous authentication as "empty".
  final AuthenticationTrustResolver trustResolver;

  /// {@macro http_session_security_context_repository}
  const HttpSessionSecurityContextRepository({
    this.allowSessionCreation = true,
    this.contextAttributeName = SECURITY_CONTEXT_KEY,
    this.trustResolver = const AuthenticationTrustResolverImpl(),
  });

  @override
  DeferredSecurityContext loadDeferredContext(ServerHttpRequest request) {
    return DeferredSecurityContext(() async {
      final session = request.getSession(false);
      final stored = session?.getAttribute(contextAttributeName);
      return stored is SecurityContext ? stored : null;
    });
  }

  @override
  Future<void> saveContext(SecurityContext context, ServerHttpRequest request, ServerHttpResponse response) async {
    final authentication = context.authentication;
    final isEmpty = authentication == null || trustResolver.isAnonymous(authentication);

    if (isEmpty) {
      // Remove from an existing session only; clearing must not create one.
      request.getSession(false)?.removeAttribute(contextAttributeName);
      return;
    }

    final session = request.getSession(allowSessionCreation);
    session?.setAttribute(contextAttributeName, context);
  }
}
