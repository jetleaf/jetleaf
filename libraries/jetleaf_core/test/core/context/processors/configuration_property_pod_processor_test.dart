import 'package:jetleaf_core/context.dart';
import 'package:jetleaf_core/src/core/annotations/configuration.dart';
import 'package:jetleaf_core/src/core/context/processors/configuration_property_pod_processor.dart';
import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/property.dart' as env;
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';
import 'package:test/test.dart';
import '../../../lang/meta/test_data.dart' show ensureTestAotRegisteredSync;


@ConfigurationProperty(prefix: "server")
final class ServerProperties {
  final String user;
  final String host;
  final int port;

  ServerProperties(this.host, this.port, this.user);
}

@ConfigurationProperty(prefix: "server")
final class LateServerProperties {
  late String user;
  late String host;
  late int port;

  LateServerProperties();
}

final class NestedUser {
  final String name;
  final int age;
  NestedUser(this.name, this.age);
}

@ConfigurationProperty(prefix: "server")
final class NestedServerProperties {
  final String host;
  final int port;
  final NestedUser admin;

  NestedServerProperties(this.host, this.port, this.admin);
}

final class LateNestedUser {
  late String name;
  late int age;
  LateNestedUser();
}

@ConfigurationProperty(prefix: "server")
final class LateNestedServerProperties {
  late String host;
  late int port;
  late LateNestedUser admin;

  LateNestedServerProperties();
}

@ConfigurationProperty(prefix: "infra")
final class InfrastructureServerProperties {
  final String host;
  final int port;

  InfrastructureServerProperties(this.host, this.port);
}

@ConfigurationProperty(prefix: "binder")
final class BinderTargetProperties {
  late String host;
  late int port;

  BinderTargetProperties();
}

final class PlainInfrastructurePod {
  String? host;

  PlainInfrastructurePod();
}

final class MainClass {}

class TestPodRegistrar implements PodRegistrar {
  bool registered = false;
  final Map<String, (Class, DesignRole?)> _pods = {};

  @override
  void register(PodRegistry registry, Environment env) {
    registered = true;

    for (final entry in _pods.entries) {
      final role = entry.value.$2;
      registry.registerPod(
        entry.value.$1,
        name: entry.key,
        customizer: role == null ? null : (spec) => spec.withDesignRole(role),
      );
    }
  }

  void add(String name, Class definition, {DesignRole? role}) {
    _pods[name] = (definition, role);
  }
}

final class MockApplicationContext extends AnnotationConfigApplicationContext {
  MockApplicationContext() {
    setApplicationStartup(DefaultApplicationStartup());
    setMainApplicationClass(Class<MainClass>());
    setApplicationEventBus(SimpleApplicationEventBus(this));
    prepareSetup();
  }
}

