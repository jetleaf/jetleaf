import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_build_diagnostic_severity}
/// Severity of a build extension diagnostic.
///
/// The severity decides how the build reacts to a reported message: [error]
/// stops the build unless the reporting extension is best-effort, while
/// [warning] and [info] are reported but do not block.
///
/// ### Values
/// - [info]: an informational note; never blocks.
/// - [warning]: a problem worth attention; never blocks.
/// - [error]: a failure; blocks the build unless the extension is
///   best-effort.
///
/// ### See Also
/// - [BuildDiagnostic]
/// - [DiagnosticSink]
/// {@endtemplate}
enum BuildDiagnosticSeverity { info, warning, error }

/// {@template jetleaf_build_source_location}
/// Structured source position for a build diagnostic.
///
/// The extension API keeps its own location type so it does not depend on the
/// data generator's diagnostics. A location turns a diagnostic into something
/// an editor or a log reader can act on: it names the file and pins the message
/// to a range and a line/column pair.
///
/// Offsets are zero-based character indices into the file; [line] and [column]
/// are one-based for display. [length] is the size of the highlighted range.
///
/// ### Contract and invariants
/// - [offset] and [length] address the source text directly.
/// - [line] and [column] are one-based and intended for humans.
/// - Equality compares every field, so two locations are equal only when all
///   five values match.
///
/// ### See Also
/// - [BuildDiagnostic]
/// {@endtemplate}
final class BuildSourceLocation with EqualsAndHashCode {
  /// {@template jetleaf_tools_build_source_location_uri}
  /// URI or path of the file.
  ///
  /// Usually a `file:` URI or a project-relative path; it is stored verbatim
  /// and rendered by [render].
  /// {@endtemplate}
  final String uri;

  /// {@template jetleaf_tools_build_source_location_offset}
  /// Zero-based character offset of the range start.
  ///
  /// This is the index into the file's source text, not a line number.
  /// {@endtemplate}
  final int offset;

  /// {@template jetleaf_tools_build_source_location_length}
  /// Length of the range.
  ///
  /// The number of characters covered from [offset]; a value of `0` denotes a
  /// caret at [offset] rather than a span.
  /// {@endtemplate}
  final int length;

  /// {@template jetleaf_tools_build_source_location_line}
  /// One-based line.
  ///
  /// Line `1` is the first line of the file; this field is for display, while
  /// [offset] is what tooling uses to locate the text.
  /// {@endtemplate}
  final int line;

  /// {@template jetleaf_tools_build_source_location_column}
  /// One-based column.
  ///
  /// Column `1` is the first character of the line identified by [line].
  /// {@endtemplate}
  final int column;

  /// {@template jetleaf_tools_build_source_location_constructor}
  /// Creates a location from its file, range and display coordinates.
  ///
  /// All fields are required and stored as given; the constructor does not
  /// validate that [offset] plus [length] stays inside the file or that [line]
  /// and [column] agree with [offset]. Callers that compute the values from the
  /// analyzer get consistent data automatically.
  ///
  /// ### Parameters
  /// - [uri]: file URI or path.
  /// - [offset]: zero-based start offset.
  /// - [length]: range length in characters.
  /// - [line]: one-based line.
  /// - [column]: one-based column.
  /// {@endtemplate}
  const BuildSourceLocation({
    required this.uri,
    required this.offset,
    required this.length,
    required this.line,
    required this.column,
  });

  /// {@template jetleaf_tools_build_source_location_render}
  /// Renders the location as `<uri>:<line>:<column>`.
  ///
  /// The format is the one editors and terminals understand, so a rendered
  /// location can be pasted into a log or used as a clickable error line.
  ///
  /// ### Returns
  /// A string such as `file:///app/lib/main.dart:12:5`.
  /// {@endtemplate}
  String render() => '$uri:$line:$column';

  @override
  List<Object?> equalizedProperties() => [uri, offset, length, line, column];
}

