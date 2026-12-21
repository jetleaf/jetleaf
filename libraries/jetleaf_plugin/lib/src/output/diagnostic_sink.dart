// ---------------------------------------------------------------------------
// 🍃 JetLeaf Framework - https://jetleaf.hapnium.com
//
// Copyright © 2025 Hapnium & JetLeaf Contributors. All rights reserved.
//
// This source file is part of the JetLeaf Framework and is protected
// under copyright law. You may not copy, modify, or distribute this file
// except in compliance with the JetLeaf license.
//
// For licensing terms, see the LICENSE file in the root of this project.
// ---------------------------------------------------------------------------
//
// 🔧 Powered by Hapnium — the Dart backend engine 🍃

import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_plugin_diagnostic_severity}
/// Severity of a build diagnostic.
///
/// Each [PluginDiagnostic] carries one of these values and the host reads it to
/// decide whether a message is fatal. [error] fails the build unless the
/// extension is best-effort; [warning] and [info] are reported and do not stop
/// it. [DiagnosticSink.hasErrors] is `true` only for [error].
///
/// ### See Also
/// - [PluginDiagnostic]
/// - [DiagnosticSink]
/// {@endtemplate}
enum PluginDiagnosticSeverity {
  /// {@template jetleaf_plugin_diagnostic_severity_info}
  /// Informational message.
  ///
  /// Lowest severity: it is reported for context and never fails a build.
  /// [DiagnosticSink.hasErrors] ignores it.
  /// {@endtemplate}
  info,

  /// {@template jetleaf_plugin_diagnostic_severity_warning}
  /// Non-fatal warning.
  ///
  /// Reported to the developer but does not stop the build.
  /// [DiagnosticSink.hasErrors] ignores it.
  /// {@endtemplate}
  warning,

  /// {@template jetleaf_plugin_diagnostic_severity_error}
  /// Fatal error.
  ///
  /// The only severity that makes [DiagnosticSink.hasErrors] return `true`. A
  /// non-best-effort extension that reports one fails the build.
  /// {@endtemplate}
  error,
}

/// {@template jetleaf_plugin_source_location}
/// Source position attached to a diagnostic.
///
/// [uri] identifies the file, [line] and [column] are one-based, and [offset]
/// and [length] describe the span in the source text. It is optional on
/// [PluginDiagnostic] and rendered by [render] when a diagnostic is formatted.
///
/// ### Contract and invariants
/// - [line] and [column] are one-based, matching editors and compilers.
/// - [offset] is zero-based and measured in characters.
/// - [length] is the span length; a length of `0` denotes a point.
/// - Nothing is validated against the file: the values are trusted as given.
///
/// ### See Also
/// - [PluginDiagnostic]
/// {@endtemplate}
final class PluginSourceLocation with EqualsAndHashCode {
  /// {@template jetleaf_plugin_source_location_class}
  /// Reflective [Class] handle for [PluginSourceLocation].
  ///
  /// A [Class] descriptor is the runtime representation of a Dart type: its
  /// name, the package that declares it ([PackageNames.PLUGIN]) and its generic
  /// information. The framework's reflection layer keys type registries by
  /// these descriptors, so a stable handle lets code refer to the class
  /// without building a new descriptor each time.
  ///
  /// The handle is created lazily on first access and reused afterwards. It
  /// carries no link declaration and uses the current protection domain.
  ///
  /// ### See Also
  /// - [Class]
  /// {@endtemplate}
  static final Class<PluginSourceLocation> CLASS =
      Class<PluginSourceLocation>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_source_location_uri}
  /// File URI or path that the location points into.
  ///
  /// Stored as the plain string the reporter supplied, not normalized to a
  /// [Uri], so it may be an absolute path, a relative path or a `file:` URI.
  /// [render] prints it verbatim.
  /// {@endtemplate}
  final String uri;

  /// {@template jetleaf_plugin_source_location_offset}
  /// Character offset of the span in the source text.
  ///
  /// Zero-based position where the span starts. Together with [length] it
  /// identifies the exact text range. It is not validated against the file.
  /// {@endtemplate}
  final int offset;

  /// {@template jetleaf_plugin_source_location_length}
  /// Length of the span in characters.
  ///
  /// A value of `0` denotes a point rather than a range. It is paired with
  /// [offset] and is not validated against the file.
  /// {@endtemplate}
  final int length;

  /// {@template jetleaf_plugin_source_location_line}
  /// One-based line number of the span start.
  ///
  /// The first line of a file is `1`. It is what [render] prints after [uri].
  /// {@endtemplate}
  final int line;

  /// {@template jetleaf_plugin_source_location_column}
  /// One-based column number of the span start.
  ///
  /// The first character of a line is `1`. It is the last component printed by
  /// [render].
  /// {@endtemplate}
  final int column;

  /// {@template jetleaf_plugin_source_location_constructor}
  /// Creates a source location from its parts.
  ///
  /// Every argument is required and stored as given; the constructor does not
  /// check that [line], [column], [offset] and [length] agree with the file at
  /// [uri]. Equality and hash code are derived from all five fields through
  /// [equalizedProperties].
  ///
  /// ### Parameters
  /// - [uri]: file URI or path.
  /// - [offset]: zero-based character offset of the span.
  /// - [length]: span length in characters.
  /// - [line]: one-based line.
  /// - [column]: one-based column.
  ///
  /// ### Example
  /// ```dart
  /// const location = PluginSourceLocation(
  ///   uri: 'lib/user.dart',
  ///   offset: 42,
  ///   length: 3,
  ///   line: 5,
  ///   column: 7,
  /// );
  /// print(location.render()); // lib/user.dart:5:7
  /// ```
  /// {@endtemplate}
  const PluginSourceLocation({
    required this.uri,
    required this.offset,
    required this.length,
    required this.line,
    required this.column,
  });

  /// {@template jetleaf_plugin_source_location_render}
  /// Renders the location as `uri:line:column`.
  ///
  /// It is the compact form used by [PluginDiagnostic.format] and by logs. No
  /// escaping or path shortening is applied, so a URI containing `:` stays
  /// readable but ambiguous.
  ///
  /// ### Returns
  /// A string of the form `uri:line:column`, for example
  /// `lib/user.dart:5:7`.
  /// {@endtemplate}
  String render() => '$uri:$line:$column';

  @override
  List<Object?> equalizedProperties() => [uri, offset, length, line, column];
}

