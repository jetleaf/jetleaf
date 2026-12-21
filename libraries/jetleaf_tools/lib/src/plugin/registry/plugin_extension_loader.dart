import './plugin_extension_registry.dart' show PluginExtensionRegistry;
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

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
///   throw [PluginMissingException] for that case.
/// - The returned order is not significant; the host orders the extensions
///   deterministically afterwards.
///
/// ### See Also
/// - [BuiltInExtensionLoader]
/// - [PluginExtensionRegistry]
/// {@endtemplate}
abstract interface class PluginExtensionLoader {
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
  /// [PluginMissingException] when a configured extension cannot be
  /// produced, rather than omitting it.
  /// {@endtemplate}
  Future<List<PluginExtension>> load(PluginContext context);
}

/// {@template built_in_extension_loader_class}
/// Loads extensions from an in-process [PluginExtensionRegistry].
///
/// This is the built-in discovery path: extensions are already compiled into
/// `jetleaf_tools` (or packages it depends on) and the registry decides which
/// ones are enabled. No user code is loaded, so loading is cheap and cannot
/// fail with a class-loading error.
///
/// ### See Also
/// - [PluginExtensionLoader]
/// - [DefaultBuildExtensionRegistry]
/// {@endtemplate}
final class BuiltInExtensionLoader implements PluginExtensionLoader {
  /// {@template built_in_extension_loader_registry}
  /// The registry whose configured extensions are returned by [load].
  ///
  /// It is stored as given and read on every call, so a registry that changes
  /// its contents is observed by the next load. The loader adds no filtering
  /// of its own: whatever the registry returns is the extension list.
  ///
  /// ### See Also
  /// - [PluginExtensionRegistry.readExtensions]
  /// {@endtemplate}
  final PluginExtensionRegistry _registry;

  /// {@macro built_in_extension_loader_class}
  const BuiltInExtensionLoader(this._registry);

  @override
  Future<List<PluginExtension>> load(PluginContext context) async => _registry.readExtensions();
}