import 'package:jetleaf/jetleaf.dart';

/// Backs `GET /api/v1/ping`.
///
/// The response is produced through an injected service so the endpoint
/// exercises dependency resolution and serialization, not just a literal.
@Service()
class SystemService {
  const SystemService();

  Map<String, Object?> ping() => <String, Object?>{'status': 'ok'};
}
