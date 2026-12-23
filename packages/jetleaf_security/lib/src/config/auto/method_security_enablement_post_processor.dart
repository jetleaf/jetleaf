import 'package:jetleaf_core/context.dart' show PodFactoryPostProcessor;
import 'package:jetleaf_core/core.dart' show EntryApplicationAware;
import 'package:jetleaf_core/lang.dart' show Annotation, Class;
import 'package:jetleaf_core/pod.dart' show ConfigurableListablePodFactory;

import '../../annotation/enable_web_security.dart';
import '../../authorization/managers/role_hierarchy.dart';
import '../../filter/chain/security_filter_chain.dart';
import './method_security_auto_configuration.dart';
import './security_auto_configuration.dart';

/// {@template method_security_enablement_post_processor}
/// Aligns the pod registry with the security annotations declared by the
/// application before any pod is instantiated.
///
/// Generated registries declare auto-configuration factory methods eagerly, so
/// a conditional annotation on a factory method cannot by itself prevent its
/// definition from existing. This processor removes definitions that must not
/// be active:
///
/// - the default filter chain when the application declares its own chain;
/// - the default role hierarchy when the application declares its own;
/// - method-security interceptors and their metadata source when no
///   `@EnableMethodSecurity` declaration applies, or when every family the
///   annotation enables is switched off.
///
/// `@EnableMethodSecurity` is discovered on the entry application class and on
/// every registered pod definition type. A declaration is honoured when it
/// is written directly, inherited from a supertype, or reached through a
/// meta-annotation, so a composed annotation such as
/// `@AdminMethodSecurity` can carry it.
///
/// ### Notes
/// The entry application wins when both it and another registered type declare
/// the annotation. Among registered definitions, the first in registration
/// order wins. Switches from several declarations are not merged.
/// {@endtemplate}
final class MethodSecurityEnablementPodFactoryPostProcessor implements PodFactoryPostProcessor, EntryApplicationAware {
  Class<Object>? _entryApplication;

  /// {@macro method_security_enablement_post_processor}
  MethodSecurityEnablementPodFactoryPostProcessor();

  @override
  void setEntryApplication(Class<Object> entryApplication) =>
      _entryApplication = entryApplication;

  @override
  Future<void> postProcessFactory(ConfigurableListablePodFactory podFactory) async {
    _removeDefaultChainWhenUserChainExists(podFactory);
    _removeDefaultHierarchyWhenUserPodExists(podFactory);

    final enable = _findEnableMethodSecurity(podFactory);
    if (enable == null) {
      await _remove(podFactory, _allMethodSecurityPods);
      return;
    }

    await _remove(
      podFactory,
      disabledPodNames(
        prePostEnabled: enable.prePostEnabled,
        securedEnabled: enable.securedEnabled,
        jsr250Enabled: enable.jsr250Enabled,
        filterEnabled: enable.filterEnabled,
        authorizeReturnObjectEnabled: enable.authorizeReturnObjectEnabled,
      ),
    );
  }

  /// Every Pod that exists only to enforce method security.
  static const Set<String> _allMethodSecurityPods = {
    MethodSecurityAutoConfiguration.METADATA_SOURCE,
    MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR,
    MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR,
  };

  /// Finds the `@EnableMethodSecurity` declaration that governs the
  /// application.
  ///
  /// The entry application class is consulted first, then every registered
  /// pod definition in registration order. Configuration classes are ordinary
  /// pod definitions, so a declaration on one is found here; so is a
  /// declaration on any other registered component type. Each candidate is
  /// resolved with [_findEnableMethodSecurityOn], so inherited and
  /// meta-annotated declarations count.
  ///
  /// ### Parameters
  /// - [podFactory]: the registry whose definition types are inspected.
  ///
  /// ### Returns
  /// The first applicable annotation, or `null` when method security is not
  /// enabled anywhere.
  EnableMethodSecurity? _findEnableMethodSecurity(
    ConfigurableListablePodFactory podFactory,
  ) {
    if (_entryApplication case final entryApplication?) {
      final found = _findEnableMethodSecurityOn(entryApplication);
      if (found != null) return found;
    }

    for (final name in podFactory.getDefinitionNames()) {
      final found = _findEnableMethodSecurityOn(
        podFactory.getDefinition(name).type,
      );
      if (found != null) return found;
    }
    return null;
  }

  /// Resolves `@EnableMethodSecurity` on [type] or one of its supertypes.
  ///
  /// Direct declarations are read first through [Class.getAnnotation], which
  /// already walks superclasses and interfaces. When that finds nothing, the
  /// annotations are searched recursively for a meta-annotation carrying
  /// `@EnableMethodSecurity`.
  ///
  /// ### Parameters
  /// - [type]: the class to inspect.
  ///
  /// ### Returns
  /// The annotation instance, or `null` when it is not present.
  static EnableMethodSecurity? _findEnableMethodSecurityOn(Class type) {
    final direct = type.getAnnotation<EnableMethodSecurity>();
    if (direct != null) return direct;
    return _findMetaIn<EnableMethodSecurity>(type.getAllAnnotations(), <Type>{});
  }

