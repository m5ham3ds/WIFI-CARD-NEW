import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../../history/domain/audit_event.dart';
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
    required this.onOpenTest,
  });

  final DashboardSummaryRepository summaryRepository;
  final RouterProfileRepository routerRepository;
  final VoucherGenerationSettingsRepository generationSettingsRepository;
  final VoucherRepository voucherRepository;
  final VoidCallback onOpenTest;

  @override
  State<HomeDashboardPage> createState() => _HomeDashboardPageState();
}

class _HomeDashboardPageState extends State<HomeDashboardPage> {
  static const _networkChannel = MethodChannel('wifi_card/network');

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

  RouterProfile? get _selectedRouter {
    for (final router in _routers) {
      if (router.id == _routerId) return router;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _prefix.dispose();
    _length.dispose();
    _count.dispose();
    _charset.dispose();
    super.dispose();
  }

  Future<void> _refreshWifi() async {
    try {
      final connected =
          await _networkChannel.invokeMethod<bool>('isWifiConnected');
      if (mounted) setState(() => _wifiConnected = connected);
    } on PlatformException {
      if (mounted) setState(() => _wifiConnected = null);
    } on MissingPluginException {
      if (mounted) setState(() => _wifiConnected = null);
    }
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

  Future<void> _changeRouter(String? id) async {
    if (id == null || id == _routerId || _busy) return;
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
      final settings = await widget.generationSettingsRepository.getForRouter(id);
      final batches = await widget.voucherRepository.getDraftBatches(
        routerProfileId: id,
        limit: 50,
      );
      if (!mounted) return;
      _applySettings(settings);
      setState(() {
        _batches = batches;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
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
                DropdownButtonFormField<String>(
                  initialValue: _routerId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: strings.homeSelectRouter,
                    prefixIcon: const Icon(Icons.router_outlined),
                  ),
                  items: _routers
                      .where((item) => item.isActive)
                      .map(
                        (item) => DropdownMenuItem<String>(
                          value: item.id,
                          child: Text(item.name, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: _busy ? null : _changeRouter,
                ),
                if (router != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withAlpha(90),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.language_rounded, size: 18),
                        const SizedBox(width: 9),
                        Expanded(
                          child: SelectableText(
                            router.protocol.name.toUpperCase() +
                                '://' + router.host + ':' + router.port.toString(),
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  fontFamily: 'monospace',
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else
                  Text(
                    strings.generationNoRouters,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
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
                ? Text(strings.generationNoRouters)
                : Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        TextFormField(
                          controller: _prefix,
                          enabled: !_busy,
                          decoration: InputDecoration(
                            labelText: strings.generationPrefix,
                            prefixIcon: const Icon(Icons.short_text_rounded),
                          ),
                          validator: _prefixValidator,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _length,
                                enabled: !_busy,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: strings.generationLength,
                                  prefixIcon: const Icon(Icons.numbers_rounded),
                                ),
                                validator: (value) =>
                                    _integerValidator(value, 1, 32),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                controller: _count,
                                enabled: !_busy,
                                keyboardType: TextInputType.number,
                                decoration: InputDecoration(
                                  labelText: strings.generationCount,
                                  prefixIcon: const Icon(
                                    Icons.confirmation_number_outlined,
                                  ),
                                ),
                                validator: (value) =>
                                    _integerValidator(value, 1, 5000),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextFormField(
                          controller: _charset,
                          enabled: !_busy,
                          decoration: InputDecoration(
                            labelText: strings.generationCharset,
                            prefixIcon: const Icon(Icons.abc_rounded),
                          ),
                          validator: _charsetValidator,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _busy ? null : _saveSettings,
                                icon: const Icon(Icons.save_outlined),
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
                                    : const Icon(Icons.auto_awesome_rounded),
                                label: Text(strings.homeGenerateDrafts),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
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
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = (constraints.maxWidth - 16) / 3;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: width,
                      child: _HomeMetric(
                        label: strings.homeTotalResults,
                        value: (summary?.totalVerificationCount ?? 0).toString(),
                        color: colors.primary,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _HomeMetric(
                        label: strings.verificationValid,
                        value: (summary?.validVerificationCount ?? 0).toString(),
                        color: AppPalette.successDark,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _HomeMetric(
                        label: strings.homeRejectedResults,
                        value: ((summary?.invalidVerificationCount ?? 0) +
                                (summary?.suspendedVerificationCount ?? 0))
                            .toString(),
                        color: colors.error,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _HomeMetric(
                        label: strings.homeUnknownResults,
                        value: (summary?.unknownVerificationCount ?? 0).toString(),
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    SizedBox(
                      width: width,
                      child: _HomeMetric(
                        label: strings.homeSavedDrafts,
                        value: (summary?.draftCodeCount ?? 0).toString(),
                        color: colors.tertiary,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          _HomePanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: widget.onOpenTest,
                    icon: const Icon(Icons.play_circle_outline_rounded),
                    label: Text(strings.testTab),
                  ),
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
            title: strings.homeLiveActivity,
            icon: Icons.terminal_rounded,
            child: summary == null || summary.recentActivity.isEmpty
                ? Text(
                    strings.emptyActivity,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  )
                : Column(
                    children: [
                      for (final event in summary.recentActivity)
                        _ActivityRow(event: event),
                    ],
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
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: colors.outlineVariant.withAlpha(170)),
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
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withAlpha(100),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w900,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.3,
                ),
          ),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.event});

  final AuditEvent event;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.circle, size: 7, color: colors.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.summary,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 2),
                Text(
                  event.createdAt.toLocal().toString().split('.').first,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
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
