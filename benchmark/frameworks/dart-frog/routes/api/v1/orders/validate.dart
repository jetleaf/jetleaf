import 'package:dart_frog/dart_frog.dart';

Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.post) return Response(statusCode: 405);
  final body = await context.request.json() as Map<String, dynamic>;
  for (final f in ['orderId', 'customerId', 'currency', 'status', 'createdAt']) {
    if ((body[f] as String?)?.isEmpty ?? true) return Response.json(statusCode: 400, body: {'error': 'required string field is empty'});
  }
  for (final f in ['shippingCountry', 'shippingCity', 'shippingZip']) {
    if ((body[f] as String?)?.isEmpty ?? true) return Response.json(statusCode: 400, body: {'error': 'shipping address is incomplete'});
  }
  final priority = body['priority'];
  if (priority is! int || priority < 0 || priority > 9) return Response.json(statusCode: 400, body: {'error': 'priority out of range'});
  final items = body['items'];
  if (items is! List || items.isEmpty) return Response.json(statusCode: 400, body: {'error': 'order must contain at least one item'});
  var subtotal = 0.0;
  for (final item in items.cast<Map<String, dynamic>>()) {
    final sku = item['sku'] as String? ?? '';
    final qty = item['quantity'];
    final price = item['unitPrice'];
    if (sku.isEmpty || qty is! int || qty <= 0 || price is! num || price <= 0) {
      return Response.json(statusCode: 400, body: {'error': 'invalid line item'});
    }
    subtotal += qty * price.toDouble();
  }
  final discount = body['couponCode'] == 'SAVE10' ? subtotal * 0.10 : 0.0;
  final total = double.parse((subtotal - discount).toStringAsFixed(2));
  return Response.json(body: {'valid': true, 'total': total, 'currency': body['currency'], 'itemCount': items.length});
}
