enum AdminOperationType {
  voucherImport('voucher_import'),
  voucherExport('voucher_export'),
  backupRestore('backup_restore'),
  officialApiSync('official_api_sync'),
  profileMaintenance('profile_maintenance');

  const AdminOperationType(this.databaseValue);
  final String databaseValue;

  static AdminOperationType fromDatabase(String value) =>
      AdminOperationType.values.firstWhere(
        (type) => type.databaseValue == value,
        orElse: () => AdminOperationType.profileMaintenance,
      );
}

enum AdminOperationStatus {
  queued,
  running,
  completed,
  failed,
  cancelled;

  static AdminOperationStatus fromDatabase(String value) =>
      AdminOperationStatus.values.firstWhere(
        (status) => status.name == value,
        orElse: () => AdminOperationStatus.queued,
      );
}

enum OperationEventLevel {
  info,
  success,
  warning,
  error;
}

class AdminOperation {
  const AdminOperation({
    required this.id,
    required this.type,
    required this.title,
    required this.status,
    required this.sourceLabel,
    required this.completedItems,
    required this.totalItems,
    required this.resultSummary,
    required this.createdAt,
    this.routerProfileId,
    this.routerNameSnapshot,
    this.startedAt,
    this.finishedAt,
  });

  final String id;
  final AdminOperationType type;
  final String title;
  final AdminOperationStatus status;
  final String sourceLabel;
  final int completedItems;
  final int totalItems;
  final String resultSummary;
  final DateTime createdAt;
  final String? routerProfileId;
  final String? routerNameSnapshot;
  final DateTime? startedAt;
  final DateTime? finishedAt;
}

class OperationEvent {
  const OperationEvent({
    required this.id,
    required this.operationId,
    required this.level,
    required this.eventCode,
    required this.message,
    required this.createdAt,
    this.metadataJson,
  });

  final String id;
  final String operationId;
  final OperationEventLevel level;
  final String eventCode;
  final String message;
  final String? metadataJson;
  final DateTime createdAt;
}
