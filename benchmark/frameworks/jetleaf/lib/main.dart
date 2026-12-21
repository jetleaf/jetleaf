import 'package:jetleaf/jetleaf.dart';

import './benchmark_app.dart';

// Generated AOT pod registrar. Produced by `dart run jetleaf_tools build`.
import './_jetleaf/main.dart';

/// Entry point used by the compiled benchmark binary.
///
/// The HTTP server keeps the event loop alive; the context must not be closed
/// here or the server would shut down immediately after startup.
Future<void> main(List<String> args) async {
  await JetleafApplication.run(
    BenchmarkApplication(),
    args,
    aotRegistrar: registerGeneratedArtifacts,
  );
}