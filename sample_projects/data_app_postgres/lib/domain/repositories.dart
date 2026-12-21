// sample_projects/data_app_postgres/lib/domain/repositories.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import './entities.dart';
import './projections.dart';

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

  Future<Set<AppUser>> findByDisplayNameIsNotNull();

  Future<Iterable<AppUser>> findByCreatedByIsNotNull();

  /// DTO projection: the return type is a plain class.
  Future<UserSummary> getByAge(int age);

  /// Interface projection: the return type is an interface.
  Future<UserView> getByDisplayName(String displayName);

  /// Streamed result.
  Stream<AppUser> findByEmailIsNotNull();

  @Query('SELECT * FROM app_users WHERE email_address = :email', nativeQuery: true)
  Future<AppUser?> findNativeByEmail(@Param('email') String email);

  @Query('SELECT u FROM AppUser u WHERE u.email = :email')
  Future<List<AppUser>> findJqlByEmail(@Param('email') String email);

  @Modifying(clearAutomatically: true)
  @Query('UPDATE AppUser u SET u.age = :age WHERE u.email = :email')
  Future<int> updateAge(@Param('age') int age, @Param('email') String email);

  @QueryHint(name: 'org.hibernate.timeout', value: '30')
  @Lock(LockModeType.pessimisticWrite)
  @EntityGraph(attributePaths: ['profile'])
  @Query('SELECT u FROM AppUser u WHERE u.id = :id')
  Future<AppUser?> findWithHints(@Param('id') String id);
}

@Repository()
abstract class ProfileRepository extends JetleafRepository<AppProfile, String> {}

@Repository()
abstract class AccountRepository extends JetleafRepository<Account, AccountId> {}

@Repository()
abstract class LifecycleRepository extends JetleafRepository<LifecycleRecord, String> {
  Future<Iterable<LifecycleRecord>> findByStageIsNotNull();
}

@Repository()
abstract class CustomGeneratedRepository extends JetleafRepository<CustomGenerated, String> {}

@Repository()
abstract class SoftRecordRepository extends JetleafRepository<SoftRecord, String> {
  Future<Set<SoftRecord>> findByNameIsNotNull();
}

@Repository()
abstract class AnimalRepository extends JetleafRepository<Animal, String> {}

@Repository()
abstract class ConvertedRecordRepository extends JetleafRepository<ConvertedRecord, String> {}

@Repository()
abstract class EventfulRecordRepository extends JetleafRepository<EventfulRecord, String> {}

@Repository()
abstract class NamedRecordRepository extends JetleafRepository<NamedRecord, String> {
  Future<NamedRecord?> findByLabel(String label);
}

/// Minimal repository declared only through [RepositoryDefinition].
@RepositoryDefinition(NamedRecord, String)
abstract class NamedRecordReader {
  Future<NamedRecord?> findByLabel(String label);
}

@Repository()
abstract class ShippingRecordRepository extends JetleafRepository<ShippingRecord, String> {}

@Repository()
abstract class StampedRecordRepository extends JetleafRepository<StampedRecord, String> {}

@Repository()
abstract class BookAuthorRepository extends JetleafRepository<BookAuthor, String> {}

@Repository()
abstract class BookRepository extends JetleafRepository<Book, String> {}

@Repository()
abstract class CounterRepository extends JetleafRepository<Counter, int> {}
