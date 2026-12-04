import 'package:material_ui/material_ui.dart';

import '../localization/app_strings.dart';
import 'app_lock_service.dart';
import 'app_lock_unlock_page.dart';

class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.service, required this.child});
  final AppLockService service;
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      widget.service.lock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: widget.service,
        builder: (context, _) {
          final s = AppStrings.of(context);
          if (!widget.service.isAvailable) {
            return Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline_rounded, size: 48),
                        const SizedBox(height: 16),
                        Text(s.appLockUnavailable, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(
                          onPressed: () => widget.service.retryInitialize(),
                          child: Text(s.appLockRetry),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          if (widget.service.isEnabled && widget.service.isLocked) {
            return AppLockUnlockPage(service: widget.service);
          }
          return widget.child;
        },
      );
}
