/// Request model for `POST /api/v1/audit`.
final class AuditRequest {
  final String actor;
  final String action;
  final String? metadata;

  const AuditRequest({
    required this.actor,
    required this.action,
    this.metadata,
  });

  factory AuditRequest.fromJson(Map<String, Object?> json) => AuditRequest(
        actor: json['actor'] as String? ?? '',
        action: json['action'] as String? ?? '',
        metadata: json['metadata'] as String?,
      );
}
