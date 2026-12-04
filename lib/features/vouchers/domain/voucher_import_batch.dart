enum VoucherImportBatchStatus {
  pending,
  completed,
  completedWithErrors,
  failed;

  String get databaseValue => switch (this) {
        VoucherImportBatchStatus.pending => 'pending',
        VoucherImportBatchStatus.completed => 'completed',
        VoucherImportBatchStatus.completedWithErrors => 'completed_with_errors',
        VoucherImportBatchStatus.failed => 'failed',
      };

  static VoucherImportBatchStatus fromDatabase(String value) => switch (value) {
        'completed' => VoucherImportBatchStatus.completed,
        'completed_with_errors' => VoucherImportBatchStatus.completedWithErrors,
        'failed' => VoucherImportBatchStatus.failed,
        _ => VoucherImportBatchStatus.pending,
      };
}

class VoucherImportBatch {
  const VoucherImportBatch({
    required this.id,
    required this.sourceName,
    required this.sourceLabel,
    required this.status,
    required this.totalRows,
    required this.acceptedRows,
    required this.duplicateRows,
    required this.rejectedRows,
    required this.createdAt,
    this.completedAt,
  });

  final String id;
  final String sourceName;
  final String sourceLabel;
  final VoucherImportBatchStatus status;
  final int totalRows;
  final int acceptedRows;
  final int duplicateRows;
  final int rejectedRows;
  final DateTime createdAt;
  final DateTime? completedAt;
}
