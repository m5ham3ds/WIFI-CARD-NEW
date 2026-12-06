import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../../history/domain/audit_event.dart';
import '../../integrations/application/voucher_verification_service.dart';
import '../../operations/application/verification_session_control.dart';
import '../../../core/platform/wifi_connectivity.dart';
import '../../../core/platform/foreground_session_service.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../routers/domain/router_profile.dart';
import '../../vouchers/data/voucher_generation_settings_repository.dart';
import '../../vouchers/data/voucher_repository.dart';
import '../../vouchers/domain/voucher_draft.dart';
import '../../vouchers/domain/voucher_generation_settings.dart';
import '../data/dashboard_summary_repository.dart';

class HomeDashboardPage extends StatefulWidget {
  const HomeDashboardPage({
    super.key,
    required this.summaryRepository,
    required this.routerRepository,
    required this.generationSettingsRepository,
    required this.voucherRepository,
    required this.verificationService,
    required this.onOpenTest,
  });

  final DashboardSummaryRepository summaryRepository;
  final RouterProfileRepository routerRepository;
  final VoucherGenerationSettingsRepository generationSettingsRepository;
  final VoucherRepository voucherRepository;
  final VoucherVerificationService verificationService;
  final VoidCallback onOpenTest;

  @override
  State<HomeDashboardPage> createState() => _HomeDashboardPageState();
}

class _HomeDashboardPageState extends State<HomeDashboardPage> {
  final _wifiConnectivity = WifiConnectivity();
  late final StreamSubscription<bool> _wifiSubscription;
  Timer? _generationSaveTimer;

  final _formKey = GlobalKey<FormState>();
  final _prefix = TextEditingController(text: 'D');
  final _length = TextEditingController(text: '6');
  final _count = TextEditingController(text: '50');
  final _charset = TextEditingController(text: '0123456789');

  List<RouterProfile> _routers = const [];
  List<VoucherDraftBatch> _batches = const [];
  DashboardSummary? _summary;
  String? _routerId;
  bool? _wifiConnected;
  bool _loading = true;
  bool _busy = false;
  bool _loadFailed = false;
  String? _message;
  bool _messageIsError = false;
  VerificationSessionRuntimeSnapshot _runtime =
      const VerificationSessionRuntimeSnapshot(active: false);
  late final StreamSubscription<VerificationSessionRuntimeSnapshot>
      _runtimeSubscription;

  RouterProfile? get _selectedRouter {
    for (final router in _routers) {
      if (router.id == _routerId) return router;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _runtime = widget.verificationService.runtimeSnapshot;
    _runtimeSubscription =
        widget.verificationService.runtimeChanges.listen((runtime) {
      if (!mounted) return;
      setState(() => _runtime = runtime);
    });
    _wifiSubscription = _wifiConnectivity.statusChanges.listen(
      (connected) {
        if (!mounted) return;
        setState(() => _wifiConnected = connected);
      },
      onError: (Object _) {
        if (!mounted) return;
        setState(() => _wifiConnected = null);
      },
    );
    _refreshWifi();
    _load();
  }

  @override
  void dispose() {
    _prefix.dispose();
    _length.dispose();
    _count.dispose();
    _charset.dispose();
    _runtimeSubscription.cancel();
    _wifiSubscription.cancel();
    _generationSaveTimer?.cancel();
    super.dispose();
  }

  Future<void> _refreshWifi() async {
    final connected = await _wifiConnectivity.isConnected();
    if (mounted) setState(() => _wifiConnected = connected);
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });

    try {
      final routers = await widget.routerRepository.getAll();
      final summary = await widget.summaryRepository.load();
      final active =
          routers.where((router) => router.isActive).toList(growable: false);

      RouterProfile? selected;
      for (final router in active) {
        if (router.id == _routerId) {
          selected = router;
          break;
        }
      }
      if (selected == null) {
        for (final router in active) {
          if (router.isDefault) {
            selected = router;
            break;
          }
        }
      }
      selected ??= active.isEmpty ? null : active.first;

      VoucherGenerationSettings? settings;
      List<VoucherDraftBatch> batches = const [];
      if (selected != null) {
        settings =
            await widget.generationSettingsRepository.getForRouter(selected.id);
        batches = await widget.voucherRepository.getDraftBatches(
          routerProfileId: selected.id,
          limit: 50,
        );
      }

      if (!mounted) return;
      setState(() {
        _routers = routers;
        _routerId = selected?.id;
        _summary = summary;
        _batches = batches;
        _loading = false;
        _loadFailed = false;
        _message = null;
      });
      if (settings != null) _applySettings(settings);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }

