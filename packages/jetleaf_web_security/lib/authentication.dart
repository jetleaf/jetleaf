/// 🔐 **Jetleaf Web Security Authentication**
///
/// The authentication pieces that need an HTTP request or response: remember-me
/// services that read and write cookies, session authentication strategies, and
/// the X.509 certificate extractor. The token, provider and manager contracts
/// stay in `package:jetleaf_security/authentication.dart`.
///
/// - [RememberMeServices] turns a request into a remembered identity and writes
///   the cookie back on success.
/// - [SessionAuthenticationStrategy] and
///   [SessionFixationProtectionStrategy] run after a successful login.
/// - [X509CertificateExtractor] reads the client certificate from a request.
library;

export './src/authentication/remember_me_services.dart';
export './src/authentication/session_authentication_strategy.dart';
export './src/authentication/session_fixation_protection_strategy.dart';
export './src/authentication/x509_certificate_extractor.dart';
