/// Request and result models for `POST /api/v1/orders/validate`.
///
/// The payload has twelve top-level fields so validation and deserialization
/// cost is representative of a real order submission rather than a toy object.
library;

/// A single line item in an order.
final class OrderItem {
  final String sku;
  final int quantity;
  final double unitPrice;

  const OrderItem({
    required this.sku,
    required this.quantity,
    required this.unitPrice,
  });

  factory OrderItem.fromJson(Map<String, Object?> json) => OrderItem(
        sku: json['sku'] as String? ?? '',
        quantity: (json['quantity'] as num?)?.toInt() ?? 0,
        unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0.0,
      );
}

/// The twelve-field order submission.
final class OrderRequest {
  final String orderId;
  final String customerId;
  final String currency;
  final String status;
  final String createdAt;
  final List<OrderItem> items;
  final String shippingCountry;
  final String shippingCity;
  final String shippingZip;
  final String couponCode;
  final String notes;
  final int priority;

  const OrderRequest({
    required this.orderId,
    required this.customerId,
    required this.currency,
    required this.status,
    required this.createdAt,
    required this.items,
    required this.shippingCountry,
    required this.shippingCity,
    required this.shippingZip,
    required this.couponCode,
    required this.notes,
    required this.priority,
  });

  factory OrderRequest.fromJson(Map<String, Object?> json) => OrderRequest(
        orderId: json['orderId'] as String? ?? '',
        customerId: json['customerId'] as String? ?? '',
        currency: json['currency'] as String? ?? '',
        status: json['status'] as String? ?? '',
        createdAt: json['createdAt'] as String? ?? '',
        items: (json['items'] as List<Object?>?)
                ?.whereType<Map<String, Object?>>()
                .map(OrderItem.fromJson)
                .toList() ??
            const [],
        shippingCountry: json['shippingCountry'] as String? ?? '',
        shippingCity: json['shippingCity'] as String? ?? '',
        shippingZip: json['shippingZip'] as String? ?? '',
        couponCode: json['couponCode'] as String? ?? '',
        notes: json['notes'] as String? ?? '',
        priority: (json['priority'] as num?)?.toInt() ?? 0,
      );
}

/// Result of validating and pricing an order.
final class OrderResult {
  final bool valid;
  final double total;
  final String currency;
  final int itemCount;

  const OrderResult({
    required this.valid,
    required this.total,
    required this.currency,
    required this.itemCount,
  });

  Map<String, Object?> toJson() => {
        'valid': valid,
        'total': total,
        'currency': currency,
        'itemCount': itemCount,
      };
}
