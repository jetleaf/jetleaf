import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:jetleaf_core/lang.dart';

/// {@template jetleaf_data_repository_diagnostic_severity}
/// Severity of a repository generation diagnostic.
///
/// Errors block generation: no implementation file is written for the
/// offending contract. Warnings are reported but do not block.
/// {@endtemplate}
enum RepositoryDiagnosticSeverity {
  /// Blocks generation of the offending contract.
  error,

  /// Reported but does not block generation.
  warning,
}

/// {@template jetleaf_data_source_location}
/// A source position attached to a diagnostic.
///
/// The build pipeline needs to point users at the exact declaration, method or
/// type argument that caused a failure. Offsets are in the original source
/// file; line and column are one-based for human-readable output.
///
/// Equality and `hashCode` are provided by [EqualsAndHashCode] over
/// [equalizedProperties], `toString` by [ToString] over [toStringOptions], and
/// [render] produces the compact `<uri>:<line>:<column>` form.
/// {@endtemplate}
final class SourceLocation with EqualsAndHashCode, ToString {
  /// Canonical URI of the file, for example `package:my_app/user_repository.dart`.
  final String uri;

  /// Zero-based character offset of the offending range.
  final int offset;

  /// Length of the offending range in characters.
  final int length;

  /// One-based line number.
  final int line;

  /// One-based column number.
  final int column;

  /// {@macro jetleaf_data_source_location}
  const SourceLocation({
    required this.uri,
    required this.offset,
    required this.length,
    required this.line,
    required this.column,
  });

  /// Derives a location from an AST [node] in a resolved unit.
  ///
  /// [lineInfo] converts the node offset into a line and column; [uri]
  /// identifies the file the node belongs to.
  factory SourceLocation.fromNode({
    required AstNode node,
    required LineInfo lineInfo,
    required String uri,
  }) {
    final location = lineInfo.getLocation(node.offset);
    return SourceLocation(
      uri: uri,
      offset: node.offset,
      length: node.length,
      line: location.lineNumber,
      column: location.columnNumber,
    );
  }

  /// Renders the location as `<uri>:<line>:<column>`.
  String render() => '$uri:$line:$column';

  /// {@macro jetleaf_data_source_location}
  @override
  List<Object?> equalizedProperties() => [uri, offset, length, line, column];

  /// {@macro jetleaf_data_source_location}
  @override
  ToStringOptions toStringOptions() => ToStringOptions(
    customParameterNames: const [
      'uri',
      'offset',
      'length',
      'line',
      'column',
    ],
  );
}

/// {@template jetleaf_data_repository_diagnostic}
/// A structured diagnostic produced while resolving or emitting a repository.
///
/// Diagnostics are the only failure channel of the generator: a resolver
/// either returns a complete model or diagnostics, never a partially valid
/// model. Codes are stable identifiers consumed by tests and IDE integrations,
/// while [message] may be reworded without breaking consumers.
///
/// Equality and `hashCode` are provided by [EqualsAndHashCode] over
/// [equalizedProperties], `toString` by [ToString] over [toStringOptions], and
/// [format] renders the human-readable form.
/// {@endtemplate}
final class RepositoryDiagnostic with EqualsAndHashCode, ToString {
  /// Stable diagnostic code, for example
  /// [RepositoryDiagnosticCodes.NOT_A_REPOSITORY_CONTRACT].
  final String code;

  /// Severity of the diagnostic.
  final RepositoryDiagnosticSeverity severity;

  /// Human-readable explanation of the failure.
  final String message;

  /// Source position, when known.
  final SourceLocation? location;

  /// Additional context, such as conflicting inheritance paths or the
  /// contract that declared the offending type.
  final List<String> notes;

  /// {@macro jetleaf_data_repository_diagnostic}
  const RepositoryDiagnostic({
    required this.code,
    required this.severity,
    required this.message,
    this.location,
    this.notes = const [],
  });

  /// Renders the diagnostic for logs and test expectations.
  ///
  /// The format is `<code> (<severity>) at <location>: <message>`, followed by
  /// one indented line per note.
  String format() {
    final buffer = StringBuffer('$code (${severity.name})');
    if (location != null) buffer.write(' at ${location!.render()}');
    buffer.write(': $message');
    for (final note in notes) {
      buffer.write('\n  note: $note');
    }

    return buffer.toString();
  }

  /// {@macro jetleaf_data_repository_diagnostic}
  @override
  List<Object?> equalizedProperties() => [code, severity, message, location, notes];

  /// {@macro jetleaf_data_repository_diagnostic}
  @override
  ToStringOptions toStringOptions() => ToStringOptions(
    customParameterNames: const [
      'code',
      'severity',
      'message',
      'location',
      'notes',
    ],
  );
}

/// {@template jetleaf_data_repository_diagnostic_codes}
/// Stable diagnostic codes for repository generation.
///
/// Codes follow the roadmap's Appendix B scheme: `JDR0xx` for contract
/// resolution, `JDR1xx` for query validation, `JDR2xx` for composition,
/// `JDR3xx` for result and member shape, `JDR4xx` for registration and
/// `JDR5xx` for generated metadata compatibility.
///
/// The class is a namespace: it is never instantiated.
/// {@endtemplate}
abstract final class RepositoryDiagnosticCodes {
  /// The declaration does not inherit a Jetleaf repository contract.
  static const String NOT_A_REPOSITORY_CONTRACT = 'JDR001';

  /// Inherited repository roots disagree on the entity type.
  static const String CONFLICTING_ENTITY_TYPE = 'JDR002';

  /// Inherited repository roots disagree on the identifier type.
  static const String CONFLICTING_ID_TYPE = 'JDR003';

  /// The entity type is not a concrete class type.
  static const String NON_CONCRETE_ENTITY_TYPE = 'JDR004';

  /// The identifier type is not a concrete type.
  static const String NON_CONCRETE_ID_TYPE = 'JDR005';

  /// The Dart declaration shape cannot be implemented by the generator
  /// (concrete contract, final/sealed class, missing usable constructor).
  static const String ILLEGAL_DECLARATION_SHAPE = 'JDR006';

  /// The return type cannot represent the selected query result.
  static const String UNSUPPORTED_RETURN_TYPE = 'JDR301';

  /// The member kind (getter, setter, operator, generic method) is not
  /// supported on a generated repository contract.
  static const String UNSUPPORTED_MEMBER_KIND = 'JDR302';

  /// A concrete interface method cannot be preserved when only `implements`
  /// is legal.
  static const String UNIMPLEMENTABLE_CONCRETE_METHOD = 'JDR303';

  /// A derived query method name could not be parsed or resolved.
  static const String INVALID_DERIVED_QUERY = 'JDR101';

  /// A derived query's predicate count does not match its parameters.
  static const String DERIVED_QUERY_PARAMETER_MISMATCH = 'JDR102';

  /// Two repository fragments declare the same member name with different
  /// signatures, so delegation would be ambiguous.
  static const String FRAGMENT_METHOD_CONFLICT = 'JDR201';

  /// Generated repository source failed validation.
  ///
  /// Emitted by `RepositorySourceValidator` implementations with the
  /// underlying analyzer or parser message in [RepositoryDiagnostic.message].
  static const String GENERATED_SOURCE_INVALID = 'JDR402';
}