    await _refreshWifi();
  }

  void _applySettings(VoucherGenerationSettings settings) {
    _prefix.text = settings.prefix;
    _length.text = settings.codeLength.toString();
    _count.text = settings.count.toString();
    _charset.text = settings.charset;
  }

  Future<void> _openRouterPicker() async {
    if (_busy) return;
    final available = _routers.where((router) => router.isActive).toList();
    if (available.isEmpty) return;

    final strings = AppStrings.of(context);
    final selectedId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.homeSelectRouter),
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: available.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = available[index];
              final selected = item.id == _routerId;
              return Material(
                color: selected
                    ? Theme.of(context).colorScheme.primary.withAlpha(24)
                    : AppPalette.darkSurfaceRaised,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(dialogContext).pop(item.id),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected
                            ? Theme.of(context).colorScheme.primary
                            : AppPalette.darkBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          color: selected
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                item.name,
                                textAlign: TextAlign.end,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${item.protocol.name.toUpperCase()}://${item.host}:${item.port}',
                                textAlign: TextAlign.end,
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      fontFamily: 'monospace',
                                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          Icons.router_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(strings.cancel),
          ),
        ],
      ),
    );
    if (selectedId != null) await _changeRouter(selectedId);
  }

  Future<void> _changeRouter(String? id) async {
    if (id == null || id == _routerId || _busy) return;
    final previousRouterId = _routerId;
    _generationSaveTimer?.cancel();
    RouterProfile? selected;
    for (final router in _routers) {
      if (router.id == id && router.isActive) {
        selected = router;
        break;
      }
    }
    if (selected == null) return;

    setState(() {
      _routerId = id;
      _batches = const [];
      _message = null;
      _busy = true;
    });

    try {
      await widget.routerRepository.save(selected.copyWith(isDefault: true));
      final settings = await widget.generationSettingsRepository.getForRouter(id);
      final batches = await widget.voucherRepository.getDraftBatches(
        routerProfileId: id,
        limit: 50,
      );
      final routers = await widget.routerRepository.getAll();
      if (!mounted) return;
      _applySettings(settings);
      setState(() {
        _routers = routers;
        _batches = batches;
        _busy = false;
      });
    } catch (_) {
      VoucherGenerationSettings? previousSettings;
      if (previousRouterId != null) {
        try {
          previousSettings = await widget.generationSettingsRepository
              .getForRouter(previousRouterId);
        } catch (_) {
          previousSettings = null;
        }
      }
      if (!mounted) return;
      if (previousSettings != null) _applySettings(previousSettings);
      setState(() {
        _routerId = previousRouterId;
        _busy = false;
        _message = AppStrings.of(context).generationFailed;
        _messageIsError = true;
      });
    }
  }

  String? _integerValidator(String? value, int minimum, int maximum) {
    final parsed = int.tryParse(value ?? '');
    return parsed == null || parsed < minimum || parsed > maximum
        ? AppStrings.of(context).generationFieldInvalid
        : null;
  }

  String? _prefixValidator(String? value) {
    final runes = (value ?? '').runes;
    return runes.length > 32 || runes.any((rune) => rune <= 32 || rune == 127)
        ? AppStrings.of(context).generationFieldInvalid
        : null;
  }

  String? _charsetValidator(String? value) {
    final runes = (value ?? '').runes.toList(growable: false);
    return runes.length < 2 ||
            runes.length > 128 ||
            runes.toSet().length != runes.length ||
            runes.any((rune) => rune <= 32 || rune == 127)
        ? AppStrings.of(context).generationCharacterSetInvalid
        : null;
  }

  VoucherGenerationSettings? _settingsFromCurrentFields() {
    final routerId = _routerId;
    final prefix = _prefix.text;
    final length = int.tryParse(_length.text);
    final count = int.tryParse(_count.text);
    final charset = _charset.text;
    if (routerId == null ||
        _prefixValidator(prefix) != null ||
        length == null || length < 1 || length > 32 ||
        count == null || count < 1 || count > 5000 ||
        _charsetValidator(charset) != null) {
      return null;
    }
    final settings = VoucherGenerationSettings(
      routerProfileId: routerId,
      prefix: prefix,
      codeLength: length,
      count: count,
      charset: charset,
      updatedAt: DateTime.now(),
    );
    try {
      settings.validate();
      return settings;
    } on FormatException {
      return null;
    }
  }

  void _scheduleGenerationSettingsSave(String _) {
    _generationSaveTimer?.cancel();
    if (_busy) return;
    final settings = _settingsFromCurrentFields();
    if (settings == null) return;
    _generationSaveTimer = Timer(const Duration(milliseconds: 450), () async {
      if (!mounted || _busy || _routerId != settings.routerProfileId) return;
      try {
        await widget.generationSettingsRepository.save(settings);
      } catch (_) {
        if (mounted) {
          _showMessage(AppStrings.of(context).genericSaveError, error: true);
        }
      }
    });
  }

  VoucherGenerationSettings? _readSettings() {
    if (_selectedRouter == null ||
        _formKey.currentState?.validate() != true) {
      return null;
    }
    final settings = VoucherGenerationSettings(
      routerProfileId: _routerId!,
      prefix: _prefix.text,
      codeLength: int.parse(_length.text),
      count: int.parse(_count.text),
      charset: _charset.text,
      updatedAt: DateTime.now(),
    );
    try {
      settings.validate();
      return settings;
    } on FormatException {
      _showMessage(
        AppStrings.of(context).generationInvalidSettings,
        error: true,
      );
      return null;
    }
  }

  Future<void> _saveSettings() async {
    if (_busy) return;
    _generationSaveTimer?.cancel();
    final settings = _readSettings();
    if (settings == null) return;

    setState(() => _busy = true);
    try {
      await widget.generationSettingsRepository.save(settings);
      if (!mounted) return;
      _showMessage(AppStrings.of(context).generationSaved);
    } catch (_) {
      if (!mounted) return;
      _showMessage(AppStrings.of(context).genericSaveError, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _generateDrafts() async {
    if (_busy) return;
    _generationSaveTimer?.cancel();
    final settings = _readSettings();
    final router = _selectedRouter;
    if (settings == null || router == null) return;

    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await widget.generationSettingsRepository.save(settings);
      final batch = await widget.voucherRepository.createDraftBatch(
        routerProfileId: router.id,
        routerName: router.name,
        settings: settings,
      );
      final batches = await widget.voucherRepository.getDraftBatches(
        routerProfileId: router.id,
        limit: 50,
      );
      final summary = await widget.summaryRepository.load();
      if (!mounted) return;
      setState(() {
        _batches = batches;
        _summary = summary;
        _message = AppStrings.of(context).generationCompleted +
            ' (' + batch.requestedCount.toString() + ')';
        _messageIsError = false;
      });
    } on FormatException {
      if (!mounted) return;
      _showMessage(
        AppStrings.of(context).generationInvalidSettings,
        error: true,
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage(
        AppStrings.of(context).generationFailed,
        error: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startVerificationFromHome() async {
    if (_runtime.active || _busy) return;
    final strings = AppStrings.of(context);
    if (_wifiConnected != true) {
      _showMessage(strings.verificationWifiRequired, error: true);
      return;
    }
    final router = _selectedRouter;
    if (router == null || !router.isActive) {
      _showMessage(strings.generationNoRouters, error: true);
      return;
    }
    if (router.integrationKind != RouterIntegrationKind.officialAdminApi ||
        router.protocol != RouterProtocol.https ||
        widget.verificationService.verifiers.isEmpty) {
      _showMessage(strings.verificationNoVerifier, error: true);
      return;
    }

    List<dynamic> issuedVouchers;
    setState(() => _busy = true);
    try {
      issuedVouchers = await widget.voucherRepository
          .getIssuedConfirmedForRouter(router.id, limit: 500);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        _showMessage(strings.verificationLoadFailed, error: true);
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (issuedVouchers.isEmpty) {
      _showMessage(strings.verificationNoVouchers, error: true);
      return;
    }

    final selectedIds = <String>{};
    final confirmedIds = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(strings.homeSelectIssuedVouchers),
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: 420,
            child: Column(
              children: [
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    '${selectedIds.length} / ${issuedVouchers.length}',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.separated(
                    itemCount: issuedVouchers.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final voucher = issuedVouchers[index];
                      final selected = selectedIds.contains(voucher.id);
                      return Container(
                        decoration: BoxDecoration(
                          color: selected
                              ? Theme.of(context).colorScheme.primary.withAlpha(20)
                              : AppPalette.darkSurfaceRaised,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: selected
                                ? Theme.of(context).colorScheme.primary
                                : AppPalette.darkBorder,
                          ),
                        ),
                        child: CheckboxListTile(
                          value: selected,
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(
                            voucher.maskedCode,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            voucher.issuanceSource ?? voucher.sourceLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onChanged: (value) {
                            setDialogState(() {
                              if (value == true) {
                                if (selectedIds.length < 500) {
                                  selectedIds.add(voucher.id);
                                }
                              } else {
                                selectedIds.remove(voucher.id);
                              }
                            });
                          },
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(strings.cancel),
            ),
            FilledButton.icon(
              onPressed: selectedIds.isEmpty
                  ? null
                  : () => Navigator.of(dialogContext)
                      .pop(selectedIds.toList(growable: false)),
              icon: const Icon(Icons.verified_user_outlined),
              label: Text(strings.verificationStart),
            ),
          ],
        ),
      ),
    );
    if (confirmedIds == null || confirmedIds.isEmpty || !mounted) return;

    final labels = ForegroundSessionLabels(
      title: strings.verificationNotificationTitle,
      running: strings.verificationNotificationRunning,
      paused: strings.verificationNotificationPaused,
      waitingForWifi: strings.verificationNotificationWaitingWifi,
      cancelling: strings.verificationNotificationCancelling,
      completed: strings.verificationNotificationCompleted,
      interrupted: strings.verificationNotificationInterrupted,
      interruptedBody: strings.verificationNotificationInterruptedBody,
      pauseAction: strings.verificationNotificationPause,
      resumeAction: strings.verificationNotificationResume,
      cancelAction: strings.verificationNotificationCancel,
      dismissAction: strings.verificationNotificationDismiss,
    );

    final sessionFuture = widget.verificationService.verifyIssuedVouchers(
      routerProfileId: router.id,
      voucherIds: confirmedIds,
      notificationLabels: labels,
    );
    widget.onOpenTest();

    try {
      final result = await sessionFuture;
      if (!mounted) return;
      final message = switch (result.status) {
        VoucherVerificationStartStatus.completed => strings.verificationComplete,
        VoucherVerificationStartStatus.partial => strings.verificationPartial,
        VoucherVerificationStartStatus.cancelled => strings.verificationCancelled,
        VoucherVerificationStartStatus.indeterminate => strings.verificationIndeterminate,
        VoucherVerificationStartStatus.wifiUnavailable => strings.verificationWifiRequired,
        VoucherVerificationStartStatus.verifierMissing => strings.verificationNoVerifier,
        VoucherVerificationStartStatus.vouchersNotConfirmed => strings.verificationNoVouchers,
        _ => strings.verificationFailed,
      };
      _showMessage(
        message,
        error: result.status != VoucherVerificationStartStatus.completed &&
            result.status != VoucherVerificationStartStatus.partial &&
            result.status != VoucherVerificationStartStatus.cancelled,
      );
      final summary = await widget.summaryRepository.load();
      if (mounted) setState(() => _summary = summary);
    } catch (_) {
      if (mounted) _showMessage(strings.verificationFailed, error: true);
    }
  }

  Future<void> _cancelActiveSession() async {
    if (!_runtime.active) return;
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.homeCancelConfirmTitle),
        content: Text(strings.homeCancelConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.homeStopSession),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      widget.verificationService.cancelActiveSession();
      _showMessage(strings.homeCancellationRequested);
    }
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = message;
      _messageIsError = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;

    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_loadFailed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 42, color: colors.error),
              const SizedBox(height: 12),
              Text(strings.dashboardDataError, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(strings.retry),
              ),
            ],
          ),
        ),
      );
    }

    final router = _selectedRouter;
    final summary = _summary;
    final wifiColor = _wifiConnected == true
        ? AppPalette.successDark
        : _wifiConnected == false
            ? colors.error
            : colors.onSurfaceVariant;
    final wifiLabel = _wifiConnected == true
        ? strings.homeWifiConnected
        : _wifiConnected == false
            ? strings.homeWifiDisconnected
            : strings.homeWifiUnknown;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          _HomePanel(
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: wifiColor.withAlpha(24),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: wifiColor.withAlpha(90)),
                  ),
                  child: Icon(
                    _wifiConnected == true
                        ? Icons.wifi_rounded
                        : Icons.wifi_off_rounded,
                    color: wifiColor,
                    size: 25,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.homeConnectionStatus,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        wifiLabel,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: wifiColor,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: strings.retry,
                  onPressed: _refreshWifi,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _HomePanel(
            title: strings.homeActiveRouter,
            icon: Icons.router_rounded,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: _busy ? null : _openRouterPicker,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppPalette.darkSurfaceRaised,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppPalette.darkBorder),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.expand_more_rounded,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            router?.name ?? strings.generationNoRouters,
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          Icons.router_rounded,
                          color: colors.primary,
                          size: 21,
                        ),
                      ],
                    ),
                  ),
                ),
                if (router != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsetsDirectional.fromSTEB(10, 5, 12, 5),
                    decoration: BoxDecoration(
                      color: AppPalette.darkSurfaceRaised,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppPalette.darkBorder),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: strings.homeCopyRouterAddress,
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.copy_rounded, size: 17),
                          onPressed: () async {
                            final endpoint = '${router.protocol.name.toUpperCase()}://${router.host}:${router.port}';
                            await Clipboard.setData(ClipboardData(text: endpoint));
                            if (mounted) {
                              _showMessage(strings.homeRouterAddressCopied);
                            }
                          },
                        ),
                        Expanded(
                          child: SelectableText(
                            '${router.protocol.name.toUpperCase()}://${router.host}:${router.port}',
                            textAlign: TextAlign.end,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontFamily: 'monospace',
                                  color: const Color(0xFFCBD5E1),
                                ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.language_rounded,
                          color: colors.primary,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ] else
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      strings.generationNoRouters,
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _HomePanel(
            title: strings.homeGenerationSettings,
            icon: Icons.tune_rounded,
            child: router == null
                ? Text(
                    strings.generationNoRouters,
                    textAlign: TextAlign.end,
                  )
                : Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        _LegacyGenerationField(
                          controller: _prefix,
                          label: strings.generationPrefix,
                          icon: Icons.sell_outlined,
                          enabled: !_busy,
                          validator: _prefixValidator,
                          onChanged: _scheduleGenerationSettingsSave,
                        ),
                        const SizedBox(height: 10),
                        _LegacyGenerationField(
                          controller: _length,
                          label: strings.generationLength,
                          icon: Icons.tag_rounded,
                          enabled: !_busy,
                          keyboardType: TextInputType.number,
                          validator: (value) => _integerValidator(value, 1, 32),
                          onChanged: _scheduleGenerationSettingsSave,
                        ),
                        const SizedBox(height: 10),
                        _LegacyGenerationField(
                          controller: _charset,
                          label: strings.generationCharset,
                          icon: Icons.abc_rounded,
                          enabled: !_busy,
                          validator: _charsetValidator,
                          onChanged: _scheduleGenerationSettingsSave,
                        ),
                        const SizedBox(height: 10),
                        _LegacyGenerationField(
                          controller: _count,
                          label: strings.generationCount,
                          icon: Icons.confirmation_number_outlined,
                          enabled: !_busy,
                          keyboardType: TextInputType.number,
                          validator: (value) => _integerValidator(value, 1, 5000),
                          onChanged: _scheduleGenerationSettingsSave,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : _saveSettings,
                                icon: const Icon(Icons.save_outlined, size: 18),
                                label: Text(strings.generationSaveSettings),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _busy ? null : _generateDrafts,
                                icon: _busy
                                    ? const SizedBox(
                                        width: 17,
                                        height: 17,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.auto_awesome_rounded, size: 18),
                                label: Text(strings.homeGenerateDrafts),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          if (router != null && _batches.isNotEmpty) ...[
            const SizedBox(height: 10),
            _HomePanel(
              title: strings.homeLatestBatch,
              icon: Icons.inventory_2_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.generationCodes + ': ' +
                        _batches.first.requestedCount.toString(),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _batches.first.createdAt.toLocal().toString().split('.').first,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          _HomePanel(
            title: strings.homeVerificationStatistics,
            icon: Icons.query_stats_rounded,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _HomeMetric(
                        label: strings.homeRejectedResults,
                        value: ((summary?.invalidVerificationCount ?? 0) +
                                (summary?.suspendedVerificationCount ?? 0))
                            .toString(),
                        color: colors.error,
                        icon: Icons.close_rounded,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _HomeMetric(
                        label: strings.verificationValid,
                        value: (summary?.validVerificationCount ?? 0).toString(),
                        color: AppPalette.successDark,
                        icon: Icons.check_rounded,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _HomeMetric(
                        label: strings.homeTotalResults,
                        value: (summary?.totalVerificationCount ?? 0).toString(),
                        color: colors.primary,
                        icon: Icons.analytics_outlined,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HomeStatusChip(
                      icon: Icons.help_outline_rounded,
                      label: strings.homeUnknownResults,
                      value: (summary?.unknownVerificationCount ?? 0).toString(),
                    ),
                    _HomeStatusChip(
                      icon: Icons.inventory_2_outlined,
                      label: strings.homeSavedDrafts,
                      value: (summary?.draftCodeCount ?? 0).toString(),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _HomePanel(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: colors.primary,
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    strings.homeTestEngineNotice,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          height: 1.5,
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_runtime.active) ...[
            _HomeSessionProgressPanel(
              runtime: _runtime,
              strings: strings,
            ),
            const SizedBox(height: 12),
          ],
          _HomePanel(
            title: strings.homeVerificationControls,
            icon: Icons.track_changes_rounded,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            _runtime.active ? _cancelActiveSession : null,
                        icon: const Icon(Icons.stop_circle_outlined),
                        label: Text(strings.homeStopSession),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: colors.error,
                          side: BorderSide(
                            color: _runtime.active
                                ? colors.error
                                : colors.outlineVariant,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy || _runtime.active || _wifiConnected != true
                            ? null
                            : _startVerificationFromHome,
                        icon: const Icon(Icons.play_circle_outline_rounded),
                        label: Text(strings.homeStartTest),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_message != null) ...[
            const SizedBox(height: 12),
            _HomePanel(
              child: Row(
                children: [
                  Icon(
                    _messageIsError
                        ? Icons.error_outline_rounded
                        : Icons.check_circle_outline_rounded,
                    color:
                        _messageIsError ? colors.error : AppPalette.successDark,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_message!)),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          _HomePanel(
            title: strings.recentActivity,
            icon: Icons.terminal_rounded,
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 112),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF05080E)
                    : AppPalette.lightSurfaceRaised,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF141A28)
                      : AppPalette.lightBorder,
                ),
              ),
              child: summary == null || summary.recentActivity.isEmpty
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.terminal_rounded,
                          size: 28,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          strings.emptyActivity,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        for (final event in summary.recentActivity)
                          _ActivityRow(event: event),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            strings.generationDescription,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.5,
                ),
          ),
        ],
      ),
    );
  }
}

class _HomeSessionProgressPanel extends StatelessWidget {
  const _HomeSessionProgressPanel({
    required this.runtime,
    required this.strings,
  });

  final VerificationSessionRuntimeSnapshot runtime;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final progress = runtime.progress;
    final requested = progress?.requestedCount ?? 0;
    final completed = progress?.completedCount ?? 0;
    final ratio = requested <= 0
        ? 0.0
        : (completed / requested).clamp(0.0, 1.0).toDouble();
    final percent = progress == null ? '--' : '${(ratio * 100).round()}%';
    final status = progress == null
        ? strings.homeSessionPreparing
        : switch (progress.state) {
            VerificationExecutionState.running =>
              strings.verificationStatusRunning,
            VerificationExecutionState.paused => strings.verificationPaused,
            VerificationExecutionState.waitingForWifi =>
              strings.verificationWaitingForWifi,
            VerificationExecutionState.cancelling =>
              strings.verificationCancelling,
            VerificationExecutionState.cancelled =>
              strings.verificationCancelled,
            VerificationExecutionState.completed =>
              strings.verificationStatusCompleted,
            VerificationExecutionState.failed =>
              strings.verificationStatusFailed,
          };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppPalette.darkSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.primary.withAlpha(150),
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.homeSessionProgress,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
              Text(
                percent,
                style: TextStyle(
                  color: colors.primary,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            status,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppPalette.darkTextSecondary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: progress == null ? 0 : ratio,
              minHeight: 8,
              backgroundColor: const Color(0xFF161E2E),
              color: colors.primary,
            ),
          ),
          if (progress?.currentItemLabel != null) ...[
            const SizedBox(height: 8),
            Text(
              progress!.currentItemLabel!,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppPalette.darkTextSecondary,
                    fontFamily: 'monospace',
                  ),
            ),
          ],
          if (progress != null) ...[
            const SizedBox(height: 6),
            Text(
              strings.verificationProgressCount(completed, requested),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppPalette.darkTextMuted,
                    fontFamily: 'monospace',
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HomePanel extends StatelessWidget {
  const _HomePanel({this.title, this.icon, required this.child});

  final String? title;
  final IconData? icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant.withAlpha(190)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 19, color: colors.primary),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    title!,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
          ],
          child,
        ],
      ),
    );
  }
}

