import '../core/platform/foreground_session_service.dart';
import '../core/platform/wifi_connectivity.dart';
import '../core/security/app_lock_service.dart';
import '../core/security/secure_credential_store.dart';
import '../core/security/voucher_code_protector.dart';
import '../core/storage/app_database.dart';
import '../core/storage/app_settings_repository.dart';
import '../core/storage/backup_service.dart';
import '../core/storage/retention_service.dart';
import '../features/dashboard/data/dashboard_summary_repository.dart';
import '../features/history/data/audit_repository.dart';
import '../features/history/data/history_repository.dart';
import '../features/integrations/data/integration_registry.dart';
import '../features/integrations/data/voucher_issuer_registry.dart';
import '../features/integrations/data/voucher_verifier_registry.dart';
import '../features/integrations/application/integration_service.dart';
import '../features/integrations/application/voucher_issuance_service.dart';
import '../features/integrations/application/voucher_verification_service.dart';
import '../features/diagnostics/application/diagnostics_service.dart';
import '../features/operations/data/operation_repository.dart';
import '../features/operations/data/legacy_test_repository.dart';
import '../features/operations/application/legacy_voucher_test_engine.dart';
import '../features/operations/data/verification_session_repository.dart';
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
    required this.backup,
    required this.retention,
    required this.secureCredentials,
    required this.routerProfiles,
    required this.vouchers,
    required this.voucherGenerationSettings,
    required this.voucherIssuers,
    required this.voucherIssuance,
    required this.voucherVerifiers,
    required this.verificationSessions,
    required this.voucherVerification,
    required this.operations,
    required this.audit,
    required this.history,
    required this.integrationRegistry,
    required this.integrations,
    required this.diagnostics,
    required this.dashboardSummary,
    required this.legacyTestRepository,
    required this.legacyTestEngine,
  });

  final AppDatabase database;
  final AppLockService appLock;
  final AppSettingsRepository settings;
  final BackupService backup;
  final RetentionService retention;
  final SecureCredentialStore secureCredentials;
  final RouterProfileRepository routerProfiles;
  final VoucherRepository vouchers;
  final VoucherGenerationSettingsRepository voucherGenerationSettings;
  final VoucherIssuerRegistry voucherIssuers;
  final VoucherIssuanceService voucherIssuance;
  final VoucherVerifierRegistry voucherVerifiers;
  final VerificationSessionRepository verificationSessions;
  final VoucherVerificationService voucherVerification;
  final OperationRepository operations;
  final AuditRepository audit;
  final HistoryRepository history;
  final IntegrationRegistry integrationRegistry;
  final IntegrationService integrations;
  final DiagnosticsService diagnostics;
  final DashboardSummaryRepository dashboardSummary;
  final LegacyTestRepository legacyTestRepository;
  final LegacyVoucherTestEngine legacyTestEngine;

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
    final operationRepository = SqliteOperationRepository(database);
    final verificationSessions = VerificationSessionRepository(
      database,
      auditRepository: audit,
    );
    final voucherVerifiers = VoucherVerifierRegistry();
    final foregroundSessionService = ForegroundSessionService();
    final voucherIssuance = VoucherIssuanceService(
      routerProfiles: routerProfiles,
      credentialStore: secureCredentials,
      vouchers: voucherRepository,
      registry: voucherIssuers,
      auditRepository: audit,
    );
    final voucherVerification = VoucherVerificationService(
      routerProfiles: routerProfiles,
      credentialStore: secureCredentials,
      vouchers: voucherRepository,
      registry: voucherVerifiers,
      sessions: verificationSessions,
      operations: operationRepository,
      auditRepository: audit,
      isWifiConnected: WifiConnectivity().isConnected,
      foregroundService: foregroundSessionService,
    );
    await voucherVerification.recoverInterruptedSessions();
    final legacyTestRepository = LegacyTestRepository(database);
    await legacyTestRepository.recoverInterruptedSessions();
    final legacyTestEngine = LegacyVoucherTestEngine(legacyTestRepository);
    await legacyTestEngine.initialize();
    final backup = BackupService(
      database: database,
      vouchers: voucherRepository,
    );
    final retention = RetentionService(
      database: database,
      settings: settings,
    );
    await retention.applyConfiguredRetention();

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
      backup: backup,
      retention: retention,
      secureCredentials: secureCredentials,
      routerProfiles: routerProfiles,
      voucherGenerationSettings:
          SqliteVoucherGenerationSettingsRepository(database),
      voucherIssuers: voucherIssuers,
      voucherIssuance: voucherIssuance,
      voucherVerifiers: voucherVerifiers,
      verificationSessions: verificationSessions,
      voucherVerification: voucherVerification,
      vouchers: voucherRepository,
      operations: operationRepository,
      audit: audit,
      history: history,
      integrationRegistry: integrationRegistry,
      integrations: integrations,
      diagnostics: diagnostics,
      dashboardSummary: DashboardSummaryRepository(database),
      legacyTestRepository: legacyTestRepository,
      legacyTestEngine: legacyTestEngine,
    );
  }

  Future<void> close() async {
    await legacyTestEngine.dispose();
    await database.close();
  }
}
