import 'package:dart_frog/dart_frog.dart';
import '../../../../lib/db.dart';

Future<Response> onRequest(RequestContext context, String id) async {
  if (context.request.method != HttpMethod.get) return Response(statusCode: 405);
  final uid = int.tryParse(id);
  if (uid == null) return Response.json(statusCode: 400, body: {'error': 'invalid id'});
  final pool = await db();
  final result = await pool.execute('SELECT id, name, email, active FROM users WHERE id = \$1', parameters: [uid]);
  if (result.isEmpty) return Response.json(statusCode: 404, body: {'error': 'not found'});
  final row = result.first.toColumnMap();
  return Response.json(body: {
    'id': (row['id'] as num).toInt(),
    'name': row['name'],
    'email': row['email'],
    'active': row['active'] as bool? ?? false,
  });
}
