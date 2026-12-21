import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/diagnostic/diagnostic.dart' show Severity;

import '../contract/repository_diagnostic.dart';
import './repository_source_validator.dart';

/// {@template jetleaf_data_analysis_context_repository_source_validator}
/// Resolved-analyzer [RepositorySourceValidator].
///
/// Unlike syntax validation, this resolves imports, types and overrides, so it
/// catches generated code that parses but cannot compile: a missing import, an
/// invalid override, a wrong type argument or an unknown member.
///
/// The project must have a resolvable package configuration, which a normal
/// Jetleaf build does. Files excluded from analysis (for example by an
/// `analysis_options.yaml` excluding `_jetleaf`) are skipped conservatively:
/// the writer's syntax validator has already accepted them.
/// {@endtemplate}
final class AnalysisContextRepositorySourceValidator implements RepositorySourceValidator {
  /// {@macro jetleaf_data_analysis_context_repository_source_validator}
  const AnalysisContextRepositorySourceValidator();

  /// Resolves every file in [sourcePaths] against [projectRoot].
  ///
  /// Only error-severity diagnostics are reported; warnings and infos would
  /// make generated code fail for style reasons. The analysis context is
  /// disposed before returning.
  @override
  Future<List<RepositorySourceValidation>> validate({
    required Directory projectRoot,
    required List<String> sourcePaths,
  }) async {
    if (sourcePaths.isEmpty) return const [];

    final collection = AnalysisContextCollection(
      includedPaths: [projectRoot.absolute.path],
    );
    final results = <RepositorySourceValidation>[];

    try {
      for (final path in sourcePaths) {
        final diagnostics = <RepositoryDiagnostic>[];

        try {
          final context = collection.contextFor(path);
          final result = await context.currentSession.getResolvedUnit(path);

          if (result is ResolvedUnitResult) {
            for (final error in result.errors) {
              if (error.severity != Severity.error) continue;
              final location = result.lineInfo.getLocation(error.offset);
              diagnostics.add(
                RepositoryDiagnostic(
                  code: RepositoryDiagnosticCodes.GENERATED_SOURCE_INVALID,
                  severity: RepositoryDiagnosticSeverity.error,
                  message:
                      '${error.message} (${error.diagnosticCode.name})',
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
        } on StateError {
          // The file is excluded from analysis in this project. Syntax
          // validation already ran; do not turn an exclusion into a failure.
        }

        results.add(
          RepositorySourceValidation(sourcePath: path, diagnostics: diagnostics),
        );
      }
    } finally {
      collection.dispose();
    }

    return results;
  }
}