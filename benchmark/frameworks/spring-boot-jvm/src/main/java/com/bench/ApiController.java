package com.bench;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("/api/v1")
public class ApiController {
    private final JdbcTemplate jdbc;
    private final TransactionTemplate tx;

    public ApiController(JdbcTemplate jdbc, TransactionTemplate tx) {
        this.jdbc = jdbc;
        this.tx = tx;
    }

    @GetMapping("/ping")
    public Map<String, Object> ping() {
        return Map.of("status", "ok");
    }

    @PostMapping("/orders/validate")
    public ResponseEntity<?> validate(@RequestBody Models.OrderRequest req) {
        if (isEmpty(req.orderId()) || isEmpty(req.customerId()) || isEmpty(req.currency()) || isEmpty(req.status()) || isEmpty(req.createdAt()))
            return ResponseEntity.badRequest().body(Map.of("error", "required string field is empty"));
        if (isEmpty(req.shippingCountry()) || isEmpty(req.shippingCity()) || isEmpty(req.shippingZip()))
            return ResponseEntity.badRequest().body(Map.of("error", "shipping address is incomplete"));
        if (req.priority() < 0 || req.priority() > 9)
            return ResponseEntity.badRequest().body(Map.of("error", "priority out of range"));
        if (req.items() == null || req.items().isEmpty())
            return ResponseEntity.badRequest().body(Map.of("error", "order must contain at least one item"));
        double subtotal = 0;
        for (var item : req.items()) {
            if (isEmpty(item.sku()) || item.quantity() <= 0 || item.unitPrice() <= 0)
                return ResponseEntity.badRequest().body(Map.of("error", "invalid line item"));
            subtotal += item.quantity() * item.unitPrice();
        }
        double discount = "SAVE10".equals(req.couponCode()) ? subtotal * 0.10 : 0.0;
        double total = Math.round((subtotal - discount) * 100.0) / 100.0;
        return ResponseEntity.ok(Map.of("valid", true, "total", total, "currency", req.currency(), "itemCount", req.items().size()));
    }

    @GetMapping("/users/{id}")
    public ResponseEntity<?> user(@PathVariable String id) {
        int uid;
        try { uid = Integer.parseInt(id); } catch (Exception e) { return ResponseEntity.badRequest().body(Map.of("error", "invalid id")); }
        var rows = jdbc.queryForList("SELECT id, name, email, active FROM users WHERE id = ?", uid);
        if (rows.isEmpty()) return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "not found"));
        var row = rows.get(0);
        return ResponseEntity.ok(Map.of("id", ((Number) row.get("id")).intValue(), "name", row.get("name"), "email", row.get("email"), "active", row.get("active")));
    }

    @PostMapping("/audit")
    public ResponseEntity<?> audit(@RequestBody Models.AuditRequest req) {
        Integer id = tx.execute(status -> jdbc.queryForObject(
                "INSERT INTO audit_events(actor, action, metadata, created_at) VALUES (?, ?, ?, NOW()) RETURNING id",
                Integer.class, req.actor(), req.action(), req.metadata()));
        return ResponseEntity.status(HttpStatus.CREATED).body(Map.of("id", id));
    }

    private static boolean isEmpty(String s) { return s == null || s.isEmpty(); }
}
