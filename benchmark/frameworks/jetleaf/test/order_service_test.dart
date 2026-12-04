import 'package:jetleaf_benchmark_application/model/order.dart';
import 'package:jetleaf_benchmark_application/service/order_service.dart';
import 'package:test/test.dart';

OrderRequest sample() => OrderRequest(
      orderId: 'ORD-1',
      customerId: 'CUST-1',
      currency: 'USD',
      status: 'PENDING',
      createdAt: '2026-11-24T10:00:00Z',
      items: const [
        OrderItem(sku: 'SKU-1', quantity: 2, unitPrice: 19.99),
        OrderItem(sku: 'SKU-2', quantity: 1, unitPrice: 5.5),
      ],
      shippingCountry: 'US',
      shippingCity: 'Austin',
      shippingZip: '78701',
      couponCode: '',
      notes: 'benchmark',
      priority: 2,
    );

void main() {
  const service = OrderService();

  test('computes the subtotal without a coupon', () {
    final result = service.validate(sample());
    expect(result.valid, isTrue);
    expect(result.total, 45.48); // 2*19.99 + 5.5
    expect(result.itemCount, 2);
  });

  test('applies the SAVE10 coupon', () {
    final request = OrderRequest(
      orderId: 'ORD-2',
      customerId: 'CUST-2',
      currency: 'USD',
      status: 'PENDING',
      createdAt: '2026-11-24T10:00:00Z',
      items: const [OrderItem(sku: 'SKU-1', quantity: 10, unitPrice: 10.0)],
      shippingCountry: 'US',
      shippingCity: 'Austin',
      shippingZip: '78701',
      couponCode: 'SAVE10',
      notes: '',
      priority: 1,
    );
    expect(service.validate(request).total, 90.0);
  });

  test('rejects an empty order', () {
    final empty = OrderRequest(
      orderId: '',
      customerId: 'C',
      currency: 'USD',
      status: 'P',
      createdAt: 't',
      items: const [],
      shippingCountry: 'US',
      shippingCity: 'A',
      shippingZip: '1',
      couponCode: '',
      notes: '',
      priority: 1,
    );
    expect(() => service.validate(empty), throwsArgumentError);
  });
}
