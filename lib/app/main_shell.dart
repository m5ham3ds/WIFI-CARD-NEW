import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/localization/app_strings.dart';
import '../features/dashboard/data/dashboard_summary_repository.dart';
import '../features/dashboard/presentation/home_dashboard_page.dart';
import '../features/history/data/history_repository.dart';
import '../features/history/presentation/history_page.dart';
import '../features/integrations/application/integration_service.dart';
import '../features/integrations/application/voucher_verification_service.dart';
import '../features/operations/data/operation_repository.dart';
import '../features/operations/data/verification_session_repository.dart';
import '../features/operations/presentation/operations_page.dart';
import '../features/operations/presentation/verification_sessions_page.dart';
import '../features/routers/data/router_profile_repository.dart';
import '../features/routers/presentation/router_profiles_page.dart';
import '../features/vouchers/data/voucher_generation_settings_repository.dart';
import '../features/vouchers/data/voucher_repository.dart';
import '../features/vouchers/presentation/voucher_inventory_page.dart';
import '../features/diagnostics/application/diagnostics_service.dart';
import '../core/security/app_lock_service.dart';
import '../core/security/secure_credential_store.dart';
import '../core/storage/app_settings_repository.dart';
import '../core/storage/backup_service.dart';
import '../core/storage/retention_service.dart';
import '../features/settings/presentation/settings_page.dart';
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
  // Primary destinations deliberately mirror the legacy app:
  // Home, Test, History, Settings.
  int _selectedIndex = 0;

  void _selectTab(int index) {
    if (index < 0 || index > 3 || index == _selectedIndex) return;
    setState(() => _selectedIndex = index);
  }

  void _openDashboardSection(int section) {
    // Keep the dashboard's existing quick actions functional while moving
    // router management out of the primary bottom-navigation destinations.
    if (section == 1) {
      _openStandalonePage(
        RouterProfilesPage(
          repository: widget.routerProfileRepository,
          credentialStore: widget.secureCredentialStore,
        ),
      );
    } else if (section == 2) {
      _openStandalonePage(
        VoucherInventoryPage(
          repository: widget.voucherRepository,
          routerRepository: widget.routerProfileRepository,
          generationSettingsRepository: widget.voucherGenerationSettingsRepository,
        ),
      );
    }
  }

  void _openStandalonePage(Widget page) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          // Feature pages render their own in-page heading. This toolbar
          // supplies only the expected back affordance.
          appBar: AppBar(title: const SizedBox.shrink()),
          body: SafeArea(child: page),
        ),
      ),
    );
  }

  String _titleFor(AppStrings strings) => switch (_selectedIndex) {
        0 => strings.appName,
        1 => strings.testTab,
        2 => strings.historyTitle,
        3 => strings.settings,
        _ => strings.appName,
      };

  Widget _buildSettingsPage() => SettingsPage(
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
        showAppBar: false,
      );

  Widget _buildTestPage() => VerificationSessionsPage(
        routerRepository: widget.routerProfileRepository,
        voucherRepository: widget.voucherRepository,
        sessionRepository: widget.verificationSessions,
        verificationService: widget.verificationService,
        showAppBar: false,
      );

  Widget _buildDrawer(AppStrings strings) {
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(context).dividerColor,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.wifi_tethering_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.appName,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          strings.tagline,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  _drawerItem(
                    strings.dashboard,
                    Icons.home_outlined,
                    selected: _selectedIndex == 0,
                    onTap: () {
                      Navigator.of(context).pop();
                      _selectTab(0);
                    },
                  ),
                  _drawerItem(
                    strings.testTab,
                    Icons.play_circle_outline_rounded,
                    selected: _selectedIndex == 1,
                    onTap: () {
                      Navigator.of(context).pop();
                      _selectTab(1);
                    },
                  ),
                  _drawerItem(
                    strings.historyTab,
                    Icons.history_rounded,
                    selected: _selectedIndex == 2,
                    onTap: () {
                      Navigator.of(context).pop();
                      _selectTab(2);
                    },
                  ),
                  _drawerItem(
                    strings.routerProfilesTitle,
                    Icons.router_outlined,
                    onTap: () {
                      Navigator.of(context).pop();
                      _openStandalonePage(
                        RouterProfilesPage(
                          repository: widget.routerProfileRepository,
                          credentialStore: widget.secureCredentialStore,
                        ),
                      );
                    },
                  ),
                  _drawerItem(
                    strings.settings,
                    Icons.settings_outlined,
                    selected: _selectedIndex == 3,
                    onTap: () {
                      Navigator.of(context).pop();
                      _selectTab(3);
                    },
                  ),
                  const Divider(height: 20),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(18, 4, 18, 8),
                    child: Text(
                      strings.additionalTools,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  _drawerItem(
                    strings.voucherInventoryTitle,
                    Icons.confirmation_number_outlined,
                    onTap: () {
                      Navigator.of(context).pop();
                      _openStandalonePage(
                        VoucherInventoryPage(
                          repository: widget.voucherRepository,
                          routerRepository: widget.routerProfileRepository,
                          generationSettingsRepository:
                              widget.voucherGenerationSettingsRepository,
                        ),
                      );
                    },
                  ),
                  _drawerItem(
                    strings.operations,
                    Icons.track_changes_outlined,
                    onTap: () {
                      Navigator.of(context).pop();
                      _openStandalonePage(
                        OperationsPage(
                          repository: widget.operationRepository,
                          routerRepository: widget.routerProfileRepository,
                        ),
                      );
                    },
                  ),
                  const Divider(height: 20),
                  _drawerItem(
                    strings.aboutApp,
                    Icons.info_outline_rounded,
                    onTap: () {
                      Navigator.of(context).pop();
                      showAboutDialog(
                        context: context,
                        applicationName: strings.appName,
                        applicationVersion: '0.9.0+9',
                      );
                    },
                  ),
                  _drawerItem(
                    strings.exitApp,
                    Icons.logout_rounded,
                    onTap: () {
                      Navigator.of(context).pop();
                      _confirmExit(strings);
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                strings.versionLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _drawerItem(
    String title,
    IconData icon, {
    bool selected = false,
    required VoidCallback onTap,
  }) {
    return ListTile(
      selected: selected,
      selectedColor: Theme.of(context).colorScheme.primary,
      leading: Icon(icon),
      title: Text(title),
      onTap: onTap,
      dense: true,
    );
  }

  Future<void> _confirmExit(AppStrings strings) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.exitApp),
        content: Text(strings.exitConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.exitApp),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final pages = <Widget>[
      HomeDashboardPage(
        summaryRepository: widget.dashboardSummaryRepository,
        routerRepository: widget.routerProfileRepository,
        generationSettingsRepository: widget.voucherGenerationSettingsRepository,
        voucherRepository: widget.voucherRepository,
        onOpenTest: () => _selectTab(1),
      ),
      _buildTestPage(),
      HistoryPage(repository: widget.historyRepository),
      _buildSettingsPage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titleFor(strings)),
        leading: Builder(
          builder: (drawerContext) => IconButton(
            tooltip: strings.additionalTools,
            icon: const Icon(Icons.menu_rounded),
            onPressed: () => Scaffold.of(drawerContext).openDrawer(),
          ),
        ),
      ),
      drawer: _buildDrawer(strings),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: _selectedIndex,
          children: pages,
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: strings.dashboard,
          ),
          NavigationDestination(
            icon: const Icon(Icons.play_circle_outline_rounded),
            selectedIcon: const Icon(Icons.play_circle_fill_rounded),
            label: strings.testTab,
          ),
          NavigationDestination(
            icon: const Icon(Icons.history_outlined),
            selectedIcon: const Icon(Icons.history_rounded),
            label: strings.historyTab,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings_rounded),
            label: strings.settings,
          ),
        ],
      ),
    );
  }
}