/// {@template jetleaf_build_diagnostic}
/// One message reported by a build extension.
///
/// A diagnostic pairs a stable [code] with a [severity], a human-readable
/// [message] and, when the analyzer knows it, a [location]. Codes let tooling
/// filter or suppress categories of messages without matching on prose; the
/// location lets an editor jump to the offending source.
///
/// Severity is not enforced here - the sink that collects diagnostics decides
/// whether an error blocks the build. [format] produces a single log line.
///
/// ### See Also
/// - [BuildDiagnosticSeverity]
/// - [BuildSourceLocation]
/// - [DiagnosticSink]
/// {@endtemplate}
final class BuildDiagnostic with EqualsAndHashCode {
  /// {@template jetleaf_tools_build_diagnostic_code}
  /// Stable diagnostic code.
  ///
  /// A short machine-readable identifier, for example `JL0001`, that tooling
  /// can filter on. It is independent of [message], so wording can change
  /// without breaking consumers.
  /// {@endtemplate}
  final String code;

  /// {@template jetleaf_tools_build_diagnostic_severity}
  /// Severity of the message.
  ///
  /// Decides whether the build treats it as blocking; see
  /// [BuildDiagnosticSeverity].
  /// {@endtemplate}
  final BuildDiagnosticSeverity severity;

  /// {@template jetleaf_tools_build_diagnostic_message}
  /// Human-readable message.
  ///
  /// Explains the problem for the user; [code] is what tools key on and
  /// [location] points at the source.
  /// {@endtemplate}
  final String message;

  /// {@template jetleaf_tools_build_diagnostic_location}
  /// Source position, when known.
  ///
  /// `null` when the diagnostic is not tied to a specific file or range, for
  /// example a configuration error. [format] omits the location in that case.
  /// {@endtemplate}
  final BuildSourceLocation? location;

  /// {@template jetleaf_tools_build_diagnostic_constructor}
  /// Creates a diagnostic.
  ///
  /// [code], [severity] and [message] are required; [location] is optional
  /// because not every message points at source.
  ///
  /// ### Parameters
  /// - [code]: stable diagnostic code.
  /// - [severity]: how serious the message is.
  /// - [message]: human-readable explanation.
  /// - [location]: source position, when known.
  /// {@endtemplate}
  const BuildDiagnostic({
    required this.code,
    required this.severity,
    required this.message,
    this.location,
  });

  /// {@template jetleaf_tools_build_diagnostic_format}
  /// Renders the diagnostic for logs.
  ///
  /// The result is `<code> (<severity.name>)` followed, when [location] is
  /// present, by ` at <location>` and then `: <message>`. It is intended for a
  /// single log line, not for structured processing - read the fields for that.
  ///
  /// ### Returns
  /// A one-line, human-readable representation.
  ///
  /// ### Example
  /// ```dart
  /// const diagnostic = BuildDiagnostic(
  ///   code: 'JL0001',
  ///   severity: BuildDiagnosticSeverity.error,
  ///   message: 'Unknown type',
  /// );
  /// print(diagnostic.format()); // JL0001 (error): Unknown type
  /// ```
  /// {@endtemplate}
  String format() {
    final buffer = StringBuffer('$code (${severity.name})');
    if (location != null) buffer.write(' at ${location!.render()}');
    buffer.write(': $message');
    return buffer.toString();
  }

  @override
  List<Object?> equalizedProperties() => [code, severity, message, location];
}

