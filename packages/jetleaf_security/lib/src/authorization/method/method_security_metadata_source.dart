import 'package:jetleaf_core/lang.dart';

import '../../annotation/security_annotations.dart';
import './method_security_discovery.dart';

/// {@template method_security_metadata_source}
/// Discovers the security attributes that apply to a method and its class.
///
/// Implementations turn reflection metadata into the annotation objects that
/// the method security interceptors understand. The default implementation
/// reads Jetleaf security annotations from both the declaring class and the
/// method itself.
///
/// ### Contract
/// - Return every applicable attribute, never `null`; use an empty list when a
///   method has no security metadata.
/// - Order is significant: callers evaluate attributes in the order returned,
///   so each implementation should document its own precedence rules.
/// - Implementations must be side-effect free, because the same method may be
///   inspected on every invocation.
/// - Duplicate attributes are allowed and are checked independently.
///
/// ### Implementer guidance
/// Extract attributes from the reflected [Method] and its declaring class,
/// normalize them into the annotation types understood by the interceptors,
/// and keep the returned list immutable where practical. Filter out any
/// metadata that does not represent an authorization rule.
///
/// ### Example
/// ```dart
/// final class MyMetadataSource implements MethodSecurityMetadataSource {
///   const MyMetadataSource();
///
///   @override
///   List<Object> obtainAttributes(Method method) {
///     final annotation = method.getDirectAnnotation<PreAuthorize>();
///     return annotation == null ? const [] : [annotation];
///   }
/// }
/// ```
///
/// ### See also
/// - [PrePostAnnotationSecurityMetadataSource]
/// - [Method]
/// {@endtemplate}
abstract interface class MethodSecurityMetadataSource {
  /// {@template method_security_metadata_source_get_attributes}
  /// Returns all security attributes applying to [method], including both
  /// method-level and class-level declarations.
  ///
  /// ### Parameters
  /// - [method]: the reflected method whose metadata is inspected.
  ///
  /// ### Returns
  /// An ordered list of attributes; an empty list when none apply. Implementers
  /// must not return `null`.
  /// {@endtemplate}
  List<Object> obtainAttributes(Method method);
}

/// {@template pre_post_annotation_security_metadata_source}
/// Reads `PreAuthorize`, `PostAuthorize`, `PreFilter`, `PostFilter`,
/// `Secured`, `RolesAllowed` and `AuthorizeReturnObject` from the method and
/// its declaring class via Jetleaf reflection.
///
/// ### Resolution order
/// For each annotation type, the method is consulted first: its direct
/// annotations, meta-annotations, overridden methods and implemented interface
/// methods. Only when the method declares nothing for that type is the
/// declaring class consulted, including its superclasses and interfaces. A
/// method-level annotation therefore overrides a class-level annotation of the
/// same type instead of being combined with it.
///
/// ### Contract and invariants
/// - The returned list contains only non-`null` annotation instances.
/// - Each supported annotation type is read at most once per declaration.
/// - Results are cached per declaring class and [Method], and invalidated when
///   the reflection runtime registers new declarations. [Method] equality does
///   not include the declaring class, so the class is part of the cache key:
///   two same-named, same-signature methods on different classes must never
///   share attributes.
///
/// ### Example
/// ```dart
/// const source = PrePostAnnotationSecurityMetadataSource();
/// final attributes = source.obtainAttributes(method);
/// ```
///
/// ### See also
/// - [MethodSecurityMetadataSource]
/// {@endtemplate}
final class PrePostAnnotationSecurityMetadataSource
    implements MethodSecurityMetadataSource {
  /// {@macro pre_post_annotation_security_metadata_source}
  const PrePostAnnotationSecurityMetadataSource();

  /// Cached attributes per declaring class and method.
  ///
  /// Reflective metadata is immutable once built, so the cache is safe to share
  /// between instances. The declaring class is part of the key because [Method]
  /// equality ignores it: a method named `audit` on two controllers compares
  /// equal, and keying by the method alone would leak one controller's
  /// attributes to the other. The cache is cleared whenever
  /// [MaterializedLibrary] reports a new registration version, which happens
  /// when a runtime registers declarations after a lookup.
  static final Map<Class, Map<Method, List<Object>>> _CACHE = {};
  static int _CACHE_VERSION = MaterializedLibrary.registrationVersion;

  /// {@template pre_post_annotation_security_metadata_source_get_attributes}
  /// Collects the supported annotations for [method], method first and class
  /// second, per annotation type.
  ///
  /// ### Parameters
  /// - [method]: the reflected method to inspect.
  ///
  /// ### Returns
  /// An unmodifiable ordered list of attributes; possibly empty.
  /// {@endtemplate}
  @override
  List<Object> obtainAttributes(Method method) {
    final version = MaterializedLibrary.registrationVersion;
    if (version != _CACHE_VERSION) {
      _CACHE.clear();
      _CACHE_VERSION = version;
    }
    final declaringClass = method.getDeclaringClass();
    return _CACHE
        .putIfAbsent(declaringClass, () => {})
        .putIfAbsent(method, () => _collect(method));
  }

  /// Builds the ordered attribute list for [method].
  static List<Object> _collect(Method method) {
    final attributes = <Object>[];
    final declaringClass = method.getDeclaringClass();

    void add<A>() {
      final methodLevel = _findOnMethod<A>(method);
      if (methodLevel != null) {
        attributes.add(methodLevel);
        return;
      }
      final classLevel = MethodSecurityDiscovery.findOnClass<A>(declaringClass);
      if (classLevel != null) attributes.add(classLevel);
    }

    add<PreAuthorize>();
    add<PostAuthorize>();
    add<PreFilter>();
    add<PostFilter>();
    add<Secured>();
    add<RolesAllowed>();
    add<AuthorizeReturnObject>();

    return List<Object>.unmodifiable(attributes);
  }

  /// Finds [A] on [method], then on overridden and interface declarations.
  ///
  /// The superclass chain is walked directly instead of through
  /// [Method.getOverriddenMethod] because that lookup can return the method
  /// itself as its own override, which would stop the walk before reaching the
  /// real declaration.
  static A? _findOnMethod<A>(Method method) {
    final direct = MethodSecurityDiscovery.findOnSource<A>(method);
    if (direct != null) return direct;

    final visited = <Type>{};
    Class? superClass = method.getDeclaringClass().getSuperClass();
    while (superClass != null && visited.add(superClass.getType())) {
      final superMethod = superClass.getMethod(method.getName());
      if (superMethod != null) {
        final found = MethodSecurityDiscovery.findOnSource<A>(superMethod);
        if (found != null) return found;
      }
      superClass = superClass.getSuperClass();
    }

    for (final interface in method.getDeclaringClass().getAllInterfaces()) {
      if (!visited.add(interface.getType())) continue;
      final interfaceMethod = interface.getMethod(method.getName());
      if (interfaceMethod == null) continue;
      final found = MethodSecurityDiscovery.findOnSource<A>(interfaceMethod);
      if (found != null) return found;
    }

    for (final mixin in method.getDeclaringClass().getAllMixins()) {
      if (!visited.add(mixin.getType())) continue;
      final mixinMethod = mixin.getMethod(method.getName());
      if (mixinMethod == null) continue;
      final found = MethodSecurityDiscovery.findOnSource<A>(mixinMethod);
      if (found != null) return found;
    }
    return null;
  }
}
