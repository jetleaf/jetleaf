// sample_projects/data_app_custom_driver/lib/services/workshop_tx_service.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import '../domain/entities.dart';
import '../domain/repositories.dart';

/// Inner half of the transaction experiments, so every call crosses a proxy
/// boundary (self-invocation would bypass the `@Transactional` interceptor).
@Service()
class WorkshopTxInnerService {
  final AppUserRepository _users;

  WorkshopTxInnerService(this._users);

  AppUser _user(String email) => AppUser()..email = email..displayName = email;

  @Transactional(propagation: Propagation.requiresNew)
  Future<void> commitInNewTransaction(String email) async {
    await _users.save(_user(email));
  }

  @Transactional(propagation: Propagation.nested)
  Future<void> failInNestedTransaction(String email) async {
    await _users.save(_user(email));
    throw StateError('nested failure');
  }

  @Transactional(propagation: Propagation.requiresNew)
  Future<void> failInNewTransaction(String email) async {
    await _users.save(_user(email));
    throw StateError('inner failure');
  }
}

/// Outer half of the transaction experiments.
@Service()
class WorkshopTxService {
  final AppUserRepository _users;
  final WorkshopTxInnerService _inner;

  WorkshopTxService(this._users, this._inner);

  AppUser _user(String email) => AppUser()..email = email..displayName = email;

  @Transactional()
  Future<void> commit(String email) async {
    await _users.save(_user(email));
  }

  @Transactional()
  Future<void> rollback(String email) async {
    await _users.save(_user(email));
    throw StateError('rollback requested');
  }

  @Transactional()
  Future<bool> commitWithZoneProbe(String email) async {
    final inTransaction = ZoneTransactionHolder.getCurrent() != null;
    await _users.save(_user(email));
    return inTransaction;
  }

  /// The inner `REQUIRES_NEW` transaction commits even though the outer one
  /// fails afterwards.
  ///
  /// The inner call runs *before* the outer write on purpose: SQLite gives a
  /// writing transaction an exclusive lock, so a nested connection could not
  /// write while the outer one holds uncommitted changes.
  @Transactional()
  Future<void> outerFailsAfterInnerCommits(String outerEmail, String innerEmail) async {
    await _inner.commitInNewTransaction(innerEmail);
    await _users.save(_user(outerEmail));
    throw StateError('outer failure');
  }

  /// The nested transaction rolls back to its savepoint while the outer
  /// transaction still commits.
  @Transactional()
  Future<void> nestedFailureIsContained(String outerEmail, String innerEmail) async {
    await _users.save(_user(outerEmail));
    try {
      await _inner.failInNestedTransaction(innerEmail);
    } on StateError {
      // Swallowed on purpose: the savepoint rollback must contain the damage.
    }
  }

  /// A read-only transaction must reject writes; the driver enforces it.
  @Transactional(readOnly: true)
  Future<void> attemptWriteInReadOnly(String email) async {
    await _users.save(_user(email));
  }

  /// Requests a non-default isolation level, which the driver accepts.
  @Transactional(isolation: Isolation.readUncommitted)
  Future<void> atReadUncommitted(String email) async {
    await _users.save(_user(email));
  }
}
