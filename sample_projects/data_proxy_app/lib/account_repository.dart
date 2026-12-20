import 'dart:async';

import 'package:jetleaf_core/annotation.dart';
import 'package:jetleaf_data/annotation.dart';
import 'package:jetleaf_data/paging.dart';
import 'package:jetleaf_data/repository.dart' hide Repository;

import 'account.dart';
import 'repository_settings.dart';

/// Intermediate contract: exercises transitive repository inheritance.
abstract class BaseAccountRepository<T, ID> extends JetleafRepository<T, ID> {}

@Repository('accountRepository')
@Scope('prototype')
abstract class AccountRepository extends BaseAccountRepository<Account, String>
    implements JetleafRepository<Account, String> {
  /// Creates the contract with required settings.
  ///
  /// The generated implementation forwards this constructor with a super
  /// parameter.
  AccountRepository(this.settings);

  /// Injected settings, proving constructor forwarding.
  final RepositorySettings settings;

  Future<Account?> findByEmail(String email);

  Future<bool> existsByEmail(String email);

  Future<Set<Account>> findByActiveTrue();

  Future<int> deleteByEmail(String email);

  Future<Page<Account>> findByEmailIsNotNull(Pageable pageable);

  /// Concrete default method: preserved by extending the contract.
  Future<List<Account>> findActiveAccounts() => findAll();
}
