import 'dart:convert';

import 'package:postgres/postgres.dart' as pg;
import 'package:serverpod/serverpod.dart';

class PingRoute extends Route {
  PingRoute() : super(methods: {Method.get});
  @override
  Future<Result> handleCall(Session session, Request request) async {
    return Response.ok(
      body: Body.fromString(jsonEncode({'status': 'ok'}), mimeType: MimeType.json),
    );
  }
}

class ValidateRoute extends Route {
  ValidateRoute() : super(methods: {Method.post});
  @override
  Future<Result> handleCall(Session session, Request request) async {
    final body = jsonDecode(await request.readAsString()) as Map<String, dynamic>;
    for (final f in ['orderId','customerId','currency','status','createdAt']) {
      if ((body[f] as String?)?.isEmpty ?? true) {
        return Response(400, body: Body.fromString(jsonEncode({'error':'required string field is empty'}), mimeType: MimeType.json));
      }
    }
    for (final f in ['shippingCountry','shippingCity','shippingZip']) {
      if ((body[f] as String?)?.isEmpty ?? true) {
        return Response(400, body: Body.fromString(jsonEncode({'error':'shipping address is incomplete'}), mimeType: MimeType.json));
      }
    }
    final priority = body['priority'];
    if (priority is! int || priority < 0 || priority > 9) {
      return Response(400, body: Body.fromString(jsonEncode({'error':'priority out of range'}), mimeType: MimeType.json));
    }
    final items = body['items'];
    if (items is! List || items.isEmpty) {
      return Response(400, body: Body.fromString(jsonEncode({'error':'order must contain at least one item'}), mimeType: MimeType.json));
    }
    var subtotal = 0.0;
    for (final item in items.cast<Map<String, dynamic>>()) {
      final sku = item['sku'] as String? ?? '';
      final qty = item['quantity'];
      final price = item['unitPrice'];
      if (sku.isEmpty || qty is! int || qty <= 0 || price is! num || price <= 0) {
        return Response(400, body: Body.fromString(jsonEncode({'error':'invalid line item'}), mimeType: MimeType.json));
      }
      subtotal += qty * price.toDouble();
    }
    final discount = body['couponCode'] == 'SAVE10' ? subtotal * 0.10 : 0.0;
    final total = double.parse((subtotal - discount).toStringAsFixed(2));
    return Response.ok(body: Body.fromString(jsonEncode({'valid':true,'total':total,'currency':body['currency'],'itemCount':items.length}), mimeType: MimeType.json));
  }
}

class UsersRoute extends Route {
  final pg.Pool pool;
  UsersRoute(this.pool) : super(methods: {Method.get});
  @override
  Future<Result> handleCall(Session session, Request request) async {
    final segments = request.url.pathSegments;
    final idStr = segments.isNotEmpty ? segments.last : '';
    final uid = int.tryParse(idStr);
    if (uid == null) {
      return Response(400, body: Body.fromString(jsonEncode({'error':'invalid id'}), mimeType: MimeType.json));
    }
    final result = await pool.execute('SELECT id, name, email, active FROM users WHERE id = \$1', parameters: [uid]);
    if (result.isEmpty) {
      return Response(404, body: Body.fromString(jsonEncode({'error':'not found'}), mimeType: MimeType.json));
    }
    final row = result.first.toColumnMap();
    return Response.ok(body: Body.fromString(jsonEncode({'id':(row['id'] as num).toInt(),'name':row['name'],'email':row['email'],'active':row['active'] as bool? ?? false}), mimeType: MimeType.json));
  }
}

class AuditRoute extends Route {
  final pg.Pool pool;
  AuditRoute(this.pool) : super(methods: {Method.post});
  @override
  Future<Result> handleCall(Session session, Request request) async {
    final body = jsonDecode(await request.readAsString()) as Map<String, dynamic>;
    final id = await pool.runTx((s) async {
      final result = await s.execute(
        'INSERT INTO audit_events(actor, action, metadata, created_at) VALUES (\$1, \$2, \$3, NOW()) RETURNING id',
        parameters: [body['actor'] ?? '', body['action'] ?? '', body['metadata']],
      );
      return (result.first.toColumnMap()['id'] as num).toInt();
    });
    return Response(201, body: Body.fromString(jsonEncode({'id': id}), mimeType: MimeType.json));
  }
}
