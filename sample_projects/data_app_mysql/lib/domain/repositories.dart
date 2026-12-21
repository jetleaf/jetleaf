// sample_projects/data_app_mysql/lib/domain/repositories.dart

import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_data/jetleaf_data.dart';

import './entities.dart';

/// Covers: [NoRepositoryPod] - a shared base that must not become a pod.
@NoRepositoryPod()
abstract class BaseAppRepository<T, ID> extends JetleafRepository<T, ID> {
  Future<List<T>> findTop10ByOrderByIdDesc();
}

/// The rich repository: derived queries, declared native/JQL queries,
/// modifying queries and advanced annotations.
///
/// Covers: [Repository], [Query], [Param], [Modifying], [Lock], [EntityGraph],
/// [QueryHint], [QueryHints].
@Repository()
abstract class AppUserRepository extends BaseAppRepository<AppUser, String> {
  // -- derived queries --------------------------------------------------------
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

  Future<List<AppUser>> findByEmailAndAgeGreaterThan(String email, int age);

  Future<List<AppUser>> findByEmailOrDisplayName(String email, String displayName);

  Future<AppUser?> findTopByOrderByAgeDesc();

  Future<List<AppUser>> findTop3ByOrderByAgeDesc();

  Future<int> countByAgeGreaterThan(int age);

  Future<bool> existsByEmail(String email);

  Future<int> deleteByEmail(String email);

  Future<Page<AppUser>> findByAgeGreaterThan(int age, Pageable pageable);

  Future<Slice<AppUser>> findByAgeLessThan(int age, Pageable pageable);

  Future<List<AppUser>> findByAgeLessThanEqual(int age, Sort sort);

  // -- declared queries -------------------------------------------------------
  @Query('SELECT * FROM app_users WHERE email_address = :email', nativeQuery: true)
  Future<AppUser?> findNativeByEmail(@Param('email') String email);

  @Query('SELECT * FROM app_users WHERE email_address = :email', nativeQuery: true)
  Future<List<AppUser>> findNativeListByEmail(@Param('email') String email);

  @Query('SELECT u FROM AppUser u WHERE u.email = :email')
  Future<List<AppUser>> findJqlByEmail(@Param('email') String email);

  @Query('SELECT u FROM AppUser u WHERE u.age > :age ORDER BY u.age DESC')
  Future<List<AppUser>> findJqlOlderThanOrdered(@Param('age') int age);

  @Query('SELECT COUNT(u) FROM AppUser u WHERE u.age >= :age')
  Future<int> countJqlByAge(@Param('age') int age);

  @Modifying(clearAutomatically: true)
  @Query('UPDATE AppUser u SET u.age = :age WHERE u.email = :email')
  Future<int> updateAge(@Param('age') int age, @Param('email') String email);

  @Modifying(flushAutomatically: true)
  @Query('DELETE FROM AppUser u WHERE u.email = :email')
  Future<int> deleteJqlByEmail(@Param('email') String email);

  // -- advanced annotations (declaration level) -------------------------------
  @Lock(LockModeType.pessimisticWrite)
  @Query('SELECT u FROM AppUser u WHERE u.id = :id')
  Future<AppUser?> findForUpdate(@Param('id') String id);

  @EntityGraph(attributePaths: ['profile', 'lines'])
  @Query('SELECT u FROM AppUser u WHERE u.email = :email')
  Future<AppUser?> findWithGraph(@Param('email') String email);

  @QueryHint(name: 'jakarta.persistence.lock.timeout', value: '5000')
  @QueryHints([QueryHint(name: 'jakarta.persistence.query.timeout', value: '1000')])
  @Query('SELECT u FROM AppUser u')
  Future<List<AppUser>> findHinted();
}

/// Covers: [Procedure] and [Lock] at declaration level. Kept off a pod so a
/// stored procedure never has to exist in the recorder.
@NoRepositoryPod()
abstract class ProcedureRepository {
  @Procedure(procedureName: 'count_users')
  Future<int> countUsers();
}

@Repository()
abstract class ProfileRepository extends JetleafRepository<AppProfile, String> {}

@Repository()
abstract class AccountRepository extends JetleafRepository<Account, AccountId> {}

@Repository()
abstract class LifecycleRepository extends JetleafRepository<LifecycleRecord, String> {}

@Repository()
abstract class CustomGeneratedRepository extends JetleafRepository<CustomGenerated, String> {}

@Repository()
abstract class SoftRecordRepository extends JetleafRepository<SoftRecord, String> {}

@Repository()
abstract class CustomSoftRecordRepository extends JetleafRepository<CustomSoftRecord, String> {}

@Repository()
abstract class AnimalRepository extends JetleafRepository<Animal, String> {}

@Repository()
abstract class ConvertedRecordRepository extends JetleafRepository<ConvertedRecord, String> {}

@Repository()
abstract class LazyParentRepository extends JetleafRepository<LazyParent, String> {}

@Repository()
abstract class TaggedRecordRepository extends JetleafRepository<TaggedRecord, String> {}

@Repository()
abstract class SequenceRecordRepository extends JetleafRepository<SequenceRecord, int> {}

@Repository()
abstract class SnowflakeRecordRepository extends JetleafRepository<SnowflakeRecord, int> {}

@Repository()
abstract class EventRecordRepository extends JetleafRepository<EventRecord, String> {}

@Repository()
abstract class NamedRecordRepository extends JetleafRepository<NamedRecord, String> {
  Future<List<NamedRecord>> findByLabel(String label);
}

/// Covers: [RepositoryDefinition] - a minimal repository that does not extend
/// the typed CRUD base.
@RepositoryDefinition(AppProfile, String)
abstract class ProfileReader {
  Future<AppProfile?> findById(String id);

  Future<List<AppProfile>> findByBioContaining(String value);
}
