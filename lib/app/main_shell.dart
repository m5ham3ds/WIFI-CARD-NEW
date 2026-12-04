import 'package:material_ui/material_ui.dart';

import '../core/localization/app_strings.dart';
import '../core/theme/app_palette.dart';
import '../features/dashboard/data/dashboard_summary_repository.dart';
import '../features/dashboard/presentation/dashboard_page.dart';
import '../features/operations/presentation/operations_page.dart';
import '../features/routers/data/router_profile_repository.dart';
import '../features/vouchers/data/voucher_repository.dart';
import '../features/vouchers/data/voucher_generation_settings_repository.dart';
import '../features/operations/data/operation_repository.dart';
import '../features/operations/data/verification_session_repository.dart';
import '../features/integrations/application/voucher_verification_service.dart';
import '../features/history/data/history_repository.dart';
import '../features/history/presentation/history_page.dart';
import '../features/integrations/application/integration_service.dart';
import '../features/diagnostics/application/diagnostics_service.dart';
import '../features/routers/presentation/router_profiles_page.dart';
import '../core/security/app_lock_service.dart';
import '../core/security/secure_credential_store.dart';
import '../core/storage/app_settings_repository.dart';
import '../core/storage/backup_service.dart';
import '../core/storage/retention_service.dart';
import '../features/settings/presentation/settings_page.dart';
import '../features/vouchers/presentation/voucher_inventory_page.dart';
import 'app_controller.dart';

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.controller,
    required this.appLockService,
    required this.historyRepository,
    required this.integrationService,
    required this.diagnosticsService,
    required this.dashboardSummaryRepository,
    required this.routerProfileRepository,
    required this.voucherRepository,
    required this.voucherGenerationSettingsRepository,
    required this.operationRepository,
    required this.secureCredentialStore,
    required this.backupService,
    required this.settingsRepository,
    required this.retentionService,
    required this.verificationSessions,
    required this.verificationService,
  });

  final AppController controller;
  final AppLockService appLockService;
  final HistoryRepository historyRepository;
  final IntegrationService integrationService;
  final DiagnosticsService diagnosticsService;
  final DashboardSummaryRepository dashboardSummaryRepository;
  final RouterProfileRepository routerProfileRepository;
  final VoucherRepository voucherRepository;
  final VoucherGenerationSettingsRepository voucherGenerationSettingsRepository;
  final OperationRepository operationRepository;
  final SecureCredentialStore secureCredentialStore;
  final BackupService backupService;
  final AppSettingsRepository settingsRepository;
  final RetentionService retentionService;
  final VerificationSessionRepository verificationSessions;
  final VoucherVerificationService verificationService;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _selectedIndex = 0;

  void _openSection(int index) {
    setState(() => _selectedIndex = index);
  }

  Future<void> _openSettings() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          controller: widget.controller,
          appLockService: widget.appLockService,
          routerRepository: widget.routerProfileRepository,
          integrationService: widget.integrationService,
          diagnosticsService: widget.diagnosticsService,
          backupService: widget.backupService,
          settingsRepository: widget.settingsRepository,
          retentionService: widget.retentionService,
          verificationSessions: widget.verificationSessions,
          verificationService: widget.verificationService,
          voucherRepository: widget.voucherRepository,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final pages = <Widget>[
      DashboardPage(
        onOpenSection: _openSection,
        summaryRepository: widget.dashboardSummaryRepository,
      ),
      RouterProfilesPage(
        repository: widget.routerProfileRepository,
        credentialStore: widget.secureCredentialStore,
      ),
      VoucherInventoryPage(
        repository: widget.voucherRepository,
        routerRepository: widget.routerProfileRepository,
        generationSettingsRepository: widget.voucherGenerationSettingsRepository,
      ),
      OperationsPage(
        repository: widget.operationRepository,
        routerRepository: widget.routerProfileRepository,
      ),
      HistoryPage(repository: widget.historyRepository),
    ];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppPalette.brandSignalRed,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: AppPalette.brandSignalRed.withAlpha(52),
                    blurRadius: 16,
                  ),
                ],
              ),
              child: const Icon(Icons.wifi_tethering, color: Colors.white),
            ),
            const SizedBox(width: 11),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.appName,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
                Text(
                  strings.tagline,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: strings.settings,
            onPressed: _openSettings,
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: _selectedIndex,
          children: pages,
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _openSection,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.space_dashboard_outlined),
            selectedIcon: const Icon(Icons.space_dashboard_rounded),
            label: strings.dashboard,
          ),
          NavigationDestination(
            icon: const Icon(Icons.router_outlined),
            selectedIcon: const Icon(Icons.router_rounded),
            label: strings.routers,
          ),
          NavigationDestination(
            icon: const Icon(Icons.confirmation_number_outlined),
            selectedIcon: const Icon(Icons.confirmation_number_rounded),
            label: strings.vouchers,
          ),
          NavigationDestination(
            icon: const Icon(Icons.track_changes_outlined),
            selectedIcon: const Icon(Icons.track_changes_rounded),
            label: strings.operations,
          ),
          NavigationDestination(
            icon: const Icon(Icons.history_outlined),
            selectedIcon: const Icon(Icons.history_rounded),
            label: strings.historyTab,
          ),
        ],
      ),
    );
  }
}
