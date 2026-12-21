// sample_projects/data_app_postgres/lib/services/tx_probe_service.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../domain/repositories.dart';

/// Exercises `@Transactional` propagation, read-only and rollback paths
/// through the real transaction interceptor.
@Service()
class TxProbeService {
  final AppUserRepository _users;

  TxProbeService(this._users);

  /// A write transaction: saves a user and returns it.
  @Transactional()
  Future<AppUser> write(String email) async {
    final user = AppUser()
      ..email = email
      ..displayName = 'Tx User'
      ..age = 30;
    return _users.save(user);
  }

  /// A read-only transaction: runs a count query.
  @Transactional(readOnly: true)
  Future<int> readOnly() => _users.countByAgeGreaterThan(0);

  /// A write transaction that throws, forcing a rollback.
  @Transactional()
  Future<void> failing() async {
    await _users.save(AppUser()
      ..email = 'rollback@example.com'
      ..displayName = 'Rollback')
    ;
    throw StateError('deliberate failure');
  }

  /// Nested call using `requiresNew`.
  @Transactional(propagation: Propagation.requiresNew)
  Future<AppUser> nested(String email) async {
    final user = AppUser()
      ..email = email
      ..displayName = 'Nested'
      ..age = 31;
    return _users.save(user);
  }
}
