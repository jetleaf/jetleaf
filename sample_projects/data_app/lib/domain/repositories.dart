// sample_projects/data_app/lib/domain/repositories.dart

import 'package:jetleaf_data/jetleaf_data.dart';

import './entities.dart';

/// Base repository that must not be instantiated on its own.
@NoRepositoryPod()
abstract class BaseAppRepository<T, ID> extends JetleafRepository<T, ID> {
  Future<List<T>> findTop10ByOrderByIdDesc();
}

@Repository()
abstract class AppUserRepository extends BaseAppRepository<AppUser, String> {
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

  @Query('SELECT * FROM app_users WHERE email_address = :email', nativeQuery: true)
  Future<AppUser?> findNativeByEmail(@Param('email') String email);

  @Query('SELECT u FROM AppUser u WHERE u.email = :email')
  Future<List<AppUser>> findJqlByEmail(@Param('email') String email);

  @Modifying(clearAutomatically: true)
  @Query('UPDATE AppUser u SET u.age = :age WHERE u.email = :email')
  Future<int> updateAge(@Param('age') int age, @Param('email') String email);

  @Procedure(procedureName: 'refresh_user_stats')
  Future<int> refreshUserStats();
}

@Repository()
abstract class ProfileRepository extends JetleafRepository<AppProfile, String> {}

@RepositoryDefinition(AppProfile, String)
abstract class ProfileReader {
  Future<AppProfile?> findByBioContaining(String value);
}

@Repository()
abstract class AccountRepository extends JetleafRepository<Account, AccountId> {}

@Repository()
abstract class NamedRecordRepository extends JetleafRepository<NamedRecord, String> {
  Future<List<NamedRecord>> byLabel(String label);
}

@Repository()
abstract class LifecycleRepository extends JetleafRepository<LifecycleRecord, String> {}

@Repository()
abstract class CustomGeneratedRepository extends JetleafRepository<CustomGenerated, String> {}

@Repository()
abstract class SoftRecordRepository extends JetleafRepository<SoftRecord, String> {}

@Repository()
abstract class AnimalRepository extends JetleafRepository<Animal, String> {}

@Repository()
abstract class DogRepository extends JetleafRepository<Dog, String> {
  Future<List<Dog>> findByBreed(String breed);
}

@Repository()
abstract class VehicleRepository extends JetleafRepository<Vehicle, String> {}

@Repository()
abstract class CarRepository extends JetleafRepository<Car, String> {
  Future<List<Car>> findByModel(String model);
}

@Repository()
abstract class PaymentRepository extends JetleafRepository<Payment, String> {}

@Repository()
abstract class CardPaymentRepository extends JetleafRepository<CardPayment, String> {
  Future<List<CardPayment>> findByCardNumber(String cardNumber);
}