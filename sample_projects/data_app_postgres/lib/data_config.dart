// sample_projects/data_app_postgres/lib/data_config.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/postgres.dart';

import 'support/recording_database_client.dart';

/// Infrastructure pods for the PostgreSQL-dialect parity app.
///
/// The "database" is a deterministic recorder: it validates and records the SQL
/// the PostgreSQL dialect renders, and answers from in-memory tables. No
/// PostgreSQL server is required or contacted.
@Configuration()
class DataConfig {
  /// The recorder shared by the pool, the repositories and the parity checks.
  static final RecordingDatabaseClient client = _seed(RecordingDatabaseClient());

  static RecordingDatabaseClient _seed(RecordingDatabaseClient client) {
    client
      ..seed('app_users', [
        {
          'id': 'u-1',
          'email_address': 'ada@example.com',
          'display_name': 'Ada Lovelace',
          'age': 36,
          'created_at': '2024-01-01T00:00:00.000Z',
          'updated_at': '2024-01-02T00:00:00.000Z',
          'created_by': 'container',
          'updated_by': 'container',
          'version': 1,
          'city': 'London',
          'zip_code': 'N1',
          'tenant_id': 'acme',
        },
        {
          'id': 'u-2',
          'email_address': 'grace@example.com',
          'display_name': 'Grace Hopper',
          'age': 45,
          'created_at': '2024-02-01T00:00:00.000Z',
          'updated_at': '2024-02-02T00:00:00.000Z',
          'created_by': 'container',
          'updated_by': 'container',
          'version': 1,
          'city': 'New York',
          'zip_code': '10001',
          'tenant_id': 'acme',
        },
      ])
      ..seed('app_profiles', [
        {'id': 'p-1', 'bio': 'Mathematician'},
      ])
      ..seed('order_lines', [
        {'id': 'l-1', 'user_id': 'u-1', 'sku': 'SKU-1'},
      ])
      ..seed('accounts', [
        {'tenant': 'acme', 'number': 'A-1', 'balance': 100},
      ])
      ..seed('lifecycle_records', [
        {'id': 'lc-1', 'stage': 'initial'},
      ])
      ..seed('named_records', [
        {'id': 'n-1', 'label': 'alpha'},
        {'id': 'n-2', 'label': 'beta'},
      ])
      ..seed('soft_records', [
        {'id': 's-1', 'name': 'kept', 'deleted': false},
        {'id': 's-2', 'name': 'gone', 'deleted': true},
      ])
      ..seed('animals', [
        {'id': 'a-1', 'species': 'canine'},
      ])
      ..seed('dogs', [
        {'id': 'd-1', 'species': 'canine', 'breed': 'corgi'},
      ])
      ..seed('converted_records', [
        {'id': 'c-1', 'priority': 'high', 'day': '2024-03-01', 'payload': 'long text', 'handle': 'MIXED'},
      ])
      ..seed('custom_generated', [
        {'id': 'trace-custom_generated', 'token': 'token-insert'},
      ])
      ..seed('eventful_records', [
        {'id': 'e-1', 'label': 'first'},
      ])
      ..seed('user_tags', [
        {'user_id': 'u-1', 'tag': 'mathematics'},
      ])
      ..seed('shipping_records', [
        {'id': 'sh-1', 'ship_city': 'Berlin', 'ship_zip': '10115'},
      ])
      ..seed('stamped_records', [
        {'id': 'st-1', 'stamp': 'loaded'},
      ])
      ..seed('authors', [
        {'id': 'au-1', 'name': 'Ada'},
      ])
      ..seed('books', [
        {'id': 'bk-1', 'title': 'Notes'},
      ])
      ..seed('author_books', [
        {'author_id': 'au-1', 'book_id': 'bk-1'},
      ])
      ..seed('counters', [
        {'id': 1, 'value': 10},
      ]);
    client.takeSnapshot();
    return client;
  }

  /// Exposes the recorder through the configuration for parity checks.
  static RecordingDatabaseClient get recorder => client;

  /// The PostgreSQL dialect under test.
  @Pod()
  DatabaseDialect databaseDialect() => const PostgreSqlDialect();

  /// The pool the transaction manager and repositories lease from.
  @Pod()
  ConnectionFactory connectionFactory() => DefaultConnectionPool(clientFactory: () async => client);

  /// Supplies the auditor used by `@CreatedBy` / `@LastModifiedBy`.
  @Pod()
  AuditorAware<String> auditorAware() => const _AppAuditor();
}

final class _AppAuditor implements AuditorAware<String> {
  const _AppAuditor();

  @override
  String? getCurrentAuditor() => 'container';
}