import 'package:jetleaf/jetleaf.dart';
import 'package:jetleaf_resource/jetleaf_resource.dart';
import 'package:jetleaf_web/jetleaf_web.dart';
import './src/metric/metric_statistics.dart';
import './_jetleaf/main.dart';

Future<void> main(List<String> args) async {
  final context = await JetleafApplication.run(
    BuilderApplication(),
    args,
    aotRegistrar: registerGeneratedArtifacts,
  );
  if (context != null) {
    print("Application is up and running");
  }
}

@Configuration()
@EnableResource()
@Author("Evaristus")
@JetleafApplicationStarter()
final class BuilderApplication {
  const BuilderApplication();

  @Pod()
  CorsConfiguration corsConfiguration(@Value('#{ALLOWED_ORIGINS}') String allowedOrigins) {
    return CorsConfiguration(allowedOrigins: allowedOrigins.split(", "));
  }

  @Pod()
  MetricStatistics firestoreStats() => FirestoreStatistics();
}