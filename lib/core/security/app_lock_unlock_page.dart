import 'package:material_ui/material_ui.dart';

import '../localization/app_strings.dart';
import 'app_lock_service.dart';

class AppLockUnlockPage extends StatefulWidget {
  const AppLockUnlockPage({super.key, required this.service});
  final AppLockService service;

  @override
  State<AppLockUnlockPage> createState() => _AppLockUnlockPageState();
}

class _AppLockUnlockPageState extends State<AppLockUnlockPage> {
  final _pin = TextEditingController();
  bool _busy = false;
  bool _pinVisible = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (widget.service.isBiometricEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _unlockBiometric();
      });
    } else {
      _pinVisible = widget.service.hasPin;
    }
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_busy || !widget.service.hasPin) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final strings = AppStrings.of(context);
    final result = await widget.service.verify(_pin.text.trim());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = switch (result) {
        PinResult.success => null,
        PinResult.invalid => strings.appLockInvalid,
        PinResult.locked => strings.appLockLocked,
        PinResult.unavailable => strings.appLockUnavailable,
      };
      if (result != PinResult.success) _pin.clear();
    });
  }

  Future<void> _unlockBiometric() async {
    if (_busy || !widget.service.isBiometricEnabled) {
      if (mounted) {
        setState(() => _pinVisible = widget.service.hasPin);
      }
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    final strings = AppStrings.of(context);
    final result = await widget.service.unlockWithBiometrics(
      localizedReason: strings.appLockBiometricReason,
      fallbackLabel: widget.service.hasPin
          ? strings.appLockBiometricUsePin
          : strings.appLockBiometricCancel,
    );
    if (!mounted) return;

    final remaining =
        (3 - widget.service.biometricFailureCount).clamp(0, 3).toInt();
    setState(() {
      _busy = false;
      _pinVisible = widget.service.hasPin &&
          result != BiometricUnlockResult.success;
      _message = switch (result) {
        BiometricUnlockResult.success => null,
        BiometricUnlockResult.failed => widget.service.hasPin
            ? strings.appLockBiometricFailed(remaining)
            : strings.appLockBiometricTryAgain,
        BiometricUnlockResult.cancelled =>
          strings.appLockBiometricCancelled,
        BiometricUnlockResult.pinRequired =>
          strings.appLockBiometricFallback,
        BiometricUnlockResult.unavailable =>
          strings.appLockBiometricUnavailable,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_rounded, size: 52, color: colors.primary),
                  const SizedBox(height: 16),
                  Text(
                    strings.appLockTitle,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  if (!_pinVisible && widget.service.isBiometricEnabled) ...[
                    const SizedBox(height: 8),
                    Icon(
                      Icons.fingerprint_rounded,
                      size: 42,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      strings.appLockBiometricPrompt,
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (_pinVisible && widget.service.hasPin)
                    TextField(
                      controller: _pin,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      maxLength: 10,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _unlock(),
                      decoration: InputDecoration(labelText: strings.appLockPin),
                    ),
                  if (_message != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _message!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colors.error),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (widget.service.isBiometricEnabled &&
                      (!widget.service.hasPin ||
                          widget.service.biometricFailureCount < 3)) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _unlockBiometric,
                        icon: const Icon(Icons.fingerprint_rounded),
                        label: Text(strings.appLockBiometricUnlock),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_pinVisible && widget.service.hasPin)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _busy ? null : _unlock,
                        child: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(strings.appLockUnlock),
                      ),
                    )
                  else if (_busy)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
