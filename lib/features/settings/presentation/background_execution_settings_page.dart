import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/platform/background_execution_service.dart';

class BackgroundExecutionSettingsPage extends StatefulWidget {
  const BackgroundExecutionSettingsPage({super.key});

  @override
  State<BackgroundExecutionSettingsPage> createState() =>
      _BackgroundExecutionSettingsPageState();
}

class _BackgroundExecutionSettingsPageState
    extends State<BackgroundExecutionSettingsPage>
    with WidgetsBindingObserver {
  final BackgroundExecutionService _service = BackgroundExecutionService();
  BackgroundExecutionStatus? _status;
  bool _loading = true;
  bool _actionRunning = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    if (mounted) {
      setState(() {
        _loading = _status == null;
        _loadFailed = false;
      });
    }
    try {
      final status = await _service.readStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _loading = false;
        _loadFailed = false;
      });
    } on PlatformException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _openSettings({required bool battery}) async {
    if (_actionRunning) return;
    setState(() => _actionRunning = true);
    try {
      final opened = battery
          ? await _service.openBatteryOptimizationSettings()
          : await _service.openAppSettings();
      if (!opened && mounted) {
        _showMessage(AppStrings.of(context).backgroundExecutionSettingsUnavailable);
      }
    } on PlatformException {
      if (mounted) {
        _showMessage(AppStrings.of(context).backgroundExecutionSettingsUnavailable);
      }
    } catch (_) {
      if (mounted) {
        _showMessage(AppStrings.of(context).backgroundExecutionSettingsUnavailable);
      }
    } finally {
      if (mounted) setState(() => _actionRunning = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _statusRow({
    required String label,
    required String detail,
    required bool positive,
  }) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        positive ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
        color: positive ? colors.primary : colors.error,
      ),
      title: Text(label),
      subtitle: Text(detail),
      dense: true,
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: colors.primary),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final status = _status;
    final honor = status?.isHonorFamily ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Text(strings.backgroundExecutionTitle),
        actions: [
          IconButton(
            tooltip: strings.backgroundExecutionRefresh,
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && status == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded, color: colors.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            strings.backgroundExecutionDescription,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  height: 1.5,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (_loadFailed && status == null) ...[
                  _sectionCard(
                    title: strings.backgroundExecutionTitle,
                    icon: Icons.error_outline_rounded,
                    children: [
                      Text(strings.backgroundExecutionRefreshFailed),
                      const SizedBox(height: 12),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FilledButton.icon(
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(strings.backgroundExecutionRefresh),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ] else ...[
                  _sectionCard(
                    title: strings.backgroundExecutionDeviceInfo,
                    icon: Icons.phone_android_rounded,
                    children: [
                      Text(
                        [status?.brand, status?.manufacturer, status?.model]
                            .where((value) =>
                                value != null && value.trim().isNotEmpty)
                            .map((value) => value!.trim())
                            .toSet()
                            .join(' · '),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${strings.backgroundExecutionAndroidApi}: ${status?.sdkInt ?? 0}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _sectionCard(
                    title: strings.backgroundExecutionBatteryTitle,
                    icon: Icons.battery_saver_outlined,
                    children: [
                      _statusRow(
                        label: strings.backgroundExecutionOptimizationTitle,
                        detail: status?.batteryOptimizationApplicable == false
                            ? strings.backgroundExecutionOptimizationUnavailable
                            : status?.ignoringBatteryOptimizations == true
                                ? strings.backgroundExecutionOptimizationAllowed
                                : strings.backgroundExecutionOptimizationRestricted,
                        positive: status?.batteryOptimizationApplicable == false ||
                            status?.ignoringBatteryOptimizations == true,
                      ),
                      _statusRow(
                        label: strings.backgroundExecutionPowerSave,
                        detail: status?.powerSaveMode == true
                            ? strings.backgroundExecutionPowerSaveOn
                            : strings.backgroundExecutionPowerSaveOff,
                        positive: status?.powerSaveMode != true,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _actionRunning
                                ? null
                                : () => _openSettings(battery: true),
                            icon: const Icon(Icons.battery_charging_full_rounded),
                            label: Text(strings.backgroundExecutionOpenOptimization),
                          ),
                          OutlinedButton.icon(
                            onPressed: _actionRunning
                                ? null
                                : () => _openSettings(battery: false),
                            icon: const Icon(Icons.settings_rounded),
                            label: Text(strings.backgroundExecutionOpenAppSettings),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _sectionCard(
                    title: strings.backgroundExecutionVendorTitle,
                    icon: Icons.tune_rounded,
                    children: [
                      Text(
                        honor
                            ? strings.backgroundExecutionHonorInstructions
                            : strings.backgroundExecutionGenericInstructions,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              height: 1.55,
                            ),
                        textAlign: TextAlign.start,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _sectionCard(
                    title: strings.backgroundExecutionRuntimeTitle,
                    icon: Icons.memory_rounded,
                    children: [
                      Text(
                        status?.sessionRunning == true
                            ? strings.backgroundExecutionRuntimeActive
                            : strings.backgroundExecutionRuntimeIdle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.5,
                            ),
                      ),
                      const SizedBox(height: 8),
                      _statusRow(
                        label: strings.backgroundExecutionServiceState,
                        detail: status?.sessionRunning == true &&
                                status?.foregroundServiceRunning == true
                            ? strings.backgroundExecutionServiceActive
                            : strings.backgroundExecutionServiceInactive,
                        positive: status?.sessionRunning == true &&
                            status?.foregroundServiceRunning == true,
                      ),
                      _statusRow(
                        label: strings.backgroundExecutionCpuLockTitle,
                        detail: status?.cpuWakeLockHeld == true
                            ? strings.backgroundExecutionCpuLockHeld
                            : strings.backgroundExecutionCpuLockMissing,
                        positive: status?.sessionRunning != true ||
                            status?.cpuWakeLockHeld == true,
                      ),
                      _statusRow(
                        label: strings.backgroundExecutionWifiLockTitle,
                        detail: status?.wifiLockHeld == true
                            ? strings.backgroundExecutionWifiLockHeld
                            : strings.backgroundExecutionWifiLockMissing,
                        positive: status?.sessionRunning != true ||
                            status?.wifiLockHeld == true,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        strings.backgroundExecutionNoGuarantee,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.5,
                            ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}
