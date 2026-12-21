// sample_projects/data_app_mysql/lib/services/user_service.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../domain/repositories.dart';

/// A normal application service over the generated repository.
///
/// Covers: [Transactional] with readOnly, propagation, rollbackFor and
/// isolation attributes, plus [Service].
@Service()
class UserService {
  final AppUserRepository _users;

  UserService(this._users);

  /// Registers a user inside the default (required) transaction.
  @Transactional()
  Future<AppUser> register(AppUser user) => _users.save(user);

  /// Reads users above an age in a read-only transaction.
  @Transactional(readOnly: true)
  Future<List<AppUser>> olderThan(int age) => _users.findByAgeGreaterThanEqual(age);

  /// Uses REQUIRES_NEW so the write commits independently of an outer one.
  @Transactional(propagation: Propagation.requiresNew)
  Future<AppUser> registerInNewTransaction(AppUser user) => _users.save(user);

  /// Uses a stronger isolation level.
  @Transactional(isolation: Isolation.serializable)
  Future<AppUser> registerSerializable(AppUser user) => _users.save(user);

  /// Rolls back for the configured exception.
  @Transactional(rollbackFor: [ClassType<StateError>()])
  Future<void> failWithStateError() async {
    throw StateError('rolled back');
  }

  /// A runtime exception not listed in rollbackFor still rolls back because
  /// the default list includes Exception and Error.
  @Transactional()
  Future<void> failWithArgumentError() async {
    throw ArgumentError('also rolled back');
  }
}
