import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/localization/app_strings.dart';
import '../core/widgets/app_page_header.dart';
import '../features/dashboard/data/dashboard_summary_repository.dart';
import '../features/dashboard/presentation/home_dashboard_page.dart';
import '../features/history/presentation/history_page.dart';
import '../features/integrations/application/integration_service.dart';
import '../features/integrations/application/voucher_verification_service.dart';
import '../features/operations/data/verification_session_repository.dart';
import '../features/operations/data/legacy_test_repository.dart';
import '../features/operations/application/legacy_voucher_test_engine.dart';
import '../features/operations/presentation/verification_sessions_page.dart';
import '../features/operations/presentation/legacy_test_page.dart';
import '../features/routers/data/router_profile_repository.dart';
import '../features/routers/presentation/router_profiles_page.dart';
import '../features/vouchers/data/voucher_generation_settings_repository.dart';
import '../features/vouchers/data/voucher_repository.dart';
import '../features/diagnostics/application/diagnostics_service.dart';
import '../core/security/app_lock_service.dart';
import '../core/security/secure_credential_store.dart';
import '../core/theme/app_palette.dart';
import '../core/storage/app_settings_repository.dart';
import '../core/storage/data_management_service.dart';
import '../features/settings/presentation/settings_page.dart';
import 'app_controller.dart';

class MainShell extends StatefulWidget {
  const MainShell({
    super.key,
    required this.controller,
    required this.appLockService,
    required this.integrationService,
    required this.diagnosticsService,
    required this.dashboardSummaryRepository,
    required this.routerProfileRepository,
    required this.voucherRepository,
    required this.voucherGenerationSettingsRepository,
    required this.secureCredentialStore,
    required this.settingsRepository,
    required this.dataManagementService,
    required this.verificationSessions,
    required this.verificationService,
    required this.legacyTestRepository,
    required this.legacyTestEngine,
  });

  final AppController controller;
  final AppLockService appLockService;
  final IntegrationService integrationService;
  final DiagnosticsService diagnosticsService;
  final DashboardSummaryRepository dashboardSummaryRepository;
  final RouterProfileRepository routerProfileRepository;
  final VoucherRepository voucherRepository;
  final VoucherGenerationSettingsRepository voucherGenerationSettingsRepository;
  final SecureCredentialStore secureCredentialStore;
  final AppSettingsRepository settingsRepository;
  final DataManagementService dataManagementService;
  final VerificationSessionRepository verificationSessions;
  final VoucherVerificationService verificationService;
  final LegacyTestRepository legacyTestRepository;
  final LegacyVoucherTestEngine legacyTestEngine;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  static const EventChannel _legacyTestNavigationChannel =
      EventChannel('wifi_card/legacy_test_navigation');
  static const MethodChannel _legacyTestNavigationControl =
      MethodChannel('wifi_card/legacy_test_navigation_control');

