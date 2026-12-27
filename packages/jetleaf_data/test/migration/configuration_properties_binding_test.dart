// test/migration/configuration_properties_binding_test.dart
//
// Verifies that the data configuration classes are registered as direct pods
// and receive environment values through the configuration-property processor.
// It imports the generated test registry because binding inspects fields and
// constructors reflectively.

import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/convert.dart';
import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:jetleaf_core/property.dart';
import 'package:jetleaf_core/src/core/context/processors/configuration_property_pod_processor.dart';
import 'package:jetleaf_data/jetleaf_data.dart';
import 'package:jetleaf_data_sql/jetleaf_data_sql.dart';
import 'package:test/test.dart';

import 'package:jetleaf_data/_jetleaf/test/registry.g.dart' show registerTestGeneratedArtifacts;

final class _MainClass {}

/// Minimal application context with the annotation processing infrastructure
/// prepared, mirroring the core processor tests.
final class _BindingContext extends AnnotationConfigApplicationContext {
  _BindingContext() {
    setApplicationStartup(DefaultApplicationStartup());
    setMainApplicationClass(Class<_MainClass>());
    setApplicationEventBus(SimpleApplicationEventBus(this));
    prepareSetup();
  }
}

/// Boots a context with the generated pods, [properties] in the environment and
/// the configuration-property processor installed.
Future<_BindingContext> _boot(Map<String, Object> properties) async {
  final context = _BindingContext();
  final environment = context.getEnvironment() as GlobalEnvironment;
  environment.getPropertySources().addLast(MapPropertySource('test', properties));
  context.setEnvironment(environment);

  await registerTestGeneratedArtifacts(context.getPodFactory() as DefaultListablePodFactory);

  final processor = ConfigurationPropertyPodProcessor();
  processor.setEnvironment(environment);
  processor.setPodFactory(context);
  context.addPodProcessor(processor);

  return context;
}

void main() {
  registerTestGeneratedArtifacts();

  group('direct pod registration', () {
    test('registers exactly one pod for each configuration-properties class', () async {
      final context = await _boot({});

      final migrations = await context.getPodsOf<MigrationProperties>(MigrationProperties.CLASS, allowEagerInit: true);
      final sqlInits = await context.getPodsOf<SqlInitProperties>(SqlInitProperties.CLASS, allowEagerInit: true);

      expect(migrations, hasLength(1));
      expect(migrations.keys.single, 'migrationProperties');
      expect(sqlInits, hasLength(1));
      expect(sqlInits.keys.single, 'sqlInitProperties');
    });
  });

  group('processors', () {
    test('binds MigrationProperties from the environment', () async {
      final context = await _boot({
        'jetleaf.data.migration.enabled': false,
        'jetleaf.data.migration.mode': 'validate',
        'jetleaf.data.migration.table': 'custom_history',
        'jetleaf.data.migration.schema': 'audit',
        'jetleaf.data.migration.locations': ['db/migrations', 'db/extra'],
        'jetleaf.data.migration.cherry-pick': ['1', '3'],
        'jetleaf.data.migration.placeholders': {'tenant': 'acme'},
        'jetleaf.data.migration.baseline-on-migrate': true,
        'jetleaf.data.migration.lock-retry-count': 7,
        'jetleaf.data.migration.target': '2',
      });

      final properties = await context.get(Class<MigrationProperties>());

      expect(properties.enabled, isFalse);
      expect(properties.mode, MigrationMode.validate);
      expect(properties.table, 'custom_history');
      expect(properties.schema, 'audit');
      expect(properties.locations, ['db/migrations', 'db/extra']);
      expect(properties.cherryPick, ['1', '3']);
      expect(properties.placeholders, {'tenant': 'acme'});
      expect(properties.baselineOnMigrate, isTrue);
      expect(properties.lockRetryCount, 7);
      expect(properties.target, '2');
    });

    test('binds SqlInitProperties from the environment', () async {
      final context = await _boot({
        'jetleaf.data.sql.init.mode': 'embedded',
        'jetleaf.data.sql.init.schema-locations': ['db/init/schema.sql'],
        'jetleaf.data.sql.init.data-locations': ['db/init/data.sql'],
        'jetleaf.data.sql.init.continue-on-error': true,
        'jetleaf.data.sql.init.platform': 'postgresql',
        'jetleaf.data.sql.init.embedded-databases': ['sqlite'],
        'jetleaf.data.sql.init.separator': ';;',
      });

      final properties = await context.get(Class<SqlInitProperties>());

      expect(properties.mode, SqlInitMode.embedded);
      expect(properties.schemaLocations, ['db/init/schema.sql']);
      expect(properties.dataLocations, ['db/init/data.sql']);
      expect(properties.continueOnError, isTrue);
      expect(properties.platform, 'postgresql');
      expect(properties.embeddedDatabases, ['sqlite']);
      expect(properties.separator, ';;');
      expect(properties.shouldRun('SQLite'), isTrue);
      expect(properties.shouldRun('postgresql'), isFalse);
    });
  });

  group('binder', () {
    late GlobalEnvironment environment;
    late ConfigurationPropertiesBinder binder;

    setUp(() {
      environment = GlobalEnvironment();
      final factory = DefaultListablePodFactory()..setConversionService(DefaultConversionService());
      binder = ConfigurationPropertiesBinder()
        ..setEnvironment(environment)
        ..setPodFactory(factory);
    });

    test('MigrationProperties receives environment values', () async {
      environment.getPropertySources().addLast(MapPropertySource('test', {
        'jetleaf.data.migration.enabled': false,
        'jetleaf.data.migration.mode': 'validate',
        'jetleaf.data.migration.table': 'custom_history',
        'jetleaf.data.migration.locations': ['db/migrations'],
      }));

      final properties = await binder.bind(MigrationProperties(), MigrationProperties.CLASS);

      expect(properties.enabled, isFalse);
      expect(properties.mode, MigrationMode.validate);
      expect(properties.table, 'custom_history');
      expect(properties.locations, ['db/migrations']);
    });

    test('SqlInitProperties receives environment values', () async {
      environment.getPropertySources().addLast(MapPropertySource('test', {
        'jetleaf.data.sql.init.enabled': false,
        'jetleaf.data.sql.init.mode': 'never',
        'jetleaf.data.sql.init.continue-on-error': true,
      }));

      final properties = await binder.bind(SqlInitProperties(), SqlInitProperties.CLASS);

      expect(properties.enabled, isFalse);
      expect(properties.mode, SqlInitMode.never);
      expect(properties.continueOnError, isTrue);
    });
  });
}
