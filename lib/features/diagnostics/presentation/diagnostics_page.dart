import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../application/diagnostics_service.dart';

class DiagnosticsPage extends StatefulWidget {
  const DiagnosticsPage({super.key, required this.service});

  final DiagnosticsService service;

  @override
  State<DiagnosticsPage> createState() => _DiagnosticsPageState();
}

class _DiagnosticsPageState extends State<DiagnosticsPage> {
  DiagnosticsSnapshot? _snapshot;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final snapshot = await widget.service.collect();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  String _label(AppStrings s, String key) => switch (key) {
        'local_database' => s.diagnosticDatabase,
        'secure_storage' => s.diagnosticSecureStorage,
        'app_lock' => s.diagnosticAppLock,
        'admin_connectors' => s.diagnosticConnectors,
        _ => key,
      };

  String _statusLabel(AppStrings s, DiagnosticStatus status) => switch (status) {
        DiagnosticStatus.healthy => s.diagnosticHealthy,
        DiagnosticStatus.unavailable => s.diagnosticUnavailable,
        DiagnosticStatus.notConfigured => s.diagnosticNotConfigured,
      };

  Future<void> _copy() async {
    final snapshot = _snapshot;
    if (snapshot == null) return;
    await Clipboard.setData(ClipboardData(text: snapshot.toSafeText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppStrings.of(context).diagnosticCopied)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.diagnosticsTitle)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(s.diagnosticLoadFailed),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(s.retry),
                      ),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.diagnosticsPrivacyNote),
                            const SizedBox(height: 8),
                            Text(
                              s.versionLabel + ': ' + _snapshot!.appVersion,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ..._snapshot!.checks.map((check) {
                      final healthy =
                          check.status == DiagnosticStatus.healthy;
                      final configured =
                          check.status != DiagnosticStatus.notConfigured;
                      final color = healthy
                          ? colors.primary
                          : (configured
                              ? colors.error
                              : colors.onSurfaceVariant);
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            healthy
                                ? Icons.check_circle_outline_rounded
                                : (configured
                                    ? Icons.error_outline_rounded
                                    : Icons.info_outline_rounded),
                            color: color,
                          ),
                          title: Text(_label(s, check.key)),
                          subtitle: Text(_statusLabel(s, check.status)),
                          trailing: Text(check.value),
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text(s.diagnosticRefresh),
                        ),
                        FilledButton.icon(
                          onPressed: _copy,
                          icon: const Icon(Icons.copy_rounded),
                          label: Text(s.diagnosticCopy),
                        ),
                      ],
                    ),
                  ],
                ),
    );
  }
}
