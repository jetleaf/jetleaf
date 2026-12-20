import 'core/build_extension.dart';

/// {@template build_extension_registry_class}
/// Source of the extensions configured for a build.
///
/// Implementations may read a static list (built-in extensions), a project
/// configuration file, or a generated entrypoint. The host consumes only this
/// interface, so the discovery model can change without touching execution.
///
/// ### Contract and invariants
/// - [readExtensions] returns the currently configured extensions and must
///   include an extension at most once; duplicates are rejected later by the
///   order resolver.
///
/// ### See Also
/// - [DefaultBuildExtensionRegistry]
/// - [BuildExtensionLoader]
/// {@endtemplate}
abstract interface class BuildExtensionRegistry {
  /// {@template build_extension_registry_read_extensions}
  /// Returns the configured extensions.
  ///
  /// ### Returns
  /// Every extension enabled for this build. The order is not significant: the
  /// host orders them deterministically.
  ///
  /// ### Notes
  /// The result may be a fresh list or a shared immutable one, depending on
  /// the implementation; callers should not mutate it.
  /// {@endtemplate}
  List<BuildExtension> readExtensions();
}

/// {@template default_build_extension_registry_class}
/// Immutable registry backed by an explicit extension list.
///
/// Used by the built-in loader and by tests. The list is copied into an
/// unmodifiable view at construction, so later changes to the source iterable
/// do not affect the registry and the registry cannot be mutated.
///
/// ### See Also
/// - [BuildExtensionRegistry]
/// - [BuiltInExtensionLoader]
/// {@endtemplate}
final class DefaultBuildExtensionRegistry implements BuildExtensionRegistry {
  /// {@template default_build_extension_registry_extensions}
  /// The unmodifiable snapshot of the configured extensions, returned by
  /// `readExtensions`.
  /// {@endtemplate}
  final List<BuildExtension> _extensions;

  /// {@template default_build_extension_registry_constructor}
  /// Creates a registry from [extensions].
  ///
  /// ### Parameters
  /// - [extensions]: the extensions to register. They are copied into an
  ///   unmodifiable list, so the argument is only read here.
  /// {@endtemplate}
  DefaultBuildExtensionRegistry(Iterable<BuildExtension> extensions)
      : _extensions = List.unmodifiable(extensions);

  @override
  List<BuildExtension> readExtensions() => _extensions;
}