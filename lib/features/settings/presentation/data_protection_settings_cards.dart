import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/storage/app_settings_repository.dart';
import '../../../core/storage/backup_service.dart';
import '../../../core/storage/retention_service.dart';

class BackupSettingsCard extends StatefulWidget {
  const BackupSettingsCard({super.key, required this.service});

  final BackupService service;

  @override
  State<BackupSettingsCard> createState() => _BackupSettingsCardState();
}

class _BackupSettingsCardState extends State<BackupSettingsCard> {
  bool _busy = false;

  void _message(String value, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  Future<void> _createBackup() async {
    if (_busy) return;
    final strings = AppStrings.of(context);
    final password = await _BackupPasswordDialog.ask(
      context,
      title: strings.backupCreate,
      confirmPassword: true,
    );
    if (password == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final packageText = await widget.service.createEncryptedBackup(password);
      final bytes = Uint8List.fromList(utf8.encode(packageText));
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final output = await FilePicker.saveFile(
        fileName: 'wifi-card-backup-$timestamp.json',
        bytes: bytes,
        mimeType: 'application/json',
      );
      if (output == null) {
        _message(strings.backupCancelled);
      } else {
        _message(strings.backupCreated);
      }
    } catch (_) {
      _message(strings.backupFailed, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_busy) return;
    final strings = AppStrings.of(context);
    try {
      final file = await FilePicker.pickFile(
        dialogTitle: strings.backupRestore,
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null || !mounted) return;

      final fileLength = file.lengthSync() ?? await file.length();
      if (fileLength == null || fileLength > BackupService.maxPackageBytes) {
        _message(strings.backupFailed, error: true);
        return;
      }
      final bytes = await file.readAsBytes();
      final packageText = utf8.decode(bytes, allowMalformed: false);

      final password = await _BackupPasswordDialog.ask(
        context,
        title: strings.backupRestore,
        confirmPassword: false,
      );
      if (password == null || !mounted) return;

      final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(strings.backupRestore),
              content: Text(strings.backupRestoreWarning),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(strings.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(strings.backupRestore),
                ),
              ],
            ),
          ) ??
          false;
      if (!confirmed || !mounted) {
        _message(strings.backupCancelled);
        return;
      }

      setState(() => _busy = true);
      await widget.service.restoreEncryptedBackup(
        packageText: packageText,
        password: password,
        confirmReplaceExistingData: true,
      );
      _message(strings.backupRestored);
    } catch (_) {
      _message(strings.backupFailed, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.enhanced_encryption_outlined, color: colors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  strings.backupTitle,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              if (_busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            strings.backupDescription,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.5,
                ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _busy ? null : _createBackup,
            icon: const Icon(Icons.save_alt_rounded),
            label: Text(strings.backupCreate),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _restoreBackup,
            icon: const Icon(Icons.settings_backup_restore_rounded),
            label: Text(strings.backupRestore),
          ),
        ],
      ),
    );
  }
}

class RetentionSettingsCard extends StatefulWidget {
  const RetentionSettingsCard({
    super.key,
    required this.settings,
    required this.service,
  });

  final AppSettingsRepository settings;
  final RetentionService service;

  @override
  State<RetentionSettingsCard> createState() => _RetentionSettingsCardState();
}

class _RetentionSettingsCardState extends State<RetentionSettingsCard> {
  static const _choices = [0, 30, 90, 365, 1095];

  int _auditDays = 0;
  int _operationDays = 0;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final values = await widget.settings.loadAll();
      if (!mounted) return;
      setState(() {
        _auditDays = _parseDays(values['audit_retention_days']);
        _operationDays = _parseDays(values['operation_retention_days']);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  int _parseDays(String? value) {
    final parsed = int.tryParse(value ?? '') ?? 0;
    return _choices.contains(parsed) ? parsed : 0;
  }

  String _label(AppStrings strings, int days) => switch (days) {
        30 => strings.retentionThirtyDays,
        90 => strings.retentionNinetyDays,
        365 => strings.retentionOneYear,
        1095 => strings.retentionThreeYears,
        _ => strings.retentionNever,
      };

  Future<void> _save() async {
    if (_saving || _loading) return;
    final strings = AppStrings.of(context);
    final old = await widget.settings.loadAll();
    final oldAudit = _parseDays(old['audit_retention_days']);
    final oldOperations = _parseDays(old['operation_retention_days']);
    final mayDeleteOlder = (_auditDays > 0 &&
            (oldAudit == 0 || _auditDays < oldAudit)) ||
        (_operationDays > 0 &&
            (oldOperations == 0 || _operationDays < oldOperations));

    if (mayDeleteOlder) {
      final confirmed = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(strings.retentionTitle),
              content: Text(strings.retentionConfirm),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: Text(strings.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: Text(strings.retentionSave),
                ),
              ],
            ),
          ) ??
          false;
      if (!confirmed || !mounted) return;
    }

    setState(() => _saving = true);
    try {
      await widget.settings.save('audit_retention_days', _auditDays.toString());
      await widget.settings.save(
        'operation_retention_days',
        _operationDays.toString(),
      );
      await widget.service.applyConfiguredRetention();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(strings.retentionSaved)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(strings.retentionFailed),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.history_toggle_off_rounded, color: colors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        strings.retentionTitle,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  strings.retentionDescription,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.5,
                      ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _auditDays,
                  decoration: InputDecoration(labelText: strings.retentionAudit),
                  items: _choices
                      .map((days) => DropdownMenuItem(
                            value: days,
                            child: Text(_label(strings, days)),
                          ))
                      .toList(growable: false),
                  onChanged: _saving ? null : (value) {
                    if (value != null) setState(() => _auditDays = value);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: _operationDays,
                  decoration:
                      InputDecoration(labelText: strings.retentionOperations),
                  items: _choices
                      .map((days) => DropdownMenuItem(
                            value: days,
                            child: Text(_label(strings, days)),
                          ))
                      .toList(growable: false),
                  onChanged: _saving ? null : (value) {
                    if (value != null) setState(() => _operationDays = value);
                  },
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(strings.retentionSave),
                ),
              ],
            ),
    );
  }
}

class _BackupPasswordDialog extends StatefulWidget {
  const _BackupPasswordDialog({
    required this.title,
    required this.confirmPassword,
  });

  final String title;
  final bool confirmPassword;

  static Future<String?> ask(
    BuildContext context, {
    required String title,
    required bool confirmPassword,
  }) =>
      showDialog<String>(
        context: context,
        builder: (_) => _BackupPasswordDialog(
          title: title,
          confirmPassword: confirmPassword,
        ),
      );

  @override
  State<_BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<_BackupPasswordDialog> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _submit() {
    final strings = AppStrings.of(context);
    if (_password.text.length < 12) {
      setState(() => _error = strings.backupPasswordTooShort);
      return;
    }
    if (_password.text.trim().isEmpty) {
      setState(() => _error = strings.backupPasswordRequired);
      return;
    }
    if (widget.confirmPassword &&
        _password.text != _confirmation.text) {
      setState(() => _error = strings.backupPasswordMismatch);
      return;
    }
    Navigator.of(context).pop(_password.text);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _password,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(labelText: strings.backupPassword),
          ),
          if (widget.confirmPassword) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _confirmation,
              obscureText: true,
              decoration:
                  InputDecoration(labelText: strings.backupConfirmPassword),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.cancel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(strings.save),
        ),
      ],
    );
  }
}