  StreamSubscription<dynamic>? _legacyTestNavigationSubscription;
  StreamSubscription<LegacyTestProgress>? _legacyTestProgressSubscription;
  String _observedLegacySessionId = '';
  String _observedLegacyStatus = 'standby';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final initialProgress = widget.legacyTestEngine.snapshot;
    _observedLegacySessionId = initialProgress.sessionId;
    _observedLegacyStatus = initialProgress.status;
    _legacyTestProgressSubscription =
        widget.legacyTestEngine.progress.listen(_handleLegacyTestProgress);
    _legacyTestNavigationSubscription =
        _legacyTestNavigationChannel.receiveBroadcastStream().listen(
      (event) {
        if (mounted && event == 'open_legacy_test') {
          _selectTab(1);
        }
      },
      onError: (_) {},
    );
    _consumePendingLegacyTestNavigation();
  }

  Future<void> _consumePendingLegacyTestNavigation() async {
    try {
      final shouldOpen = await _legacyTestNavigationControl
          .invokeMethod<bool>('consumePending');
      if (shouldOpen == true && mounted) _selectTab(1);
    } catch (_) {
      // The event channel remains the primary live path; this query covers
      // activity recreation while the cached Flutter engine stays alive.
    }
  }

  void _handleLegacyTestProgress(LegacyTestProgress progress) {
    final newlyCancelled = progress.status == 'cancelled' &&
        progress.sessionId.isNotEmpty &&
        (progress.sessionId != _observedLegacySessionId ||
            _observedLegacyStatus != 'cancelled');

    _observedLegacySessionId = progress.sessionId;
    _observedLegacyStatus = progress.status;

    if (newlyCancelled &&
        mounted &&
        _selectedIndex == 1 &&
        !_showRoutersPage) {
      _selectTab(0);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _consumePendingLegacyTestNavigation();
      // The service may have completed cancellation while the app was in
      // the background. Reconcile the latest snapshot before the user resumes.
      _handleLegacyTestProgress(widget.legacyTestEngine.snapshot);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _legacyTestNavigationSubscription?.cancel();
    _legacyTestProgressSubscription?.cancel();
    super.dispose();
  }

  // Primary destinations deliberately mirror the legacy app:
  // Home, Test, History, Settings.
  int _selectedIndex = 0;
  bool _showRoutersPage = false;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  void _selectTab(int index) {
    if (index < 0 || index > 3) return;
    if (index == _selectedIndex && !_showRoutersPage) return;
    setState(() {
      _selectedIndex = index;
      _showRoutersPage = false;
    });
  }

  void _openRoutersPage() {
    if (_showRoutersPage) return;
    setState(() => _showRoutersPage = true);
  }

  Widget _buildRoutersPage() => RouterProfilesPage(
        repository: widget.routerProfileRepository,
        credentialStore: widget.secureCredentialStore,
        onOpenDrawer: () => _scaffoldKey.currentState?.openEndDrawer(),
      );

  String _titleFor(AppStrings strings) => switch (_selectedIndex) {
        0 => strings.appName,
        1 => strings.testTab,
        2 => strings.historyTitle,
        3 => strings.settings,
        _ => strings.appName,
      };

  String _subtitleFor(AppStrings strings) => switch (_selectedIndex) {
        0 => strings.homeHeaderSubtitle,
        1 => strings.testHeaderSubtitle,
        2 => strings.historyHeaderSubtitle,
        3 => strings.settingsHeaderSubtitle,
        _ => strings.homeHeaderSubtitle,
      };

  Widget _buildPageHeader(BuildContext headerContext, AppStrings strings) {
    if (_showRoutersPage) return const SizedBox.shrink();
    return AppPageHeader(
      title: _titleFor(strings),
      subtitle: _subtitleFor(strings),
      actionIcon: Icons.menu_rounded,
      actionTooltip: strings.additionalTools,
      onAction: () => Scaffold.of(headerContext).openEndDrawer(),
    );
  }

  Widget _buildSettingsPage() => SettingsPage(
        controller: widget.controller,
        appLockService: widget.appLockService,
        dataManagementService: widget.dataManagementService,
        routerRepository: widget.routerProfileRepository,
        integrationService: widget.integrationService,
        diagnosticsService: widget.diagnosticsService,
        settingsRepository: widget.settingsRepository,
        verificationSessions: widget.verificationSessions,
        verificationService: widget.verificationService,
        voucherRepository: widget.voucherRepository,
        onOpenRoutersPage: _openRoutersPage,
        showAppBar: false,
      );

  Widget _buildTestPage() => LegacyTestPage(
        engine: widget.legacyTestEngine,
        repository: widget.legacyTestRepository,
        onNavigateHome: () => _selectTab(0),
        showAppBar: false,
      );

  Widget _buildDrawer(AppStrings strings) {
    final colors = Theme.of(context).colorScheme;
    return Drawer(
      width: 320,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              height: 160,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: [
                    Color.lerp(colors.surface, colors.primary, 0.10)!,
                    colors.surface,
                  ],
                ),
                border: Border(
                  bottom: BorderSide(color: colors.primary.withAlpha(82)),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: colors.primary.withAlpha(30),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: colors.primary.withAlpha(120)),
                    ),
                    child: Icon(
                      Icons.wifi_tethering_rounded,
                      color: colors.primary,
                      size: 34,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.appName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: colors.onSurface,
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          strings.tagline,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          style: TextStyle(
                            color: colors.onSurfaceVariant,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colors.primary.withAlpha(22),
                            borderRadius: BorderRadius.circular(30),
                            border: Border.all(color: colors.primary.withAlpha(90)),
                          ),
                          child: Text(
                            strings.drawerBadge,
                            style: TextStyle(
                              color: colors.primary,
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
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
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                children: [
                  _drawerItem(
                    strings.dashboard,
                    strings.drawerHomeSubtitle,
                    Icons.home_rounded,
                    selected: !_showRoutersPage && _selectedIndex == 0,
                    onTap: () {
                      Navigator.of(context).pop();
                      _selectTab(0);
                    },
                  ),
                  _drawerItem(
                    strings.testTab,
                    strings.drawerTestSubtitle,
                    Icons.play_circle_fill_rounded,
                    selected: !_showRoutersPage && _selectedIndex == 1,
                    onTap: () {
                      Navigator.of(context).pop();
                      _selectTab(1);
                    },
                  ),
                  _drawerItem(
                    strings.historyTab,
                    strings.drawerHistorySubtitle,
                    Icons.history_rounded,
                    selected: !_showRoutersPage && _selectedIndex == 2,
                    onTap: () {
                      Navigator.of(context).pop();
                      _selectTab(2);
                    },
                  ),
                  _drawerItem(
                    strings.routerProfilesTitle,
                    strings.drawerRoutersSubtitle,
                    Icons.router_rounded,
                    selected: _showRoutersPage,
                    onTap: () {
                      Navigator.of(context).pop();
                      _openRoutersPage();
                    },
                  ),
                  _drawerItem(
                    strings.settings,
                    strings.drawerSettingsSubtitle,
                    Icons.settings_rounded,
                    selected: !_showRoutersPage && _selectedIndex == 3,
                    onTap: () {
                      Navigator.of(context).pop();
                      _selectTab(3);
                    },
                  ),
                  const SizedBox(height: 8),
                  _drawerItem(
                    strings.aboutApp,
                    strings.drawerAboutSubtitle,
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
                    strings.drawerExitSubtitle,
                    Icons.logout_rounded,
                    isExit: true,
                    onTap: () {
                      Navigator.of(context).pop();
                      _confirmExit(strings);
                    },
                  ),
                ],
              ),
            ),
            Container(
              height: 64,
              width: double.infinity,
              alignment: AlignmentDirectional.centerStart,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border(
                  top: BorderSide(color: colors.outlineVariant.withAlpha(100)),
                ),
              ),
              child: Text(
                strings.versionLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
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
    String subtitle,
    IconData icon, {
    bool selected = false,
    bool isExit = false,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    final accent = colors.primary;
    final borderColor = selected
        ? accent
        : isExit
            ? colors.error.withAlpha(100)
            : colors.outlineVariant;
    final backgroundColor = selected
        ? accent.withAlpha(Theme.of(context).brightness == Brightness.dark ? 28 : 18)
        : isExit
            ? colors.error.withAlpha(12)
            : colors.surfaceContainerLow;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: selected
                        ? accent
                        : isExit
                            ? colors.error.withAlpha(24)
                            : colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: selected
                        ? colors.onPrimary
                        : isExit
                            ? colors.error
                            : colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left_rounded
                      : Icons.chevron_right_rounded,
                  size: 16,
                  color: selected ? colors.onPrimary : colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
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
        legacyTestEngine: widget.legacyTestEngine,
        legacyTestRepository: widget.legacyTestRepository,
        secureCredentialStore: widget.secureCredentialStore,
        settingsRepository: widget.settingsRepository,
        onOpenTest: () => _selectTab(1),
      ),
      _buildTestPage(),
      HistoryPage(
        sessionsRepository: widget.verificationSessions,
        legacyTestRepository: widget.legacyTestRepository,
        routerRepository: widget.routerProfileRepository,
      ),
      _buildSettingsPage(),
      _buildRoutersPage(),
    ];

    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        final scaffold = _scaffoldKey.currentState;
        if (scaffold?.isEndDrawerOpen ?? false) {
          scaffold?.closeEndDrawer();
          return;
        }
        if (_showRoutersPage) {
          setState(() => _showRoutersPage = false);
          return;
        }
        if (_selectedIndex != 0) {
          _selectTab(0);
          return;
        }
        _confirmExit(strings);
      },
      child: Scaffold(
      key: _scaffoldKey,
      endDrawer: _buildDrawer(strings),
      drawerEnableOpenDragGesture: false,
      // The end drawer's built-in drag recognizer starts only at its logical end edge.
      endDrawerEnableOpenDragGesture: true,
      body: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          children: [
            Builder(builder: (headerContext) => _buildPageHeader(headerContext, strings)),
            Expanded(
              child: IndexedStack(
                index: _showRoutersPage ? 4 : _selectedIndex,
                children: pages,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: NavigationBar(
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
      ),
      ),
    );
  }
}

