import 'package:jetleaf_security/authentication.dart';
import 'package:jetleaf_security/core.dart';

/// Builds an authenticated token with a principal name and authorities.
Authentication user(String name, [Iterable<String> authorities = const []]) =>
    UsernamePasswordAuthenticationToken.authenticated(
      principal: name,
      authorities: {
        for (final authority in authorities) SimpleGrantedAuthority(authority),
      },
    );

/// Builds the anonymous token used for unauthenticated requests.
Authentication anonymous() => AnonymousAuthenticationToken();
