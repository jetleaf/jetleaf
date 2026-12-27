/// 🧭 **Jetleaf Web Security Core**
///
/// Web-bound context infrastructure: the security context repositories that
/// load and save a [SecurityContext] from the HTTP session, and the lazy loader
/// used to defer that read. Identity, user details and the context holder stay
/// in `package:jetleaf_security/core.dart`.
///
/// - [SecurityContextRepository] is the load/save strategy.
/// - [HttpSessionSecurityContextRepository] stores the context in the session.
/// - [NullSecurityContextRepository] keeps it request-scoped.
/// - [DeferredSecurityContext] resolves the context at most once.
library;

export './src/core/http_session_security_context_repository.dart';
export './src/core/null_security_context_repository.dart';
export './src/core/security_context_repository.dart';
export './src/core/typedefs.dart';
