import '../build_extension_exception.dart';
import '../core/build_extension.dart';
import 'build_summary_extension.dart';

/// {@template jetleaf_build_extension_catalog}
/// Built-in extensions selectable from the command line.
///
/// `jl build --extension=<id>` runs each requested extension after the cache,
/// manifest and AOT registrar are written. Unknown ids fail the build with the
/// available list, so a typo never silently disables generation.
///
/// The catalog is deliberately small and explicit. Model A (user extension
/// packages) will register into the same registry later.
/// {@endtemplate}
abstract final class BuildExtensionCatalog {
  static final Map<String, BuildExtension Function()> _factories = {
    'build-summary': BuildSummaryExtension.new,
  };

  /// Returns every registered id, sorted.
  static List<String> readIds() => _factories.keys.toList()..sort();

  /// Instantiates the extensions for [ids].
  ///
  /// Throws [BuildExtensionMissingException] when an id is unknown; the message
  /// lists the available ids.
  static List<BuildExtension> create(List<String> ids) {
    final extensions = <BuildExtension>[];
    for (final id in ids) {
      final factory = _factories[id];
      if (factory == null) {
        throw BuildExtensionMissingException(
          id,
          'no built-in extension with that id. Available: ${readIds().join(', ')}',
        );
      }
      extensions.add(factory());
    }
    return extensions;
  }
}
