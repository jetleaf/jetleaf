import '../context/build_context.dart';
import '../core/abstract_build_extension.dart';

/// {@template jetleaf_build_summary_extension}
/// Built-in extension that writes a short build summary artifact.
///
/// It is the live sample for the extension SPI: the host runs it inside a real
/// project build, the context exposes the project's services, and the artifact
/// goes through the owner-scoped sink.
///
/// Output: `.jetleaf/build/build_summary.txt` with the package, mode, test
/// flag and component/package counts.
/// {@endtemplate}
final class BuildSummaryExtension extends AbstractBuildExtension {
  /// {@macro jetleaf_build_summary_extension}
  const BuildSummaryExtension();

  /// Extension id used by the CLI (`--extension=build-summary`).
  @override
  String obtainId() => 'build-summary';

  /// Writes the summary artifact.
  @override
  Future<void> run(BuildContext context) async {
    final content = StringBuffer()
      ..writeln('package: ${context.resolvePackageName()}')
      ..writeln('mode: ${context.resolveMode().name}')
      ..writeln('forTests: ${context.isForTests()}')
      ..writeln('components: ${context.readComponents().length}')
      ..writeln('packages: ${context.readPackages().readPackageNames().length}');

    await context.obtainArtifacts().write(
          relativePath: '.jetleaf/build/build_summary.txt',
          content: content.toString(),
          owner: obtainId(),
        );
  }
}
