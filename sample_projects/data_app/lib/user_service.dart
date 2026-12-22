// sample_projects/data_app/lib/user_service.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import 'domain/entities.dart';
import 'domain/repositories.dart';

/// A normal application service over the generated repository.
@Service()
class UserService {
  final AppUserRepository _users;

  UserService(this._users);

  /// Registers a user inside a transaction.
  @Transactional()
  Future<AppUser> register(String email, String name) async {
    final user = AppUser()
      ..email = email
      ..displayName = name
      ..location = const GeoPoint(13.4050, 52.5200);
    return _users.save(user);
  }

  /// Looks a user up by email.
  Future<AppUser?> findByEmail(String email) => _users.findByEmail(email);

  /// Reads users above an age in a read-only transaction.
  @Transactional(readOnly: true)
  Future<List<AppUser>> olderThan(int age) => _users.findByAgeGreaterThanEqual(age);
}