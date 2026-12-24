import 'package:jetleaf_security/core.dart' show SecurityContext;

/// {@template security_context_loader}
/// Lazily produces a [SecurityContext] for the current request.
///
/// Returning `null` asks the caller to use a fresh empty context. The loader is
/// invoked at most once per request by [DeferredSecurityContext].
/// {@endtemplate}
typedef SecurityContextLoader = Future<SecurityContext?> Function();