/// {@template jetleaf_plugin_diagnostic}
/// One message produced by an extension.
///
/// A diagnostic pairs a stable [code] with a [severity], a human-readable
/// [message] and an optional [location]. Sinks collect them, and the host reads
/// them after each extension to decide whether the build may continue.
///
/// ### Contract and invariants
/// - [code] identifies the kind of problem and is stable across runs.
/// - [severity] determines whether the message can fail the build.
/// - [location] is `null` when the message is not tied to a source position.
///
/// ### See Also
/// - [DiagnosticSink]
/// - [PluginSourceLocation]
/// {@endtemplate}
final class PluginDiagnostic with EqualsAndHashCode {
  /// {@template jetleaf_plugin_diagnostic_class}
  /// Reflective [Class] handle for [PluginDiagnostic].
  ///
  /// A [Class] descriptor is the runtime representation of a Dart type: its
  /// name, the package that declares it ([PackageNames.PLUGIN]) and its generic
  /// information. The framework's reflection layer keys type registries by
  /// these descriptors, so a stable handle lets code refer to the class
  /// without building a new descriptor each time.
  ///
  /// The handle is created lazily on first access and reused afterwards. It
  /// carries no link declaration and uses the current protection domain.
  ///
  /// ### See Also
  /// - [Class]
  /// {@endtemplate}
  static final Class<PluginDiagnostic> CLASS = Class<PluginDiagnostic>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_diagnostic_code}
  /// Stable diagnostic code.
  ///
  /// A short identifier such as `GEN001` that groups related messages and lets
  /// tooling search or silence them. It is stored verbatim and is not validated.
  /// {@endtemplate}
  final String code;

  /// {@template jetleaf_plugin_diagnostic_severity_field}
  /// Severity of this diagnostic.
  ///
  /// It decides whether [DiagnosticSink.hasErrors] counts the message and
  /// whether the build fails. Use [PluginDiagnosticSeverity.error] only for
  /// conditions that should stop the build.
  /// {@endtemplate}
  final PluginDiagnosticSeverity severity;

  /// {@template jetleaf_plugin_diagnostic_message}
  /// Human-readable message.
  ///
  /// The explanation shown to the developer, appended after the code and
  /// severity by [format]. It is not localized and carries no error code.
  /// {@endtemplate}
  final String message;

  /// {@template jetleaf_plugin_diagnostic_location}
  /// Optional source location.
  ///
  /// `null` when the diagnostic is not tied to a file position; otherwise the
  /// [PluginSourceLocation] rendered by [format] after the severity.
  /// {@endtemplate}
  final PluginSourceLocation? location;

  /// {@template jetleaf_plugin_diagnostic_constructor}
  /// Creates a diagnostic.
  ///
  /// [code], [severity] and [message] are required; [location] defaults to
  /// `null`. Arguments are stored as given, and equality and hash code derive
  /// from all four fields through [equalizedProperties].
  ///
  /// ### Parameters
  /// - [code]: stable identifier such as `GEN001`.
  /// - [severity]: how serious the message is.
  /// - [message]: the human-readable explanation.
  /// - [location]: optional source position; omitted when `null`.
  ///
  /// ### Example
  /// ```dart
  /// const diagnostic = PluginDiagnostic(
  ///   code: 'GEN001',
  ///   severity: PluginDiagnosticSeverity.warning,
  ///   message: 'no entities found',
  /// );
  /// print(diagnostic.format()); // GEN001 (warning): no entities found
  /// ```
  /// {@endtemplate}
  const PluginDiagnostic({
    required this.code,
    required this.severity,
    required this.message,
    this.location,
  });

  /// {@template jetleaf_plugin_diagnostic_format}
  /// Formats the diagnostic as `CODE (severity) at uri:line:column: message`.
  ///
  /// The ` at ...` segment is omitted when [location] is `null`. The severity is
  /// printed by its enum name in lower case (`info`, `warning`, `error`), so the
  /// output is stable and easy to grep.
  ///
  /// ### Returns
  /// The single-line rendering, for example
  /// `GEN001 (error) at lib/user.dart:5:7: unknown type`.
  ///
  /// ### See Also
  /// - [PluginSourceLocation.render]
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

