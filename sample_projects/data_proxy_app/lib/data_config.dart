import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data/sqlite.dart';

import './recording_database_client.dart';
import './repository_settings.dart';

@Configuration()
class DataConfig {
  /// The recording client shared by every repository call.
  final RecordingDatabaseClient client = RecordingDatabaseClient(
    rowsByTable: const {
      'users': [
        {
          'id': 1,
          'email_address': 'ada@example.com',
          'name': 'Ada',
          'active': 1,
          'age': 36,
          'address_id': 1,
        },
      ],
      'addresses': [
        {
          'id': 1,
          'city': 'London',
        },
      ],
      'accounts': [
        {
          'id': 'acc-1',
          'account_email': 'account@example.com',
          'active': 1,
        },
      ],
    },
  );

  @Pod()
  DatabaseClient databaseClient() => client;

  @Pod()
  DatabaseDialect databaseDialect() => const SqliteDialect();

  @Pod()
  RepositorySettings repositorySettings() => const RepositorySettings('runtime');

  @Pod()
  ConnectionFactory connectionFactory() =>
      DefaultConnectionPool(clientFactory: () async => client);
}