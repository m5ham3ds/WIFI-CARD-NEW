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
  String? _message;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() { _busy = true; _message = null; });
    final s = AppStrings.of(context);
    final result = await widget.service.verify(_pin.text.trim());
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = switch (result) {
        PinResult.success => null,
        PinResult.invalid => s.appLockInvalid,
        PinResult.locked => s.appLockLocked,
        PinResult.unavailable => s.appLockUnavailable,
      };
      if (result != PinResult.success) _pin.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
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
                  Text(s.appLockTitle, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _pin,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    maxLength: 10,
                    autofocus: true,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _unlock(),
                    decoration: InputDecoration(labelText: s.appLockPin),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 8),
                    Text(_message!, textAlign: TextAlign.center,
                      style: TextStyle(color: colors.error)),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : _unlock,
                      child: _busy
                          ? const SizedBox(width: 18, height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(s.appLockUnlock),
                    ),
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
