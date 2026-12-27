import 'package:jetleaf_core/env.dart';
import 'package:jetleaf_core/lang.dart';
import 'package:jetleaf_core/pod.dart';

import '../../annotations/configuration.dart';
import '../../aware.dart';
import 'configuration_properties_binder.dart';

/// {@template configuration_property_pod_processor}
/// A specialized Jetleaf [PodSmartInstantiationProcessor] that binds environment
/// configuration values into pods annotated with [`@ConfigurationProperty`].
///
/// The [ConfigurationPropertyPodProcessor] enables **declarative configuration
/// binding** directly into strongly typed objects, supporting:
///
/// - **Nested object binding**: Automatically instantiates and populates nested
///   configuration classes recursively, allowing rich, hierarchical property
///   structures (e.g., `server.datasource.url` → `Server.datasource.url`).
/// - **Type-safe conversion**: Uses the Jetleaf conversion service from the
///   [ConfigurableListablePodFactory] to coerce string values into the correct
///   target types (e.g., `int`, `bool`, enums, or custom types).
/// - **Validation and error reporting**: Enforces property presence and type
///   correctness when `validate = true` is specified in the annotation.
/// - **Unknown property control**: Optionally ignores missing keys or logs
///   warnings based on `ignoreUnknownFields`.
/// - **Constructor binding**: Final fields are supplied through a matching
///   constructor; writable fields are populated afterwards.
///
/// The actual resolution and assignment live in
/// [ConfigurationPropertiesBinder], which is also available as a pod for
/// factory methods that build an object themselves.
///
/// ### Example
/// ```dart
/// @ConfigurationProperty(prefix: 'server', validate: true)
/// class ServerProperties {
///   late String host;
///   late int port;
///   SecurityProperties security = SecurityProperties();
/// }
///
/// @ConfigurationProperty(prefix: 'server.security')
/// class SecurityProperties {
///   late bool enabled;
///   late String mode;
/// }
/// ```
///
/// With environment variables:
/// ```properties
/// server.host=localhost
/// server.port=8080
/// server.security.enabled=true
/// server.security.mode=STRICT
/// ```
///
/// Jetleaf will automatically bind these into an instance of
/// `ServerProperties`, including its nested `SecurityProperties`.
///
/// {@endtemplate}
class ConfigurationPropertyPodProcessor extends PodSmartInstantiationProcessor implements EnvironmentAware, PodFactoryAware, PriorityOrdered {
  /// The binder that resolves environment values, converts them and writes
  /// them into fields or constructor arguments.
  ///
  /// It receives the same [Environment] and [ConfigurableListablePodFactory]
  /// as this processor, so the two entry points share one implementation.
  final ConfigurationPropertiesBinder _binder = ConfigurationPropertiesBinder();

  /// Creates a new [ConfigurationPropertyPodProcessor].
  ///
  /// This constructor initializes the processor for integration
  /// into the Jetleaf pod lifecycle. It does not perform any
  /// property binding until invoked by the [PodSmartInstantiationProcessor]
  /// contract during pod creation.
  ///
  /// {@macro configuration_property_pod_processor}
  ConfigurationPropertyPodProcessor();

  @override
  void setEnvironment(Environment environment) {
    _binder.setEnvironment(environment);
  }

  @override
  void setPodFactory(PodFactory podFactory) {
    _binder.setPodFactory(podFactory);
  }

  @override
  int getOrder() => Ordered.LOWEST_PRECEDENCE - 20;

  /// {@macro isApplicable}
  ///
  /// This processor targets any pod whose class carries
  /// [ConfigurationProperty], even when the pod is marked as infrastructure:
  /// configuration classes are often declared by infrastructure factory
  /// methods, and their values still have to be bound. Other infrastructure
  /// pods stay untouched.
  @override
  Future<bool> isApplicable(Class podClass, PodDefinition definition) async {
    if (!definition.design.isInfrastructure) {
      return true;
    }

    return podClass.hasDirectAnnotation<ConfigurationProperty>();
  }

  @override
  Future<Object?> processBeforeInstantiation(Class podClass, String name) async {
    final annotation = podClass.getDirectAnnotation<ConfigurationProperty>();
    if (annotation == null) {
      return super.processBeforeInstantiation(podClass, name);
    }

    final instance = await _binder.create(
      podClass,
      prefix: annotation.prefix,
      ignoreUnknownFields: annotation.ignoreUnknownFields,
      validate: annotation.validate,
    );

    return instance ?? super.processBeforeInstantiation(podClass, name);
  }

  @override
  Future<void> populateValues(Object pod, Class podClass, String name) async {
    final annotation = podClass.getDirectAnnotation<ConfigurationProperty>();
    if (annotation == null) {
      return;
    }

    await _binder.bind(
      pod,
      podClass,
      prefix: annotation.prefix,
      ignoreUnknownFields: annotation.ignoreUnknownFields,
      validate: annotation.validate,
    );
  }
}