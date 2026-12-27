// sample_projects/data_app_mongo/lib/domain/repositories.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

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

  Future<List<AppUser>> findByDisplayNameContainingIgnoreCase(String value);

  Future<List<AppUser>> findByDisplayNameLike(String value);

  Future<List<AppUser>> findByDisplayNameNotLike(String value);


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

  /// Declared JQL query. Document dialects cannot execute declared queries
  /// (they are rendered as SQL), so the app asserts the documented behavior.
  @Query('SELECT u FROM AppUser u WHERE u.email = :email')
  Future<List<AppUser>> findJqlByEmail(@Param('email') String email);

  /// Native query path: a JSON document envelope.
  @Query('{ "filter": { "email_address": :email } }', nativeQuery: true)
  Future<AppUser?> findNativeByEmail(@Param('email') String email);

  /// Modifying query path.
  @Modifying(clearAutomatically: true)
  @Query('UPDATE AppUser u SET u.age = :age WHERE u.email = :email')
  Future<int> updateAge(@Param('age') int age, @Param('email') String email);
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
abstract class AnimalRepository extends JetleafRepository<Animal, String> {}

@Repository()
abstract class DogRepository extends JetleafRepository<Dog, String> {}

@Repository()
abstract class OrderLineRepository extends JetleafRepository<OrderLine, String> {}

@Repository()
abstract class ConvertedRecordRepository extends JetleafRepository<ConvertedRecord, String> {}

@Repository()
abstract class NamedRecordRepository extends JetleafRepository<NamedRecord, String> {
  Future<List<NamedRecord>> findByLabel(String label);

  /// Resolves `@NamedQuery(name: 'NamedRecord.byLabel')` by convention.
  Future<List<NamedRecord>> byLabel(String label);
}

@Repository()
abstract class SupportTicketRepository extends JetleafRepository<SupportTicket, String> {}

@Repository()
abstract class MongoSessionRepository extends JetleafRepository<MongoSession, String> {
  Future<List<MongoSession>> findByUserId(String userId);

  /// Tailable-cursor stream: the proxy routes it to the client's tailable
  /// cursor instead of a finite find.
  @Tailable()
  Stream<MongoSession> findByTitle(String title);

  Future<List<MongoSession>> findByToken(String token);
}

/// A repository declared through the marker instead of a typed base class.
@Repository()
@RepositoryDefinition(AppUser, String)
abstract class AppUserReader {
  Future<List<AppUser>> findByAgeGreaterThanEqual(int age);
}