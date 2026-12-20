import 'build_extension_registry.dart' show BuildExtensionRegistry;
import 'context/build_context.dart';
import 'core/build_extension.dart';

/// {@template build_extension_loader_class}
/// Loads the extensions for a build.
///
/// The loader is the seam between the SPI and the discovery model: a built-in
/// registry, a generated entrypoint or a process transport can all implement
/// this interface. The host only sees the resulting list, so changing how
/// extensions are discovered does not change how they are executed.
///
/// ### Contract and invariants
/// - A loader must fail loudly when a configured extension cannot be
///   produced; it must never silently drop one. Implementations typically
///   throw [BuildExtensionMissingException] for that case.
/// - The returned order is not significant; the host orders the extensions
///   deterministically afterwards.
///
/// ### See Also
/// - [BuiltInExtensionLoader]
/// - [BuildExtensionRegistry]
/// {@endtemplate}
abstract interface class BuildExtensionLoader {
  /// {@template build_extension_loader_load}
  /// Loads and returns the extensions for [context].
  ///
  /// ### Parameters
  /// - [context]: the build view, used by implementations that need the
  ///   project root, configuration or arguments to decide what to load.
  ///
  /// ### Returns
  /// The configured extensions, in no particular order.
  ///
  /// ### Throws
  /// Implementations are expected to throw
  /// [BuildExtensionMissingException] when a configured extension cannot be
  /// produced, rather than omitting it.
  /// {@endtemplate}
  Future<List<BuildExtension>> load(BuildContext context);
}

/// {@template built_in_extension_loader_class}
/// Loads extensions from an in-process [BuildExtensionRegistry].
///
/// This is the built-in discovery path: extensions are already compiled into
/// `jetleaf_tools` (or packages it depends on) and the registry decides which
/// ones are enabled. No user code is loaded, so loading is cheap and cannot
/// fail with a class-loading error.
///
/// ### See Also
/// - [BuildExtensionLoader]
/// - [DefaultBuildExtensionRegistry]
/// {@endtemplate}
final class BuiltInExtensionLoader implements BuildExtensionLoader {
  /// {@template built_in_extension_loader_registry}
  /// The registry whose configured extensions are returned by [load].
  ///
  /// It is stored as given and read on every call, so a registry that changes
  /// its contents is observed by the next load. The loader adds no filtering
  /// of its own: whatever the registry returns is the extension list.
  ///
  /// ### See Also
  /// - [BuildExtensionRegistry.readExtensions]
  /// {@endtemplate}
  final BuildExtensionRegistry _registry;

  /// {@template built_in_extension_loader_constructor}
  /// Creates a loader over [registry].
  ///
  /// The constructor is `const` and keeps the registry in [_registry]; it does
  /// not read the extensions yet. Reading happens on each [load] call, which
  /// lets a caller build the loader before the registry is populated.
  ///
  /// ### Parameters
  /// - [_registry]: the registry read on every [load] call.
  /// {@endtemplate}
  const BuiltInExtensionLoader(this._registry);

  @override
  Future<List<BuildExtension>> load(BuildContext context) async => _registry.readExtensions();
}