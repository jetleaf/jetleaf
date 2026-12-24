import 'package:jetleaf_core/core.dart' show EntryApplicationAware;
import 'package:jetleaf_core/lang.dart' show Class, Method;

import '../../annotation/enable_method_security.dart';
import '../../annotation/security_annotations.dart';
import './method_security_discovery.dart';
import './method_security_metadata_source.dart';

/// {@template enablement_aware_method_security_metadata_source}
/// A metadata source that honours the family switches on
/// `@EnableMethodSecurity`.
///
/// Expression-based annotations are exposed only when `prePostEnabled` is
/// true; `@Secured` requires `securedEnabled`, `@RolesAllowed` requires
/// `jsr250Enabled`, `@PreFilter`/`@PostFilter` require both `prePostEnabled`
/// and `filterEnabled`, and `@AuthorizeReturnObject` requires
/// `authorizeReturnObjectEnabled`. The underlying annotation source remains the
/// single place that reads annotation metadata.
///
/// ### Behavior
/// - The defaults come from `const EnableMethodSecurity()`: expression checks
///   on, the other families off.
/// - [updateEnablement] applies a configuration programmatically, for callers
///   that discover the annotation outside the entry application.
/// - [setEntryApplication] discovers `@EnableMethodSecurity` on the entry class
///   with the same algorithm as the configuration post-processor: a direct
///   declaration, an inherited one from a supertype, or one reached through a
///   meta-annotation.
/// - Results are cached per method and the cache is cleared whenever the
///   enablement changes.
/// {@endtemplate}
final class EnablementAwareMethodSecurityMetadataSource
    implements MethodSecurityMetadataSource, EntryApplicationAware {
  final MethodSecurityMetadataSource _metadataSource;

  /// Cached filtered attributes, keyed first by declaring class and then by
  /// method.
  ///
  /// [Method] equality does not include the declaring class, so two controllers
  /// with same-named, same-signature methods would otherwise share one entry
  /// and receive each other's authorization metadata.
  final Map<Class, Map<Method, List<Object>>> _cache = {};

  EnableMethodSecurity _enablement;

  /// {@macro enablement_aware_method_security_metadata_source}
  ///
  /// ### Parameters
  /// - [metadataSource]: the annotation reader to filter; defaults to
  ///   [PrePostAnnotationSecurityMetadataSource].
  /// - [enablement]: the switches to apply; defaults to
  ///   `const EnableMethodSecurity()`.
  EnablementAwareMethodSecurityMetadataSource({
    MethodSecurityMetadataSource metadataSource =
        const PrePostAnnotationSecurityMetadataSource(),
    EnableMethodSecurity enablement = const EnableMethodSecurity(),
  }) : _metadataSource = metadataSource,
       _enablement = enablement;

  /// The switches currently in effect.
  EnableMethodSecurity obtainEnablement() => _enablement;

  /// Whether expression-based pre/post checks are enabled.
  bool obtainPrePostEnabled() => _enablement.prePostEnabled;

  /// Whether authority-list checks are enabled.
  bool obtainSecuredEnabled() => _enablement.securedEnabled;

  /// Whether role-list checks are enabled.
  bool obtainJsr250Enabled() => _enablement.jsr250Enabled;

  /// Whether collection filtering is enabled.
  bool obtainFilterEnabled() => _enablement.filterEnabled;

  /// Whether return-object authorization is enabled.
  bool obtainAuthorizeReturnObjectEnabled() =>
      _enablement.authorizeReturnObjectEnabled;

  /// Applies [enablement] and discards cached results.
  ///
  /// Use this when the configuration is known from a source other than the
  /// entry application class, such as a test or a custom post-processor.
  void updateEnablement(EnableMethodSecurity enablement) {
    _enablement = enablement;
    _cache.clear();
  }

  @override
  void setEntryApplication(Class<Object> entryApplication) {
    final enable = MethodSecurityDiscovery.findOnClass<EnableMethodSecurity>(
      entryApplication,
    );
    if (enable == null) return;
    updateEnablement(enable);
  }

  @override
  List<Object> obtainAttributes(Method method) => _cache
      .putIfAbsent(method.getDeclaringClass(), () => {})
      .putIfAbsent(
        method,
        () => List<Object>.unmodifiable(
          _metadataSource.obtainAttributes(method).where(_isEnabled),
        ),
      );

  /// Whether [attribute] belongs to an enabled family.
  bool _isEnabled(Object attribute) => switch (attribute) {
    PreAuthorize() || PostAuthorize() => obtainPrePostEnabled(),
    PreFilter() || PostFilter() => obtainPrePostEnabled() && obtainFilterEnabled(),
    Secured() => obtainSecuredEnabled(),
    RolesAllowed() => obtainJsr250Enabled(),
    AuthorizeReturnObject() => obtainAuthorizeReturnObjectEnabled(),
    _ => false,
  };
}
