// sample_projects/data_app_mongo/lib/data_config.dart

import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';

import 'support/recording_aggregation_executor.dart';
import 'support/recording_document_client.dart';

/// Infrastructure pods for a MongoDB-document-dialect application.
///
/// The driver is [RecordingDocumentClient]: a deterministic in-memory document
/// store, not a live MongoDB connection. See README.md.
@Configuration()
class DataConfig {
  /// One shared in-memory store for the whole application, so every pool lease
  /// and every repository sees the same data.
  static final RecordingDocumentClient client = RecordingDocumentClient();

  @Pod()
  DatabaseDialect databaseDialect() => const MongoDialect();

  @Pod()
  ConnectionPool connectionPool() =>
      DefaultConnectionPool(clientFactory: () async => client);

  @Pod()
  AuditorAware<String> auditorAware() => const _AppAuditor();

  @Pod()
  MongoAggregationExecutor mongoAggregationExecutor() => const RecordingAggregationExecutor();
}

/// Supplies the audit principal stamped into `@CreatedBy`/`@LastModifiedBy`.
final class _AppAuditor implements AuditorAware<String> {
  const _AppAuditor();

  @override
  String? getCurrentAuditor() => 'container';
}