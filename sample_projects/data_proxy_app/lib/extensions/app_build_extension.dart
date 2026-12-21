import 'package:jetleaf_plugin/jetleaf_plugin.dart';

/// Project-owned build extension.
///
/// It is discovered by `jl build` from this package, compiled into
/// `.jetleaf/build/extension_entrypoint.dart`, and executed inside
/// `jetleaf_tools` with the project's real build context.
final class AppBuildExtension extends AbstractPluginExtension {
  /// Creates the extension; the no-arg constructor is required.
  const AppBuildExtension();

  @override
  String obtainId() => 'app-build';

  @override
  Future<void> run(PluginContext context) async {
    await context.obtainArtifacts().write(
          relativePath: '.jetleaf/build/app_extension.txt',
          content: 'ran from the data_proxy_app project\n'
              'package: ${context.resolvePackageName()}\n'
              'mode: ${context.resolveMode().name}\n',
          owner: obtainId(),
        );
  }
}