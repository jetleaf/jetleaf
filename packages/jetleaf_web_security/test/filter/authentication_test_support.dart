import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';
import 'package:jetleaf_web/jetleaf_web.dart';

import '../helpers/mock_http.dart';
import 'package:jetleaf_web_security/jetleaf_web_security.dart';

/// Response that records redirects instead of requiring a real transport.
class RedirectingResponse extends MockServerHttpResponse {
  String? redirectedTo;

  @override
  Future<String> encodeRedirectUrl(String location) async => location;

  @override
  Future<void> sendRedirect(String encodedLocation) async {
    redirectedTo = encodedLocation;
  }
}

/// Request that exposes form parameters, which the base mock does not support.
class ParameterRequest extends MockServerHttpRequest {
  final Map<String, List<String>> parameters;

  ParameterRequest({
    super.method,
    super.path,
    super.headers,
    super.cookies,
    super.session,
    this.parameters = const {},
  });

  @override
  String? getParameter(String name) => parameters[name]?.first;

  @override
  Map<String, List<String>> getParameterMap() => parameters;
}

/// Authentication manager that accepts any token and returns a trusted token.
class AcceptingAuthenticationManager implements AuthenticationManager {
  int calls = 0;
  Authentication? lastToken;

  @override
  Future<Authentication> authenticate(Authentication authentication) async {
    calls++;
    lastToken = authentication;
    return UsernamePasswordAuthenticationToken.authenticated(
      principal: authentication.obtainPrincipal(),
      authorities: const {},
      details: authentication.obtainDetails(),
    );
  }
}

/// Authentication manager that rejects every token.
class RejectingAuthenticationManager implements AuthenticationManager {
  @override
  Future<Authentication> authenticate(Authentication authentication) async {
    throw BadCredentialsException();
  }
}

/// Entry point that records the challenge it was asked to write.
class RecordingEntryPoint implements AuthenticationEntryPoint {
  int calls = 0;
  AuthenticationException? lastException;

  @override
  Future<void> commence(ServerHttpRequest request, ServerHttpResponse response, AuthenticationException exception) async {
    calls++;
    lastException = exception;
    response.setStatus(HttpStatus.UNAUTHORIZED);
  }
}
