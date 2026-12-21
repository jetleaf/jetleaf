# jetleaf_plugin

The build-time plugin SPI shared by the Jetleaf build tool and packages that contribute build behavior.

```dart
import 'package:jetleaf_plugin/jetleaf_plugin.dart';

final class OpenApiExtension extends AbstractPluginExtension {
  @override
  String obtainId() => 'openapi';

  @override
  Set<PluginPhase> resolvePhases() => const {PluginPhase.generation};

  @override
  Future<void> run(PluginContext context) async {
    context.obtainDiagnostics().reportInfo('GEN001', 'generating for ${context.resolvePackageName()}');
  }
}
```

An extension is discovered from the project or its dependencies, validated against the host SPI version, ordered by its `runsAfter` graph and priority, and run at the phases it declares. Output goes through `ArtifactSink` (owner-scoped) and problems through `DiagnosticSink`.

See the `jetleaf_tools` documentation for the host, loader and ordering implementations.

## License

MIT. See [LICENSE](LICENSE).
