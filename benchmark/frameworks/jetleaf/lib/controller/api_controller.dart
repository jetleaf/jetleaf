import 'package:jetleaf_web/jetleaf_web.dart';

import '../model/audit.dart';
import '../model/order.dart';
import '../service/audit_service.dart';
import '../service/order_service.dart';
import '../service/system_service.dart';
import '../service/user_service.dart';

/// The four standardized benchmark endpoints.
@RestController('/api/v1')
class ApiController {
  final SystemService _system;
  final OrderService _orders;
  final UserService _users;
  final AuditService _audit;

  const ApiController(this._system, this._orders, this._users, this._audit);

  /// Routing plus dependency resolution, with no database access.
  @GetMapping(path: '/ping')
  Future<ResponseBody<Map<String, Object?>>> ping() async =>
      ResponseBody.ok(_system.ping());

  /// JSON deserialization, validation and CPU work.
  @PostMapping(path: '/orders/validate')
  Future<ResponseBody<Object>> validate(@RequestBody() Map<String, Object?> body) async {
    try {
      final result = _orders.validate(OrderRequest.fromJson(body));
      return ResponseBody.ok(result.toJson());
    } on ArgumentError catch (error) {
      return ResponseBody.of(HttpStatus.BAD_REQUEST, {'error': error.message});
    }
  }

  /// One indexed PostgreSQL read mapped to a DTO.
  @GetMapping(path: '/users/{id}')
  Future<ResponseBody<Object>> user(@PathVariable(value: 'id') String id) async {
    final parsed = int.tryParse(id);
    if (parsed == null) {
      return ResponseBody.of(HttpStatus.BAD_REQUEST, {'error': 'invalid id'});
    }
    final row = await _users.findById(parsed);
    if (row == null) {
      return ResponseBody.of(HttpStatus.NOT_FOUND, {'error': 'not found'});
    }
    return ResponseBody.ok(row);
  }

  /// One transactional PostgreSQL insert returning the generated id.
  @PostMapping(path: '/audit')
  Future<ResponseBody<Map<String, Object?>>> audit(
    @RequestBody() Map<String, Object?> body,
  ) async {
    final id = await _audit.record(AuditRequest.fromJson(body));
    return ResponseBody.of(HttpStatus.CREATED, {'id': id});
  }
}
