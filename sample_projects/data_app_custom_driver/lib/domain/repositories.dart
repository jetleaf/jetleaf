// sample_projects/data_app_custom_driver/lib/domain/repositories.dart

import 'package:jetleaf_data/jetleaf_data.dart';

import './entities.dart';

/// A base repository that must not be instantiated on its own.
@NoRepositoryPod()
abstract class BaseWorkshopRepository<T, ID> extends JetleafRepository<T, ID> {
  Future<List<T>> findTop10ByOrderByIdDesc();
}

@Repository()
abstract class AppUserRepository extends BaseWorkshopRepository<AppUser, String> {
  Future<AppUser?> findByEmail(String email);

  Future<AppUser?> findByEmailIgnoreCase(String email);

  Future<List<AppUser>> findByAgeGreaterThanEqual(int age);

  Future<List<AppUser>> findByDisplayNameContaining(String value);

  Future<List<AppUser>> findByDisplayNameStartingWith(String value);

  Future<List<AppUser>> findByDisplayNameEndingWith(String value);

  Future<List<AppUser>> findByAgeBetween(int minimum, int maximum);

  Future<List<AppUser>> findByIdIn(List<String> ids);

  Future<List<AppUser>> findByIdNotIn(List<String> ids);

  Future<List<AppUser>> findByAgeIsNull();

  Future<List<AppUser>> findByAgeIsNotNull();

  Future<List<AppUser>> findByAgeGreaterThanOrderByAgeDesc(int age);

  Future<AppUser?> findTopByOrderByAgeDesc();

  Future<int> countByAgeGreaterThan(int age);

  Future<bool> existsByEmail(String email);

  Future<int> deleteByEmail(String email);

  Future<Page<AppUser>> findByAgeGreaterThan(int age, Pageable pageable);

  Future<Slice<AppUser>> findByAgeLessThan(int age, Pageable pageable);

  Future<List<AppUser>> findByAgeLessThanEqual(int age, Sort sort);

  Future<List<AppUser>> findByDisplayNameMatches(String pattern);

  @Query('SELECT * FROM app_users WHERE email_address = :email', nativeQuery: true)
  Future<AppUser?> findNativeByEmail(@Param('email') String email);

  @Query('SELECT u FROM AppUser u WHERE u.email = :email')
  Future<List<AppUser>> findJqlByEmail(@Param('email') String email);

  @Modifying(clearAutomatically: true)
  @Query('UPDATE AppUser SET age = :age WHERE email = :email')
  Future<int> updateAge(@Param('age') int age, @Param('email') String email);
}

@Repository()
abstract class ProfileRepository extends JetleafRepository<AppProfile, String> {}

@Repository()
abstract class AccountRepository extends JetleafRepository<Account, AccountId> {}

@Repository()
abstract class LifecycleRepository extends JetleafRepository<LifecycleRecord, String> {}

@Repository()
abstract class NamedRecordRepository extends JetleafRepository<NamedRecord, String> {}

@Repository()
abstract class CustomGeneratedRepository extends JetleafRepository<CustomGenerated, String> {}

@Repository()
abstract class SoftRecordRepository extends JetleafRepository<SoftRecord, String> {}

@Repository()
abstract class AnimalRepository extends JetleafRepository<Animal, String> {}

@Repository()
abstract class DogRepository extends JetleafRepository<Dog, String> {}

@Repository()
abstract class ConvertedRecordRepository extends JetleafRepository<ConvertedRecord, String> {}

@Repository()
abstract class TicketRepository extends JetleafRepository<Ticket, String> {}
