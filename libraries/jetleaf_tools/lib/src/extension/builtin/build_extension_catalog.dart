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
  /// {@template jetleaf_build_extension_catalog_factories}
  /// Registry of the built-in extensions, keyed by their command-line id.
  ///
  /// Each entry maps an id accepted by `--extension=<id>` to a zero-argument
  /// factory. Factories rather than instances are stored so every build gets
  /// fresh extension objects and one run cannot leak state into the next.
  ///
  /// The map is private and never mutated after the class is loaded.
  /// [readIds] and [create] are the public views over it, so adding a built-in
  /// extension is a one-line change here and both the help output and the
  /// unknown-id error stay in sync automatically.
  ///
  /// ### See Also
  /// - [readIds]
  /// - [create]
  /// {@endtemplate}
  static final Map<String, BuildExtension Function()> _factories = {
    'build-summary': BuildSummaryExtension.new,
  };

  /// {@template jetleaf_build_extension_catalog_read_ids}
  /// Returns every registered extension id, sorted alphabetically.
  ///
  /// These are exactly the values accepted by `--extension=<id>`, and the same
  /// list is embedded in the error raised by [create] for an unknown id.
  /// Sorting makes the output stable regardless of map iteration order, so
  /// help text and error messages do not change between runs.
  ///
  /// ### Returns
  /// A new mutable list of the registered ids in ascending order. Callers may
  /// modify it without affecting the catalog.
  ///
  /// ### See Also
  /// - [create]
  /// {@endtemplate}
  static List<String> readIds() => _factories.keys.toList()..sort();

  /// {@template jetleaf_build_extension_catalog_create}
  /// Instantiates the built-in extensions requested by [ids].
  ///
  /// The command line collects the repeated `--extension` flags into [ids]
  /// and calls this once per build. Each id is looked up in the factory
  /// registry and the resulting instance is appended in request order, so the
  /// caller gets exactly what it asked for. Ordering by phase and dependency
  /// is left to the extension host; this method does not sort.
  ///
  /// ### Parameters
  /// - [ids]: extension ids to instantiate, typically in command-line order.
  ///   Duplicates are not removed here and produce duplicate instances, which
  ///   the order resolver rejects later.
  ///
  /// ### Returns
  /// One freshly constructed extension per entry in [ids], in the same order.
  ///
  /// ### Throws
  /// - [BuildExtensionMissingException] when an id has no registered factory.
  ///   The message lists every available id so a typo is easy to correct.
  ///
  /// ### Example
  /// ```dart
  /// final extensions = BuildExtensionCatalog.create(['build-summary']);
  /// ```
  /// {@endtemplate}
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