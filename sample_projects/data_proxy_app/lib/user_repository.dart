import 'dart:async';

import 'package:jetleaf_data/annotation.dart';
import 'package:jetleaf_data/repository.dart' hide Repository;

import 'user.dart';

@Repository('userRepository')
abstract interface class UserRepository extends JetleafRepository<User, int> {
  Future<User?> findByEmail(String email);

  Future<User?> findByEmailIgnoreCase(String email);

  Future<List<User>> findByActiveTrueOrderByNameAsc();

  Future<List<User>> findByAgeGreaterThanEqual(int age);

  Future<List<User>> findByEmailIn(Set<String> emails);

  Future<User?> findTopByOrderByIdDesc();

  Future<Iterable<User>> findByEmailIsNotNull();

  Future<User> getByEmail(String email);

  Future<int> countByActiveTrue();

  Future<bool> existsByEmail(String email);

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
