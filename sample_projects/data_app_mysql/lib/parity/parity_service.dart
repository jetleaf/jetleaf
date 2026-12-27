// sample_projects/data_app_mysql/lib/parity/parity_service.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/mysql.dart';

import '../domain/repositories.dart';
import '../services/user_service.dart';
import '../support/parity.dart';
import '../support/parity_env.dart';
import '../support/recording_database_client.dart';
import './cache_checks.dart';
import './configuration_checks.dart';
import './dialect_checks.dart';
import './entity_checks.dart';
import './event_callback_checks.dart';
import './marker_checks.dart';
import './migration_checks.dart';
import './paging_checks.dart';
import './repository_checks.dart';
import './tenancy_checks.dart';
import './transaction_checks.dart';

/// Runs the parity suites inside the Jetleaf container and reports a summary.
@Service()
class ParityService {
  final RecordingDatabaseClient _client;
  final DatabaseDialect _dialect;
  final EntityMetadataRegistry _metadataRegistry;
  final TypeConverterRegistry _converterRegistry;
  final DialectRegistry _dialectRegistry;
  final ConnectionPool _pool;
  final PlatformTransactionManager _transactionManager;

  final AppUserRepository _users;
  final ProfileRepository _profiles;
  final AccountRepository _accounts;
  final LifecycleRepository _lifecycles;
  final CustomGeneratedRepository _customGenerated;
  final SoftRecordRepository _softRecords;
  final CustomSoftRecordRepository _customSoftRecords;
  final AnimalRepository _animals;
  final ConvertedRecordRepository _converted;
  final LazyParentRepository _lazyParents;
  final TaggedRecordRepository _tagged;
  final SequenceRecordRepository _sequences;
  final SnowflakeRecordRepository _snowflakes;
  final EventRecordRepository _events;
  final NamedRecordRepository _named;

  final UserService _userService;

  ParityService(
    this._client,
    this._dialect,
    this._metadataRegistry,
    this._converterRegistry,
    this._dialectRegistry,
    this._pool,
    this._transactionManager,
    this._users,
    this._profiles,
    this._accounts,
    this._lifecycles,
    this._customGenerated,
    this._softRecords,
    this._customSoftRecords,
    this._animals,
    this._converted,
    this._lazyParents,
    this._tagged,
    this._sequences,
    this._snowflakes,
    this._events,
    this._named,
    this._userService,
  );

  /// Executes every suite and returns the process exit code.
  Future<int> run() async {
    final parity = Parity();
    final stopwatch = Stopwatch()..start();

    _client.reset();
    final env = ParityEnv(
      client: _client,
      dialect: _dialect as MySqlDialect,
      metadata: _metadataRegistry,
      converters: _converterRegistry,
      dialectRegistry: _dialectRegistry,
      pool: _pool,
      transactionManager: _transactionManager,
      users: _users,
      profiles: _profiles,
      accounts: _accounts,
      lifecycles: _lifecycles,
      customGenerated: _customGenerated,
      softRecords: _softRecords,
      customSoftRecords: _customSoftRecords,
      animals: _animals,
      converted: _converted,
      lazyParents: _lazyParents,
      tagged: _tagged,
      sequences: _sequences,
      snowflakes: _snowflakes,
      events: _events,
      named: _named,
      userService: _userService,
    );

    await runDialectChecks(parity, env.dialect, _metadataRegistry);
    await runEntityMappingChecks(parity, env);
    await runEntityLifecycleChecks(parity, env);
    await runRepositoryChecks(parity, env);
    await runDerivedQueryChecks(parity, env);
    await runDeclaredQueryChecks(parity, env);
    await runPagingChecks(parity, env);
    await runTransactionChecks(parity, env);
    await runCacheChecks(parity, env);
    await runTenancyChecks(parity, env);
    await runMarkerChecks(parity, env);
    await runEventAndCallbackChecks(parity, env);
    await runMigrationChecks(parity, env);
    await runConfigurationChecks(parity, env);

    stopwatch.stop();
    parity.printSummary(elapsed: stopwatch.elapsed);
    return parity.success ? 0 : 1;
  }
}