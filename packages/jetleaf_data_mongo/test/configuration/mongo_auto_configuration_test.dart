// test/configuration/mongo_auto_configuration_test.dart

import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_mongo/mongo.dart';
import 'package:test/test.dart';

import '../support/fake_database_client.dart';

void main() {
  test('MongoAutoConfiguration registers a MongoTemplate over the client', () {
    final client = FakeDatabaseClient();
    final configuration = MongoAutoConfiguration();

    final template = configuration.mongoTemplate(client);

    expect(template, isA<MongoTemplate>());
    expect(template.getClient(), same(client));
  });

  test('Mongo pod names are owned by the Mongo configuration', () {
    expect(MongoAutoConfiguration.NAME, 'jetleaf.data.mongo.configuration');
    expect(MongoAutoConfiguration.MONGO_TEMPLATE_POD_NAME, 'jetleaf.data.mongoTemplate');
    expect(
      MongoAutoConfiguration.MONGO_DIALECT_CONTRIBUTOR_POD_NAME,
      'jetleaf.data.mongoDialectContributor',
    );
  });

  test('MongoAutoConfiguration exposes the dialect contributor as a pod', () {
    final contributor = MongoAutoConfiguration().mongoDialectContributor();

    expect(contributor, isA<MongoDialectContributor>());
  });

  test('creating the configuration registers the mongo package name', () {
    DataPackageNames.register('data_mongo', 'cleared_for_test');

    MongoAutoConfiguration();

    expect(DataPackageNames.get('data_mongo'), DataPackageNames.DATA_MONGO);
  });

  test('MongoDialectContributor registers the mongo dialect and package name', () {
    DataPackageNames.register('data_mongo', 'cleared_for_test');
    final registry = DefaultDialectRegistry();

    const MongoDialectContributor().contribute(registry);

    expect(registry.getDialect('mongodb'), isNotNull);
    expect(registry.getDialect('mongo'), isNotNull);
    expect(DataPackageNames.get('data_mongo'), DataPackageNames.DATA_MONGO);
  });
}