/// {@template jetleaf_diagnostic_sink}
/// Collector for build extension diagnostics.
///
/// The host reads [hasErrors] to decide whether the build can continue. An
/// extension reports through the sink; it cannot suppress another extension's
/// diagnostics.
///
/// The sink is append-only: messages are kept in report order and every
/// extension shares the same instance, so the host sees one ordered stream and
/// no extension can remove or hide another's message.
///
/// ### Contract and invariants
/// - Diagnostics are returned in report order.
/// - [hasErrors] is `true` only when an error-severity diagnostic exists.
/// - Reporting never throws for a normal message.
///
/// ### Implementations
/// - [CollectingDiagnosticSink]: the in-memory collector used by the host and
///   tests.
///
/// ### See Also
/// - [BuildDiagnostic]
/// - [BuildDiagnosticSeverity]
/// {@endtemplate}
abstract interface class DiagnosticSink {
  /// {@template jetleaf_tools_diagnostic_sink_report_error}
  /// Reports an error.
  ///
  /// An error is potentially build-blocking: the host checks [hasErrors] after
  /// extensions run and stops unless the reporting extension is best-effort.
  ///
  /// ### Parameters
  /// - [code]: stable diagnostic code.
  /// - [message]: human-readable explanation.
  /// - [location]: source position, when known.
  /// {@endtemplate}
  void reportError(String code, String message, {BuildSourceLocation? location});

  /// {@template jetleaf_tools_diagnostic_sink_report_warning}
  /// Reports a warning.
  ///
  /// Warnings are informational for the build: they are collected and shown
  /// but never make [hasErrors] return `true`.
  ///
  /// ### Parameters
  /// - [code]: stable diagnostic code.
  /// - [message]: human-readable explanation.
  /// - [location]: source position, when known.
  /// {@endtemplate}
  void reportWarning(String code, String message, {BuildSourceLocation? location});

  /// {@template jetleaf_tools_diagnostic_sink_report_info}
  /// Reports an informational message.
  ///
  /// Infos are the lowest severity: they are collected for the log and never
  /// affect [hasErrors].
  ///
  /// ### Parameters
  /// - [code]: stable diagnostic code.
  /// - [message]: human-readable explanation.
  /// - [location]: source position, when known.
  /// {@endtemplate}
  void reportInfo(String code, String message, {BuildSourceLocation? location});

  /// {@template jetleaf_tools_diagnostic_sink_read_diagnostics}
  /// Returns every reported diagnostic in report order.
  ///
  /// ### Returns
  /// An ordered list; empty when nothing was reported. Implementations may
  /// return an unmodifiable snapshot.
  /// {@endtemplate}
  List<BuildDiagnostic> readDiagnostics();

  /// {@template jetleaf_tools_diagnostic_sink_has_errors}
  /// Whether any error was reported.
  ///
  /// Warnings and infos do not count. The host uses this to decide whether the
  /// build can continue.
  ///
  /// ### Returns
  /// `true` when at least one [BuildDiagnosticSeverity.error] was reported.
  /// {@endtemplate}
  bool hasErrors();
}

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
/// - [BuildDiagnostic]
/// {@endtemplate}
final class CollectingDiagnosticSink implements DiagnosticSink {
  /// {@template jetleaf_tools_collecting_diagnostic_sink_diagnostics}
  /// Diagnostics in the order they were reported.
  ///
  /// Appended by the report methods and exposed read-only by
  /// [readDiagnostics].
  /// {@endtemplate}
  final List<BuildDiagnostic> _diagnostics = [];

  @override
  void reportError(String code, String message, {BuildSourceLocation? location}) {
    _diagnostics.add(
      BuildDiagnostic(
        code: code,
        severity: BuildDiagnosticSeverity.error,
        message: message,
        location: location,
      ),
    );
  }

  @override
  void reportWarning(String code, String message, {BuildSourceLocation? location}) {
    _diagnostics.add(
      BuildDiagnostic(
        code: code,
        severity: BuildDiagnosticSeverity.warning,
        message: message,
        location: location,
      ),
    );
  }

  @override
  void reportInfo(String code, String message, {BuildSourceLocation? location}) {
    _diagnostics.add(
      BuildDiagnostic(
        code: code,
        severity: BuildDiagnosticSeverity.info,
        message: message,
        location: location,
      ),
    );
  }

  @override
  List<BuildDiagnostic> readDiagnostics() => List.unmodifiable(_diagnostics);

  @override
  bool hasErrors() => _diagnostics.any((diagnostic) => diagnostic.severity == BuildDiagnosticSeverity.error);
}
