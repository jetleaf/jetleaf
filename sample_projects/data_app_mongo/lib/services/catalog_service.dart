// sample_projects/data_app_mongo/lib/services/catalog_service.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../domain/repositories.dart';

/// Application service exercising `@Transactional` over document repositories.
@Service()
class CatalogService {
  final AppUserRepository _users;

  CatalogService(this._users);

  /// Registers a user inside a read/write transaction.
  @Transactional()
  Future<AppUser> register(String email, String name, int age) async {
    final user = AppUser()
      ..email = email
      ..displayName = name
      ..age = age;
    return _users.save(user);
  }

  /// Reads adults in a read-only transaction.
  @Transactional(readOnly: true)
  Future<List<AppUser>> adults(int age) => _users.findByAgeGreaterThanEqual(age);

  /// Saves a user and then fails, so the transaction must roll back.
  @Transactional()
  Future<void> registerThenFail(String email) async {
    await _users.save(AppUser()..email = email);
    throw StateError('intentional failure');
  }

  /// Saves two users in one transaction.
  @Transactional()
  Future<void> registerPair(String first, String second) async {
    await _users.save(AppUser()..email = first);
    await _users.save(AppUser()..email = second);
  }
}
