import 'package:dart_frog/dart_frog.dart';
import '../../../lib/db.dart';

Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.post) return Response(statusCode: 405);
  final body = await context.request.json() as Map<String, dynamic>;
  final pool = await db();
  final id = await pool.runTx((session) async {
    final result = await session.execute(
      'INSERT INTO audit_events(actor, action, metadata, created_at) VALUES (\$1, \$2, \$3, NOW()) RETURNING id',
      parameters: [body['actor'] ?? '', body['action'] ?? '', body['metadata']],
    );
    return (result.first.toColumnMap()['id'] as num).toInt();
  });
  return Response.json(statusCode: 201, body: {'id': id});
}
