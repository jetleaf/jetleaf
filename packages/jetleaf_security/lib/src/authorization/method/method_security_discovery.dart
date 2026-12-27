import 'package:jetleaf_core/lang.dart';

/// {@template method_security_discovery}
/// Shared discovery of method-security annotations on reflective metadata.
///
/// An annotation can reach a method through several paths: it can be written
/// directly on the method, inherited from an overridden method or an
/// implemented interface method, declared on the declaring class or one of its
/// supertypes, or carried by a meta-annotation on any of those. The metadata
/// source and the enablement configuration must agree on every path, so the
/// class-level and meta-annotation walks live here once instead of being
/// copied per caller.
///
/// Method-hierarchy traversal stays in the metadata source, because it needs
/// the reflected [Method] and its parameters; this helper covers the two
/// lookups that were duplicated: a [Class] with its supertypes and a [Source]
/// with its direct annotations.
///
/// ### Contract and invariants
/// - Every lookup is read-only and side-effect free.
/// - The first match in declaration order wins.
/// - A meta-annotation cycle, such as an annotation annotated with itself, is
///   broken by tracking the annotation types already visited.
///
/// ### See Also
/// - `PrePostAnnotationSecurityMetadataSource`
/// - `EnablementAwareMethodSecurityMetadataSource`
/// {@endtemplate}
abstract final class MethodSecurityDiscovery {
  /// {@template method_security_discovery_find_on_class}
  /// Finds [A] on [type] or any of its supertypes, directly or through a
  /// meta-annotation.
  ///
  /// [Class.getAnnotation] already walks superclasses and interfaces, so an
  /// inherited declaration is found before the meta-annotation search starts.
  /// This is the algorithm the enablement configuration uses to decide whether
  /// `@EnableMethodSecurity` applies, which is why a composed annotation such
  /// as `@AdminMethodSecurity` counts.
  ///
  /// ### Parameters
  /// - [type]: the class to inspect.
  ///
  /// ### Returns
  /// The annotation instance, or `null` when it is not present.
  /// {@endtemplate}
  static A? findOnClass<A>(Class type) {
    final inherited = type.getAnnotation<A>();
    if (inherited != null) return inherited;
    return findMetaAnnotation<A>(type.getAllAnnotations());
  }

  /// {@template method_security_discovery_find_on_source}
  /// Finds [A] directly on [source] or through its meta-annotations.
  ///
  /// Used for method-level lookups. A direct declaration wins over a
  /// meta-annotation, matching the precedence callers document for their
  /// annotation families.
  ///
  /// ### Parameters
  /// - [source]: the reflective source to inspect.
  ///
  /// ### Returns
  /// The annotation instance, or `null` when it is not present.
  /// {@endtemplate}
  static A? findOnSource<A>(Source source) {
    final direct = source.getDirectAnnotation<A>();
    if (direct != null) return direct;
    return findMetaAnnotation<A>(source.getAllDirectAnnotations());
  }

  /// {@template method_security_discovery_find_meta_annotation}
  /// Searches [annotations] and, recursively, the annotations declared on their
  /// annotation types for [A].
  ///
  /// This is the cycle-safe meta-annotation walk: when an annotation is
  /// annotated with itself, or two annotations reference each other, each
  /// annotation type is expanded at most once.
  ///
  /// ### Parameters
  /// - [annotations]: the annotations declared on a class, method or other
  ///   reflective source.
  ///
  /// ### Returns
  /// The first [A] found in declaration order, or `null`.
  /// {@endtemplate}
  static A? findMetaAnnotation<A>(Iterable<Annotation> annotations) =>
      _findMetaIn<A>(annotations, <Type>{});

  /// Recursive body of [findMetaAnnotation].
  ///
  /// [visited] carries the annotation types already expanded across the whole
  /// walk, not just the current branch, so a diamond of composed annotations is
  /// expanded once.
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
}
