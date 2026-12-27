import 'dart:convert';

/// {@template jetleaf_tools_jetleaf_json_class}
/// Shared formatter for generated Jetleaf JSON documents.
///
/// Human-readable JSON is used for artifacts that are written to disk and
/// inspected by people or diffed in version control: persisted project
/// metadata, caches, manifests and reports. Compact [jsonEncode] remains the
/// right choice for protocol messages, which are not meant to be read.
///
/// The class is a namespace only. It is `abstract final` with a private
/// constructor so it can neither be instantiated nor extended, and its single
/// static member [encode] does the work.
///
/// ### Example
/// ```dart
/// final text = JetleafJson.encode({'name': 'app', 'version': 1});
/// // {
/// //     "name": "app",
/// //     "version": 1
/// // }
/// ```
///
/// ### See Also
/// - [encode]
/// {@endtemplate}
abstract final class JetleafJson {
  /// {@template jetleaf_tools_jetleaf_json_constructor}
  /// Prevents instantiation of [JetleafJson].
  ///
  /// The class only groups static helpers, so there is no state to construct.
  /// The constructor is private and `const`; the analyzer treats the class as
  /// non-instantiable outside this library while still allowing it to be used
  /// as a type.
  /// {@endtemplate}
  const JetleafJson._();

  /// {@template jetleaf_tools_jetleaf_json_encode}
  /// Encodes [value] as indented JSON with a trailing newline.
  ///
  /// Uses a [JsonEncoder] configured with four spaces of indentation, then
  /// appends `\n`. The trailing newline keeps generated files POSIX-friendly
  /// and avoids a spurious "no newline at end of file" diff when they are
  /// rewritten.
  ///
  /// ### Parameters
  /// - [value]: any value the underlying JSON encoder accepts (maps, lists,
  ///   strings, numbers, booleans, `null`, and objects exposing `toJson`).
  ///
  /// ### Returns
  /// The pretty-printed JSON text. Encoding `null` yields `"null\n"`, so the
  /// result is never empty.
  ///
  /// ### Throws
  /// Whatever [JsonEncoder] throws for a value it cannot serialize (typically
  /// [JsonUnsupportedObjectError] for a non-encodable object).
  ///
  /// ### Example
  /// ```dart
  /// final text = JetleafJson.encode({'enabled': true});
  /// // "{\n    \"enabled\": true\n}\n"
  /// ```
  /// {@endtemplate}
  static String encode(Object? value) => '${const JsonEncoder.withIndent('    ').convert(value)}\n';
}