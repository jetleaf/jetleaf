import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// {@template jetleaf_collecting_diagnostic_sink}
/// [DiagnosticSink] that keeps every diagnostic in report order.
///
/// Used by the host and by tests. [hasErrors] ignores warnings and infos.
///
/// The sink stores diagnostics in a private list and hands out an unmodifiable
/// view from [readDiagnostics], so a caller cannot mutate the collected stream.
///
/// ### See Also
/// - [DiagnosticSink]
/// - [PluginDiagnostic]
/// {@endtemplate}
final class CollectingDiagnosticSink implements DiagnosticSink {
  /// {@template jetleaf_tools_collecting_diagnostic_sink_diagnostics}
  /// Diagnostics in the order they were reported.
  ///
  /// Appended by the report methods and exposed read-only by
  /// [readDiagnostics].
  /// {@endtemplate}
  final List<PluginDiagnostic> _diagnostics = [];

  @override
  void reportError(String code, String message, {PluginSourceLocation? location}) {
    _diagnostics.add(
      PluginDiagnostic(
        code: code,
        severity: PluginDiagnosticSeverity.error,
        message: message,
        location: location,
      ),
    );
  }

  @override
  void reportWarning(String code, String message, {PluginSourceLocation? location}) {
    _diagnostics.add(
      PluginDiagnostic(
        code: code,
        severity: PluginDiagnosticSeverity.warning,
        message: message,
        location: location,
      ),
    );
  }

  @override
  void reportInfo(String code, String message, {PluginSourceLocation? location}) {
    _diagnostics.add(
      PluginDiagnostic(
        code: code,
        severity: PluginDiagnosticSeverity.info,
        message: message,
        location: location,
      ),
    );
  }

  @override
  List<PluginDiagnostic> readDiagnostics() => List.unmodifiable(_diagnostics);

  @override
  bool hasErrors() => _diagnostics.any((diagnostic) => diagnostic.severity == PluginDiagnosticSeverity.error);
}