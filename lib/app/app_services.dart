import '../core/security/app_lock_service.dart';
import '../core/security/secure_credential_store.dart';
import '../core/security/voucher_code_protector.dart';
import '../core/storage/app_database.dart';
import '../core/storage/app_settings_repository.dart';
import '../features/dashboard/data/dashboard_summary_repository.dart';
import '../features/history/data/audit_repository.dart';
import '../features/history/data/history_repository.dart';
import '../features/integrations/data/integration_registry.dart';
import '../features/integrations/data/voucher_issuer_registry.dart';
import '../features/integrations/application/integration_service.dart';
import '../features/integrations/application/voucher_issuance_service.dart';
import '../features/diagnostics/application/diagnostics_service.dart';
import '../features/operations/data/operation_repository.dart';
import '../features/routers/data/router_profile_repository.dart';
import '../features/routers/data/sqlite_router_profile_repository.dart';
import '../features/vouchers/data/voucher_repository.dart';
import '../features/vouchers/data/voucher_generation_settings_repository.dart';

/// Application-scoped service graph.
///
/// Repositories share one database connection and one voucher key protector
/// so schema state and encrypted voucher fingerprints stay consistent.
class AppServices {
  AppServices._({
    required this.database,
    required this.appLock,
    required this.settings,
    required this.secureCredentials,
    required this.routerProfiles,
    required this.vouchers,
    required this.voucherGenerationSettings,
    required this.voucherIssuers,
    required this.voucherIssuance,
    required this.operations,
    required this.audit,
    required this.history,
    required this.integrationRegistry,
    required this.integrations,
    required this.diagnostics,
    required this.dashboardSummary,
  });

  final AppDatabase database;
  final AppLockService appLock;
  final AppSettingsRepository settings;
  final SecureCredentialStore secureCredentials;
  final RouterProfileRepository routerProfiles;
  final VoucherRepository vouchers;
  final VoucherGenerationSettingsRepository voucherGenerationSettings;
  final VoucherIssuerRegistry voucherIssuers;
  final VoucherIssuanceService voucherIssuance;
  final OperationRepository operations;
  final AuditRepository audit;
  final HistoryRepository history;
  final IntegrationRegistry integrationRegistry;
  final IntegrationService integrations;
  final DiagnosticsService diagnostics;
  final DashboardSummaryRepository dashboardSummary;

  static Future<AppServices> initialize() async {
    final database = AppDatabase();
    await database.database;

    final settings = SqliteAppSettingsRepository(database);
    final appLock = AppLockService();
    await appLock.initialize();
    final secureCredentials = SecureCredentialStore();
    final audit = AuditRepository(database);
    final codeProtector = VoucherCodeProtector();
    final history = SqliteHistoryRepository(database);
    final routerProfiles = SqliteRouterProfileRepository(
      database,
      auditRepository: audit,
      credentialStore: secureCredentials,
    );
    final integrationRegistry = IntegrationRegistry();
    final voucherIssuers = VoucherIssuerRegistry();
    final integrations = IntegrationService(
      routerProfiles: routerProfiles,
      credentialStore: secureCredentials,
      auditRepository: audit,
      registry: integrationRegistry,
    );
    final voucherRepository = VoucherRepository(
      database,
      codeProtector: codeProtector,
      auditRepository: audit,
    );
    final voucherIssuance = VoucherIssuanceService(
      routerProfiles: routerProfiles,
      credentialStore: secureCredentials,
      vouchers: voucherRepository,
      registry: voucherIssuers,
      auditRepository: audit,
    );
    final diagnostics = DiagnosticsService(
      database: database,
      credentialStore: secureCredentials,
      appLockService: appLock,
      integrationRegistry: integrationRegistry,
    );

    return AppServices._(
      database: database,
      appLock: appLock,
      settings: settings,
      secureCredentials: secureCredentials,
      routerProfiles: routerProfiles,
      voucherGenerationSettings:
          SqliteVoucherGenerationSettingsRepository(database),
      voucherIssuers: voucherIssuers,
      voucherIssuance: voucherIssuance,
      vouchers: voucherRepository,
      operations: SqliteOperationRepository(database),
      audit: audit,
      history: history,
      integrationRegistry: integrationRegistry,
      integrations: integrations,
      diagnostics: diagnostics,
      dashboardSummary: DashboardSummaryRepository(database),
    );
  }

  Future<void> close() => database.close();
}