class _HomeMetric extends StatelessWidget {
  const _HomeMetric({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      decoration: BoxDecoration(
        color: color.withAlpha(15),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withAlpha(110), width: 1.2),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 17),
          const SizedBox(height: 5),
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'monospace',
                ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.25,
                ),
          ),
        ],
      ),
    );
  }
}

class _HomeStatusChip extends StatelessWidget {
  const _HomeStatusChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppPalette.darkSurfaceRaised,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppPalette.darkBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(width: 7),
          Text(
            value,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'monospace',
                ),
          ),
        ],
      ),
    );
  }
}

class _LegacyGenerationField extends StatelessWidget {
  const _LegacyGenerationField({
    required this.controller,
    required this.label,
    required this.icon,
    required this.enabled,
    this.keyboardType,
    this.validator,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool enabled;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        SizedBox(
          width: 128,
          child: TextFormField(
            controller: controller,
            enabled: enabled,
            keyboardType: keyboardType,
            validator: validator,
            onChanged: onChanged,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: colors.outlineVariant),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppPalette.darkSurfaceRaised,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppPalette.darkBorder),
                ),
                child: Icon(icon, color: colors.primary, size: 15),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.event});

  final AuditEvent event;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final eventColor = event.action.contains('failed') ||
            event.action.contains('error')
        ? colors.error
        : event.action.contains('completed') ||
                event.action.contains('created') ||
                event.action.contains('saved')
            ? AppPalette.successDark
            : colors.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Icon(Icons.circle, size: 7, color: eventColor),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.summary,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        height: 1.35,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  event.createdAt.toLocal().toString().split('.').first,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontFamily: 'monospace',
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