/// {@template jetleaf_plugin_diagnostic_sink}
/// Collector for [PluginDiagnostic]s produced during a build.
///
/// Extensions report through it instead of printing, so the host can gather
/// messages from every extension, attribute them to a phase, and decide
/// whether to fail the build. The host reads the collected diagnostics after
/// each extension.
///
/// ### Contract and invariants
/// - Diagnostics are kept in report order.
/// - [reportError] produces [PluginDiagnosticSeverity.error]; [hasErrors] is
///   `true` exactly when at least one was reported.
/// - Reporting never throws; it only records.
///
/// ### Example
/// ```dart
/// final sink = context.obtainDiagnostics();
/// sink.reportWarning('GEN002', 'no entities found');
/// if (sink.hasErrors()) { /* ... */ }
/// ```
///
/// ### See Also
/// - [PluginDiagnostic]
/// - [PluginSourceLocation]
/// - [ArtifactSink]
/// {@endtemplate}
abstract interface class DiagnosticSink {
  /// {@template jetleaf_plugin_diagnostic_sink_class}
  /// Reflective [Class] handle for [DiagnosticSink].
  ///
  /// A [Class] descriptor is the runtime representation of a Dart type: its
  /// name, the package that declares it ([PackageNames.PLUGIN]) and its generic
  /// information. The framework's reflection layer keys type registries by
  /// these descriptors, so a stable handle lets code refer to the interface
  /// without building a new descriptor each time.
  ///
  /// The handle is created lazily on first access and reused afterwards. It
  /// carries no link declaration and uses the current protection domain.
  ///
  /// ### See Also
  /// - [Class]
  /// {@endtemplate}
  static final Class<DiagnosticSink> CLASS = Class<DiagnosticSink>(null, PackageNames.PLUGIN);

  /// {@template jetleaf_plugin_diagnostic_sink_report_error}
  /// Reports an error.
  ///
  /// Appends a [PluginDiagnostic] with [PluginDiagnosticSeverity.error] to the
  /// collected list. An error makes [hasErrors] return `true` and fails the
  /// build unless the reporting extension is best-effort.
  ///
  /// ### Parameters
  /// - [code]: stable identifier such as `GEN001`.
  /// - [message]: human-readable explanation.
  /// - [location]: optional source position.
  ///
  /// ### See Also
  /// - [reportWarning]
  /// - [reportInfo]
  /// {@endtemplate}
  void reportError(String code, String message, {PluginSourceLocation? location});

  /// {@template jetleaf_plugin_diagnostic_sink_report_warning}
  /// Reports a warning.
  ///
  /// Appends a [PluginDiagnostic] with [PluginDiagnosticSeverity.warning]. A
  /// warning is shown to the developer but does not fail the build, and
  /// [hasErrors] ignores it.
  ///
  /// ### Parameters
  /// - [code]: stable identifier such as `GEN002`.
  /// - [message]: human-readable explanation.
  /// - [location]: optional source position.
  ///
  /// ### See Also
  /// - [reportError]
  /// {@endtemplate}
  void reportWarning(String code, String message, {PluginSourceLocation? location});

  /// {@template jetleaf_plugin_diagnostic_sink_report_info}
  /// Reports an informational message.
  ///
  /// Appends a [PluginDiagnostic] with [PluginDiagnosticSeverity.info]. It is
  /// the lowest severity: it never fails the build and [hasErrors] ignores it.
  ///
  /// ### Parameters
  /// - [code]: stable identifier for the message.
  /// - [message]: human-readable explanation.
  /// - [location]: optional source position.
  ///
  /// ### See Also
  /// - [reportWarning]
  /// {@endtemplate}
  void reportInfo(String code, String message, {PluginSourceLocation? location});

  /// {@template jetleaf_plugin_diagnostic_sink_read}
  /// Returns every collected diagnostic in report order.
  ///
  /// The standard implementation returns an unmodifiable snapshot of its
  /// internal list, so callers cannot mutate the sink and later reports do not
  /// appear in an earlier result. Read it after an extension runs to inspect or
  /// persist its messages.
  ///
  /// ### Returns
  /// An unmodifiable list of [PluginDiagnostic]s, oldest first; empty when
  /// nothing was reported.
  /// {@endtemplate}
  List<PluginDiagnostic> readDiagnostics();

  /// {@template jetleaf_plugin_diagnostic_sink_has_errors}
  /// Returns `true` when at least one error was reported.
  ///
  /// Only [PluginDiagnosticSeverity.error] counts; warnings and infos are
  /// ignored. The host uses it to decide whether a non-best-effort extension
  /// failed the build.
  ///
  /// ### Returns
  /// `true` if any collected diagnostic has error severity, `false` otherwise.
  /// {@endtemplate}
  bool hasErrors();
}