@JetleafTest()
void main() {
  ensureTestAotRegisteredSync();
  late MockApplicationContext context;
  final registrar = TestPodRegistrar();

  setUpAll(() async {
    context = MockApplicationContext();

    return Future<void>.value();
  });

  // MockApplicationContext context = MockApplicationContext();

  group("Constructor-Aware Processing", () {
    test("should be able to build a class using environment", () async {
      final environment = context.getEnvironment() as GlobalEnvironment;
      environment.getPropertySources().addLast(env.MapPropertySource("test", {
        "server.user": "frank",
        "server.host": "localhost",
        "server.port": 8080
      }));

      context.setEnvironment(environment);

      final type = Class<ServerProperties>();
      registrar.add("serverProperties", type);
      context.register(registrar);

      final processor = ConfigurationPropertyPodProcessor();
      processor.setEnvironment(environment);
      processor.setPodFactory(context);
      context.addPodProcessor(processor);

      // Let's try to access ServerProperties
      final property = await context.get(type);
      expect(property.host, "localhost");
      expect(property.port, 8080);
      expect(property.user, "frank");
    });
  });

  group("Field-Aware Processing", () {
    test("should be able to build a class using late fields", () async {
      final environment = context.getEnvironment() as GlobalEnvironment;
      environment.getPropertySources().addLast(env.MapPropertySource("test", {
        "server.user": "frank",
        "server.host": "localhost",
        "server.port": 8080
      }));

      context.setEnvironment(environment);

      final type = Class<LateServerProperties>();
      registrar.add("lateServerProperties", type);
      context.register(registrar);

      final processor = ConfigurationPropertyPodProcessor();
      processor.setEnvironment(environment);
      processor.setPodFactory(context);
      context.addPodProcessor(processor);

      // Let's try to access LateServerProperties
      final property = await context.get(type);
      expect(property.host, "localhost");
      expect(property.port, 8080);
      expect(property.user, "frank");
    });
  });

  group("Nested Configuration Processing", () {
    test("should be able to build a nested class using environment (Final Fields)", () async {
      final environment = context.getEnvironment() as GlobalEnvironment;
      environment.getPropertySources().addLast(env.MapPropertySource("test", {
        "server.host": "localhost",
        "server.port": 8080,
        "server.admin.name": "admin",
        "server.admin.age": 30
      }));

      context.setEnvironment(environment);

      final type = Class<NestedServerProperties>();
      registrar.add("nestedServerProperties", type);
      context.register(registrar);

      final processor = ConfigurationPropertyPodProcessor();
      processor.setEnvironment(environment);
      processor.setPodFactory(context);
      context.addPodProcessor(processor);

      final property = await context.get(type);
      expect(property.host, "localhost");
      expect(property.port, 8080);
      expect(property.admin.name, "admin");
      expect(property.admin.age, 30);
    });

    test("should be able to build a nested class using environment (Late Fields)", () async {
      final environment = context.getEnvironment() as GlobalEnvironment;
      environment.getPropertySources().addLast(env.MapPropertySource("test", {
        "server.host": "localhost",
        "server.port": 8080,
        "server.admin.name": "admin",
        "server.admin.age": 30
      }));

      context.setEnvironment(environment);

      final type = Class<LateNestedServerProperties>();
      registrar.add("lateNestedServerProperties", type);
      context.register(registrar);

      final processor = ConfigurationPropertyPodProcessor();
      processor.setEnvironment(environment);
      processor.setPodFactory(context);
      context.addPodProcessor(processor);

      final property = await context.get(type);
      expect(property.host, "localhost");
      expect(property.port, 8080);
      expect(property.admin.name, "admin");
      expect(property.admin.age, 30);
    });
  });

  group("Infrastructure Pods", () {
    test("should bind final @ConfigurationProperty fields on an infrastructure pod", () async {
      final environment = context.getEnvironment() as GlobalEnvironment;
      environment.getPropertySources().addLast(env.MapPropertySource("infra", {
        "infra.host": "infra-host",
        "infra.port": 9090
      }));

      context.setEnvironment(environment);

      registrar.add(
        "infrastructureServerProperties",
        Class<InfrastructureServerProperties>(),
        role: DesignRole.INFRASTRUCTURE,
      );
      context.register(registrar);

      final processor = ConfigurationPropertyPodProcessor();
      processor.setEnvironment(environment);
      processor.setPodFactory(context);
      context.addPodProcessor(processor);

      final property = await context.get(Class<InfrastructureServerProperties>());
      expect(property.host, "infra-host");
      expect(property.port, 9090);
    });

    test("should not bind a non-annotated infrastructure pod", () async {
      final environment = context.getEnvironment() as GlobalEnvironment;
      environment.getPropertySources().addLast(env.MapPropertySource("plain", {
        "plain.host": "should-not-bind"
      }));

      context.setEnvironment(environment);

      registrar.add(
        "plainInfrastructurePod",
        Class<PlainInfrastructurePod>(),
        role: DesignRole.INFRASTRUCTURE,
      );
      context.register(registrar);

      final processor = ConfigurationPropertyPodProcessor();
      processor.setEnvironment(environment);
      processor.setPodFactory(context);
      context.addPodProcessor(processor);

      final pod = await context.get(Class<PlainInfrastructurePod>());
      expect(pod.host, isNull);
    });
  });

  group("ConfigurationPropertiesBinder", () {
    test("should bind an instance a factory method constructed itself", () async {
      final environment = context.getEnvironment() as GlobalEnvironment;
      environment.getPropertySources().addLast(env.MapPropertySource("binder", {
        "binder.host": "binder-host",
        "binder.port": 7070
      }));

      context.setEnvironment(environment);

      final binder = ConfigurationPropertiesBinder();
      binder.setEnvironment(environment);
      binder.setPodFactory(context);

      final bound = await binder.bind(BinderTargetProperties(), Class<BinderTargetProperties>());
      expect(bound.host, "binder-host");
      expect(bound.port, 7070);
    });
  });
}