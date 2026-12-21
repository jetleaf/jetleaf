import 'package:jetleaf/jetleaf.dart';

import './user.dart';

/// Fragment interface composed into `UserRepository`.
///
/// Its implementation is injected into the generated repository, which
/// delegates these methods instead of deriving queries from their names.
///
/// Convention: the implementation is named `<Interface>Impl` and lives in the
/// same library as the interface, so the generated import covers both.
abstract interface class UserSearchFragment {
  /// Returns users matching [domain].
  Future<List<User>> searchByDomain(String domain);
}

/// Pod implementation of [UserSearchFragment].
@Component()
class UserSearchFragmentImpl implements UserSearchFragment {
  /// Returns one synthetic user per domain.
  @override
  Future<List<User>> searchByDomain(String domain) async => [
        User()..email = 'fragment@$domain',
      ];
}