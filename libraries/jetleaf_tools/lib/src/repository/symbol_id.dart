import 'package:analyzer/dart/element/element.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_tools_symbol_id}
/// Stable identity of a declaration, expressed as its canonical library URI
/// plus the declaration name.
///
/// The Jetleaf build pipeline compares declarations across libraries, cached
/// models and generated files. A bare simple name is not sufficient: an
/// application can declare an unrelated `Repository`, `User` or
/// `BaseRepository` in a different library, and matching by name alone would
/// silently resolve the wrong declaration. Pairing the name with the owning
/// library URI makes the identity unambiguous.
///
/// Equality, `hashCode` and `toString` are provided by [EqualsAndHashCode]
/// over [equalizedProperties]; instances are immutable value objects.
/// {@endtemplate}
final class SymbolId with EqualsAndHashCode {
  /// Canonical URI of the library that declares the symbol, for example
  /// `package:my_app/user_repository.dart`.
  ///
  /// The URI is empty when the declaration could not be resolved.
  final String libraryUri;

  /// The declaration name, for example `UserRepository` or `findByEmail`.
  ///
  /// The name is empty when the element has no name (for example an unnamed
  /// extension).
  final String name;

  /// {@macro jetleaf_tools_symbol_id}
  const SymbolId({required this.libraryUri, required this.name});

  /// Creates the identity of an analyzer [element].
  ///
  /// The library URI is taken from the element's owning library and the name
  /// from the element itself. Elements that are not fully resolved produce an
  /// identity with an empty component, which [isResolved] reports.
  factory SymbolId.of(Element element) => SymbolId(
    libraryUri: element.library?.uri.toString() ?? '',
    name: element.name ?? '',
  );

  /// Whether both the library URI and the name are known.
  ///
  /// An unresolved identity is still useful for diagnostics, but must not be
  /// used to look up or compare declarations.
  bool get isResolved => libraryUri.isNotEmpty && name.isNotEmpty;

  /// {@macro jetleaf_tools_symbol_id}
  @override
  List<Object?> equalizedProperties() => [libraryUri, name];
}