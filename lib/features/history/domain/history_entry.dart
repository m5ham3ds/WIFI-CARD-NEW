enum HistoryEntrySource { audit, operation }

enum HistoryEntryLevel { info, success, warning, error }

class HistoryEntry {
  const HistoryEntry({
    required this.id,
    required this.source,
    required this.title,
    required this.summary,
    required this.entityType,
    required this.entityId,
    required this.createdAt,
    required this.level,
    this.action = '',
    this.metadataJson,
    this.operationStatus,
  });

  final String id;
  final HistoryEntrySource source;
  final String title;
  final String summary;
  final String entityType;
  final String entityId;
  final DateTime createdAt;
  final HistoryEntryLevel level;
  final String action;
  final String? metadataJson;
  final String? operationStatus;
}
