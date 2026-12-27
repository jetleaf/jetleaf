import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart' show parseString;
import 'package:analyzer/source/line_info.dart';

import '../contract/repository_diagnostic.dart';
import './repository_source_validator.dart';

/// {@template jetleaf_data_parse_repository_source_validator}
/// Syntax-only [RepositorySourceValidator].
///
/// Parses each generated file with the analyzer parser and reports syntax
/// errors. It does not resolve imports or types, so it needs no package
/// configuration and cannot fail because a dependency is missing.
///
/// This is the writer's default. Use
/// [AnalysisContextRepositorySourceValidator] when a resolved check is
/// possible and type errors must be caught too.
/// {@endtemplate}
final class ParseRepositorySourceValidator implements RepositorySourceValidator {
  /// {@macro jetleaf_data_parse_repository_source_validator}
  const ParseRepositorySourceValidator();

  /// Parses every file in [sourcePaths].
  ///
  /// A missing or unreadable file is reported as an error. Parse errors are
  /// capped at 20 per file to keep diagnostics readable. [projectRoot] is not
  /// used because parsing is position-independent.
  @override
  Future<List<RepositorySourceValidation>> validate({
    required Directory projectRoot,
    required List<String> sourcePaths,
  }) async {
    final results = <RepositorySourceValidation>[];

    for (final path in sourcePaths) {
      final diagnostics = <RepositoryDiagnostic>[];
      final file = File(path);

      if (!await file.exists()) {
        diagnostics.add(
          RepositoryDiagnostic(
            code: RepositoryDiagnosticCodes.GENERATED_SOURCE_INVALID,
            severity: RepositoryDiagnosticSeverity.error,
            message: 'Generated source does not exist: $path',
          ),
        );
      } else {
        final content = await file.readAsString();
        final parsed = parseString(
          content: content,
          path: path,
          throwIfDiagnostics: false,
        );
        final lineInfo = LineInfo.fromContent(content);
        for (final error in parsed.errors.take(20)) {
          final location = lineInfo.getLocation(error.offset);
          diagnostics.add(
            RepositoryDiagnostic(
              code: RepositoryDiagnosticCodes.GENERATED_SOURCE_INVALID,
              severity: RepositoryDiagnosticSeverity.error,
              message: error.message,
              location: SourceLocation(
                uri: path,
                offset: error.offset,
                length: error.length,
                line: location.lineNumber,
                column: location.columnNumber,
              ),
            ),
          );
        }
      }

      results.add(
        RepositorySourceValidation(sourcePath: path, diagnostics: diagnostics),
      );
    }

    return results;
  }
}