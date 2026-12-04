package com.bench;

import java.util.List;
import java.util.Map;

public class Models {
    public record OrderItem(String sku, int quantity, double unitPrice) {}
    public record OrderRequest(String orderId, String customerId, String currency, String status, String createdAt,
                               List<OrderItem> items, String shippingCountry, String shippingCity, String shippingZip,
                               String couponCode, String notes, int priority) {}
    public record AuditRequest(String actor, String action, String metadata) {}
    public static Map<String, Object> ping() { return Map.of("status", "ok"); }
}
