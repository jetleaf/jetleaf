import 'package:jetleaf/jetleaf.dart';

import '../model/order.dart';

/// Validates and prices order submissions with real CPU work.
@Service()
class OrderService {
  const OrderService();

  /// Validates all twelve fields, computes the line-item subtotal, applies a
  /// coupon discount, and returns the priced result.
  ///
  /// Throws [ArgumentError] when a required field is missing so the controller
  /// can translate it into an HTTP 400.
  OrderResult validate(OrderRequest request) {
    if (request.orderId.isEmpty ||
        request.customerId.isEmpty ||
        request.currency.isEmpty ||
        request.status.isEmpty ||
        request.createdAt.isEmpty) {
      throw ArgumentError('required string field is empty');
    }
    if (request.shippingCountry.isEmpty ||
        request.shippingCity.isEmpty ||
        request.shippingZip.isEmpty) {
      throw ArgumentError('shipping address is incomplete');
    }
    if (request.priority < 0 || request.priority > 9) {
      throw ArgumentError('priority out of range');
    }
    if (request.items.isEmpty) {
      throw ArgumentError('order must contain at least one item');
    }

    var subtotal = 0.0;
    for (final item in request.items) {
      if (item.sku.isEmpty || item.quantity <= 0 || item.unitPrice <= 0) {
        throw ArgumentError('invalid line item');
      }
      subtotal += item.quantity * item.unitPrice;
    }

    final discount = request.couponCode == 'SAVE10' ? subtotal * 0.10 : 0.0;
    return OrderResult(
      valid: true,
      total: double.parse((subtotal - discount).toStringAsFixed(2)),
      currency: request.currency,
      itemCount: request.items.length,
    );
  }
}
