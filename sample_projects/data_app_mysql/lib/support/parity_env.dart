// sample_projects/data_app_mysql/lib/support/parity_env.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/mysql.dart';

import '../domain/repositories.dart';
import '../services/user_service.dart';
import './recording_database_client.dart';

/// Everything the parity suites share, resolved once by the container.
final class ParityEnv {
  final RecordingDatabaseClient client;
  final MySqlDialect dialect;
  final EntityMetadataRegistry metadata;
  final TypeConverterRegistry converters;
  final DialectRegistry dialectRegistry;
  final ConnectionPool pool;
  final PlatformTransactionManager transactionManager;

  final AppUserRepository users;
  final ProfileRepository profiles;
  final AccountRepository accounts;
  final LifecycleRepository lifecycles;
  final CustomGeneratedRepository customGenerated;
  final SoftRecordRepository softRecords;
  final CustomSoftRecordRepository customSoftRecords;
  final AnimalRepository animals;
  final ConvertedRecordRepository converted;
  final LazyParentRepository lazyParents;
  final TaggedRecordRepository tagged;
  final SequenceRecordRepository sequences;
  final SnowflakeRecordRepository snowflakes;
  final EventRecordRepository events;
  final NamedRecordRepository named;

  final UserService userService;

  ParityEnv({
    required this.client,
    required this.dialect,
    required this.metadata,
    required this.converters,
    required this.dialectRegistry,
    required this.pool,
    required this.transactionManager,
    required this.users,
    required this.profiles,
    required this.accounts,
    required this.lifecycles,
    required this.customGenerated,
    required this.softRecords,
    required this.customSoftRecords,
    required this.animals,
    required this.converted,
    required this.lazyParents,
    required this.tagged,
    required this.sequences,
    required this.snowflakes,
    required this.events,
    required this.named,
    required this.userService,
  });
}