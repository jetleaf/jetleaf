import 'package:jetleaf/jetleaf.dart';
import 'package:postgres/postgres.dart';

import '../model/audit.dart';

/// Performs the transactional insert for `POST /api/v1/audit`.
@Service()
class AuditService {
  final Pool<void> _pool;

  const AuditService(this._pool);

  /// Inserts one audit row inside a real database transaction and returns the
  /// generated id.
  Future<int> record(AuditRequest request) async {
    return _pool.runTx((session) async {
      final result = await session.execute(
        'INSERT INTO audit_events(actor, action, metadata, created_at) '
        'VALUES (\$1, \$2, \$3, NOW()) RETURNING id',
        parameters: [request.actor, request.action, request.metadata],
      );
      return (result.first.toColumnMap()['id'] as num).toInt();
    });
  }
}
