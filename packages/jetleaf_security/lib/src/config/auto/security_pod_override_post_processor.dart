import 'package:jetleaf_core/context.dart' show PodFactoryPostProcessor;
import 'package:jetleaf_core/lang.dart' show Class, EqualsAndHashCode;
import 'package:jetleaf_core/pod.dart' show ConfigurableListablePodFactory;

/// {@template pod_override}
/// Pairs an auto-configuration Pod name with the contract type it provides.
///
/// A [PodOverride] tells [SecurityPodOverridePostProcessor] which definition to
/// drop when the application already supplies another Pod of [type]. It is a
/// value object: two overrides are equal when both fields are equal.
///
/// ### Example
/// ```dart
/// final override = PodOverride(
///   defaultPodName: 'jetleaf.security.authenticationEntryPoint',
///   type: Class<AuthenticationEntryPoint>(),
/// );
/// ```
/// {@endtemplate}
final class PodOverride with EqualsAndHashCode {
  /// Name of the framework default definition.
  final String defaultPodName;

  /// Contract type that makes the default unnecessary when provided elsewhere.
  final Class<Object> type;

  /// {@macro pod_override}
  const PodOverride({required this.defaultPodName, required this.type});

  @override
  List<Object?> equalizedProperties() => [runtimeType, defaultPodName, type];
}

/// {@template security_pod_override_post_processor}
/// Removes framework default Pod definitions when the application provides its
/// own implementation of the same contract.
///
/// `@ConditionalOnMissingPod` is evaluated by the container at registration
/// time, but the generated AOT registry writes every auto-configuration factory
/// method eagerly. Depending on registration order, a default definition can
/// therefore coexist with an application definition of the same type, which
/// produces duplicate proxies or an ambiguous by-type injection. This
/// post-processor runs after all definitions are loaded and before any Pod is
/// instantiated, so it can compare definition types and remove the default.
///
/// ### Contract and invariants
/// - For each [PodOverride], the default definition is removed only when a
///   different definition is assignable to the override's type.
/// - A missing default definition is not an error.
/// - Application definitions are never removed.
///
/// ### Notes
/// This is a defensive companion to `@ConditionalOnMissingPod`, not a
/// replacement: the generated registry must still be rebuilt with `jl build`
/// for the condition itself to be reflected. The post-processor covers the
/// window where both definitions are present.
///
/// ### Example
/// ```dart
/// final processor = SecurityPodOverridePostProcessor([
///   PodOverride(
///     defaultPodName: SecurityAutoConfiguration.ENTRY_POINT,
///     type: Class<Object>.fromQualifiedName(
///       'package:jetleaf_security/src/authorization/authentication_entry_point.dart.AuthenticationEntryPoint',
///     ),
///   ),
/// ]);
/// await processor.postProcessFactory(podFactory);
/// ```
///
/// ### See also
/// - [PodOverride] - one default/type pair.
/// {@endtemplate}
final class SecurityPodOverridePostProcessor implements PodFactoryPostProcessor {
  /// Default definitions to reconcile against application Pods.
  final List<PodOverride> overrides;

  /// {@macro security_pod_override_post_processor}
  const SecurityPodOverridePostProcessor(this.overrides);

  @override
  Future<void> postProcessFactory(ConfigurableListablePodFactory podFactory) async {
    for (final override in overrides) {
      if (!podFactory.containsDefinition(override.defaultPodName)) continue;

      final hasApplicationPod = podFactory.getDefinitionNames().any((name) {
        if (name == override.defaultPodName) return false;
        return podFactory.getDefinition(name).type.isSubclassOf(override.type);
      });

      if (hasApplicationPod) {
        await podFactory.removeDefinition(override.defaultPodName);
      }
    }
  }
}