  /// Searches [annotations] and, recursively, the annotations declared on their
  /// annotation types.
  ///
  /// [visited] breaks cycles such as an annotation meta-annotated with itself.
  static A? _findMetaIn<A>(Iterable<Annotation> annotations, Set<Type> visited) {
    for (final annotation in annotations) {
      final declaringClass = annotation.getDeclaringClass();
      if (!visited.add(declaringClass.getType())) continue;

      final direct = declaringClass.getDirectAnnotation<A>();
      if (direct != null) return direct;

      final nested = _findMetaIn<A>(
        declaringClass.getAllDirectAnnotations(),
        visited,
      );
      if (nested != null) return nested;
    }
    return null;
  }

  /// Returns the method-security Pod names disabled by the annotation switches.
  ///
  /// The before-invocation interceptor enforces `@PreAuthorize`, `@PreFilter`,
  /// `@Secured` and `@RolesAllowed`, so it is kept while any of those families
  /// is enabled. The after-returning interceptor enforces `@PostAuthorize`,
  /// `@PostFilter` and `@AuthorizeReturnObject`, so it is kept while either
  /// expression checks or return-object checks are enabled. The metadata source
  /// is removed only when both interceptors are removed, because neither can
  /// work without it.
  ///
  /// [filterEnabled] narrows filtering but never keeps an interceptor alive by
  /// itself: `@PreFilter` and `@PostFilter` also require [prePostEnabled], so a
  /// filter-only configuration is inert. It is accepted so callers pass the
  /// whole annotation state and the policy stays in one place.
  ///
  /// ### Parameters
  /// - [prePostEnabled]: Whether expression-based annotations are enabled.
  /// - [securedEnabled]: Whether `@Secured` is enabled.
  /// - [jsr250Enabled]: Whether `@RolesAllowed` is enabled.
  /// - [filterEnabled]: Whether collection filtering is enabled.
  /// - [authorizeReturnObjectEnabled]: Whether `@AuthorizeReturnObject` is
  ///   enabled.
  ///
  /// ### Returns
  /// The Pod names to remove from the factory.
  static Set<String> disabledPodNames({
    required bool prePostEnabled,
    required bool securedEnabled,
    required bool jsr250Enabled,
    bool filterEnabled = true,
    bool authorizeReturnObjectEnabled = true,
  }) {
    final beforeEnabled = prePostEnabled || securedEnabled || jsr250Enabled;
    final afterEnabled = prePostEnabled || authorizeReturnObjectEnabled;

    final disabled = <String>{
      if (!beforeEnabled) MethodSecurityAutoConfiguration.BEFORE_INTERCEPTOR,
      if (!afterEnabled) MethodSecurityAutoConfiguration.AFTER_INTERCEPTOR,
    };
    if (disabled.length == 2) {
      disabled.add(MethodSecurityAutoConfiguration.METADATA_SOURCE);
    }
    return disabled;
  }

  void _removeDefaultChainWhenUserChainExists(ConfigurableListablePodFactory podFactory) {
    final chainType = Class<SecurityFilterChain>();
    final hasUserChain = podFactory.getDefinitionNames().any((name) =>
      name != SecurityAutoConfiguration.FILTER_CHAIN &&
      podFactory.getDefinition(name).type.isSubclassOf(chainType),
    );

    if (hasUserChain && podFactory.containsDefinition(SecurityAutoConfiguration.FILTER_CHAIN)) {
      podFactory.removeDefinition(SecurityAutoConfiguration.FILTER_CHAIN);
    }
  }

  void _removeDefaultHierarchyWhenUserPodExists(ConfigurableListablePodFactory podFactory) {
    final hierarchyType = Class<RoleHierarchy>();
    final hasUserPod = podFactory.getDefinitionNames().any((name) =>
      name != SecurityAutoConfiguration.ROLE_HIERARCHY &&
      podFactory.getDefinition(name).type.isSubclassOf(hierarchyType),
    );
    if (hasUserPod && podFactory.containsDefinition(SecurityAutoConfiguration.ROLE_HIERARCHY)) {
      podFactory.removeDefinition(SecurityAutoConfiguration.ROLE_HIERARCHY);
    }
  }

  Future<void> _remove(ConfigurableListablePodFactory podFactory, Set<String> names) async {
    for (final name in names) {
      if (podFactory.containsDefinition(name)) {
        await podFactory.removeDefinition(name);
      }
    }
  }
}