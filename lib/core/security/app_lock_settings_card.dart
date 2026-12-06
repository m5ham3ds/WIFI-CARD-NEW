import 'package:material_ui/material_ui.dart';

import '../localization/app_strings.dart';
import 'app_lock_service.dart';

class AppLockSettingsCard extends StatefulWidget {
  const AppLockSettingsCard({super.key, required this.service});
  final AppLockService service;

  @override
  State<AppLockSettingsCard> createState() => _AppLockSettingsCardState();
}

class _AppLockSettingsCardState extends State<AppLockSettingsCard> {
  bool _biometricAvailable = false;

  @override
  void initState() {
    super.initState();
    _loadBiometricAvailability();
  }

  Future<void> _loadBiometricAvailability() async {
    final available = await widget.service.isBiometricAvailable();
    if (mounted) setState(() => _biometricAvailable = available);
  }

  Future<void> _toggleBiometric(bool enabled) async {
    if (_busy) return;
    final strings = AppStrings.of(context);
    setState(() => _busy = true);
    try {
      final success = await widget.service.setBiometricEnabled(
        enabled,
        localizedReason: strings.appLockBiometricReason,
      );
      if (!success) {
        _show(strings.appLockBiometricCancelled, error: true);
      } else {
        _show(enabled ? strings.appLockBiometricEnabled : strings.appLockBiometricDisabled);
      }
    } on StateError {
      _show(strings.appLockBiometricNeedsPin, error: true);
    } catch (_) {
      _show(strings.appLockBiometricUnavailable, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  bool _busy = false;
  String? _message;
  bool _error = false;

  Future<Map<String, String>?> _prompt({required bool current, required bool fresh}) async {
    final s = AppStrings.of(context);
    final oldPin = TextEditingController();
    final newPin = TextEditingController();
    final confirm = TextEditingController();
    final value = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(fresh ? s.appLockTitle : s.appLockDisable),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (current) TextField(controller: oldPin, obscureText: true,
                keyboardType: TextInputType.number, maxLength: 10,
                decoration: InputDecoration(labelText: s.appLockCurrent)),
              if (fresh) TextField(controller: newPin, obscureText: true,
                keyboardType: TextInputType.number, maxLength: 10,
                decoration: InputDecoration(labelText: s.appLockNew)),
              if (fresh) TextField(controller: confirm, obscureText: true,
                keyboardType: TextInputType.number, maxLength: 10,
                decoration: InputDecoration(labelText: s.appLockConfirm)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, {
              'current': oldPin.text.trim(),
              'new': newPin.text.trim(),
              'confirm': confirm.text.trim(),
            }),
            child: Text(s.save),
          ),
        ],
      ),
    );
    oldPin.dispose();
    newPin.dispose();
    confirm.dispose();
    return value;
  }

  void _show(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() { _message = text; _error = error; });
  }

  Future<void> _configure() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    final changing = widget.service.isEnabled;
    final data = await _prompt(current: changing, fresh: true);
    if (data == null) return;
    if (data['new'] != data['confirm']) {
      _show(s.appLockMismatch, error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (changing) {
        await widget.service.changePin(data['current']!, data['new']!);
      } else {
        await widget.service.setPin(data['new']!);
      }
      _show(s.appLockSaved);
    } on FormatException {
      _show(s.appLockLength, error: true);
    } on PinActionException catch (e) {
      _show(e.result == PinResult.locked ? s.appLockLocked : s.appLockInvalid, error: true);
    } catch (_) {
      _show(s.appLockUnavailable, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disable() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    final data = await _prompt(current: true, fresh: false);
    if (data == null) return;
    setState(() => _busy = true);
    try {
      await widget.service.disable(data['current']!);
      _show(s.appLockRemoved);
    } on PinActionException catch (e) {
      _show(e.result == PinResult.locked ? s.appLockLocked : s.appLockInvalid, error: true);
    } catch (_) {
      _show(s.appLockUnavailable, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: widget.service,
      builder: (context, _) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.appLockTitle, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(widget.service.isAvailable
                  ? (widget.service.isEnabled ? s.appLockEnabled : s.appLockDisabled)
                  : s.appLockUnavailable),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.appLockBiometric),
                subtitle: Text(
                  !widget.service.isEnabled
                      ? s.appLockBiometricNeedsPin
                      : _biometricAvailable
                          ? s.appLockBiometricSubtitle
                          : s.appLockBiometricUnavailable,
                ),
                value: widget.service.isBiometricEnabled,
                onChanged: _busy || !widget.service.isAvailable ||
                        !widget.service.isEnabled ||
                        (!_biometricAvailable && !widget.service.isBiometricEnabled)
                    ? null
                    : _toggleBiometric,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: _busy || !widget.service.isAvailable ? null : _configure,
                    child: Text(widget.service.isEnabled ? s.appLockChange : s.appLockEnable),
                  ),
                  if (widget.service.isEnabled)
                    OutlinedButton(
                      onPressed: _busy || !widget.service.isAvailable ? null : _disable,
                      child: Text(s.appLockDisable),
                    ),
                ],
              ),
              if (_message != null) ...[
                const SizedBox(height: 8),
                Text(_message!, style: TextStyle(color: _error ? c.error : c.primary)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
