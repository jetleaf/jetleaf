import 'dart:async';

import 'package:jetleaf_data/annotation.dart';
import 'package:jetleaf_data/paging.dart';
import 'package:jetleaf_data/repository.dart' hide Repository;

import './user.dart';
import './user_search_fragment.dart';
import './user_summary.dart';
import './user_view.dart';

@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, int>
    implements UserSearchFragment {
  Future<User?> findByEmail(String email);

  Future<User?> findByEmailIgnoreCase(String email);

  Future<List<User>> findByActiveTrueOrderByNameAsc();

  Future<List<User>> findByAgeGreaterThanEqual(int age);

  Future<List<User>> findByAddressCity(String city);

  Future<UserSummary> getByAge(int age);

  Future<List<UserSummary>> findByAgeLessThan(int age);

  Future<UserView> getById(int age);

  Future<Page<UserView>> findByAgeIsNotNull(Pageable pageable);

  Future<Slice<User>> findByAgeGreaterThan(int age, Pageable pageable);

  Future<List<User>> findByEmailIn(Set<String> emails);

  Future<User?> findTopByOrderByIdDesc();

  Future<Iterable<User>> findByEmailIsNotNull();

  Future<User> getByEmail(String email);

  Future<int> countByActiveTrue();

  Future<bool> existsByEmail(String email);

  Stream<User> findByNameIsNotNull();

  Future<int> deleteByEmail(String email);

  @Query('SELECT * FROM users WHERE email_address = :email', nativeQuery: true)
  Future<User?> findByEmailNative(@Param('email') String email);

  @Query('SELECT u FROM User u WHERE u.email = :email')
  Future<List<User>> findByEmailJql(@Param('email') String email);

  @Modifying(clearAutomatically: true)
  @Query('UPDATE users SET active = :active WHERE id = :id', nativeQuery: true)
  Future<int> setActive(@Param('id') int id, @Param('active') bool active);

  @Modifying()
  @Query('DELETE FROM users WHERE active = :active', nativeQuery: true)
  Future<void> deleteInactive(@Param('active') bool active);
}