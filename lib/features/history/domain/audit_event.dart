class AuditEvent {
  const AuditEvent({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.action,
    required this.summary,
    required this.createdAt,
    this.metadataJson,
  });

  final String id;
  final String entityType;
  final String entityId;
  final String action;
  final String summary;
  final String? metadataJson;
  final DateTime createdAt;
}
