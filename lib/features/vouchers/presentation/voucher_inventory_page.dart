import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../data/voucher_file_importer.dart';
import '../data/voucher_repository.dart';
import '../domain/voucher.dart';
import '../domain/voucher_import_batch.dart';

class VoucherInventoryPage extends StatefulWidget {
  const VoucherInventoryPage({super.key, required this.repository});

  final VoucherRepository repository;

  @override
  State<VoucherInventoryPage> createState() => _VoucherInventoryPageState();
}

class _VoucherInventoryPageState extends State<VoucherInventoryPage> {
  final TextEditingController _searchController = TextEditingController();

  List<Voucher> _vouchers = const [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _busy = false;
  String _query = '';
  String _stateFilter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  VoucherLocalState? get _selectedState => switch (_stateFilter) {
        'available' => VoucherLocalState.available,
        'assigned' => VoucherLocalState.assigned,
        'archived' => VoucherLocalState.archived,
        'unknown' => VoucherLocalState.unknown,
        _ => null,
      };

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _loadFailed = false;
    });

    try {
      final rows = await widget.repository.getAll(
        localState: _selectedState,
        limit: 2000,
      );
      if (!mounted) return;
      setState(() {
        _vouchers = rows;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _refresh() async {
    await _load();
  }

  List<Voucher> get _visibleVouchers {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _vouchers;

    return _vouchers.where((voucher) {
      return voucher.maskedCode.toLowerCase().contains(query) ||
          voucher.sourceLabel.toLowerCase().contains(query) ||
          voucher.notes.toLowerCase().contains(query);
    }).toList(growable: false);
  }

  Future<void> _addManually() async {
    if (_busy) return;
    final strings = AppStrings.of(context);
    final entry = await showDialog<_VoucherEntry>(
      context: context,
      builder: (_) => const _VoucherEntryDialog(),
    );
    if (entry == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.repository.addIssuedVoucher(
        code: entry.code,
        sourceLabel: entry.sourceLabel.isEmpty
            ? strings.manualSource
            : entry.sourceLabel,
        notes: entry.notes,
      );
      await _load();
      if (!mounted) return;
      _showMessage(strings.voucherAdded);
    } on DuplicateVoucherException {
      if (!mounted) return;
      _showMessage(strings.voucherDuplicate, isError: true);
    } on FormatException {
      if (!mounted) return;
      _showMessage(strings.voucherCodeRequired, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showMessage(strings.voucherSaveFailed, isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFile() async {
    if (_busy) return;
    final strings = AppStrings.of(context);
    setState(() => _busy = true);

    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['csv', 'txt'],
      );
      if (!mounted) return;
      if (file == null) return;

      final fileLength = file.lengthSync() ?? await file.length();
      if (fileLength == null || fileLength > VoucherFileImporter.maxFileBytes) {
        throw const FormatException('File is larger than 5 MB.');
      }

      final bytes = await file.readAsBytes();
      final parsed = VoucherFileImporter.parse(
        bytes: bytes,
        fileName: file.name,
      );

      if (parsed.rows.isEmpty) {
        throw const FormatException('The file contains no voucher rows.');
      }

      final batch = await widget.repository.importCodes(
        sourceName: file.name,
        sourceLabel: strings.importedSource,
        codes: parsed.rows.map((row) => row.code).toList(growable: false),
      );

      await _load();
      if (!mounted) return;
      await _showImportSummary(
        accepted: batch.acceptedRows,
        duplicates: batch.duplicateRows,
        rejected: batch.rejectedRows,
        total: batch.totalRows,
        failed: batch.status == VoucherImportBatchStatus.failed,
      );
    } on FormatException catch (error) {
      if (!mounted) return;
      final message = error.message.toLowerCase();
      final localizedMessage = message.contains('5 mb')
          ? strings.importFileTooLarge
          : message.contains('5000 rows')
              ? strings.importTooManyRows
              : message.contains('csv or txt')
                  ? strings.importUnsupportedFile
                  : message.contains('no voucher rows')
                      ? strings.importFileEmpty
                      : strings.importFileInvalid;
      _showMessage(localizedMessage, isError: true);
    } catch (_) {
      if (!mounted) return;
      _showMessage(strings.importUnexpectedError, isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showImportSummary({
    required int accepted,
    required int duplicates,
    required int rejected,
    required int total,
    required bool failed,
  }) async {
    final strings = AppStrings.of(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.importReportTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (failed) ...[
              Text(
                strings.importFailed,
                style: TextStyle(color: Theme.of(dialogContext).colorScheme.error),
              ),
              const SizedBox(height: 12),
            ],
            _ImportCountRow(label: strings.importTotal, value: total),
            _ImportCountRow(label: strings.importAccepted, value: accepted),
            _ImportCountRow(label: strings.importDuplicates, value: duplicates),
            _ImportCountRow(label: strings.importRejected, value: rejected),
            if (failed) ...[
              const SizedBox(height: 12),
              Text(
                strings.processingFailedWarning,
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
            ],
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(strings.hideCode),
          ),
        ],
      ),
    );
  }

  Future<void> _exportVouchers() async {
    if (_busy) return;
    final strings = AppStrings.of(context);
    final vouchers = await widget.repository.getAll(limit: 2000);
    if (!mounted) return;

    if (vouchers.isEmpty) {
      _showMessage(strings.noVouchersToExport);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.exportConfirmTitle),
        content: Text(strings.exportConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.exportVouchers),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final rows = <List<dynamic>>[
        ['code', 'inventory_state', 'verification_status', 'source'],
      ];

      for (final voucher in vouchers) {
        final code = await widget.repository.revealCode(voucher.id);
        rows.add([
          code,
          voucher.localState.name,
          voucher.verificationStatus.name,
          voucher.sourceLabel,
        ]);
      }

      final csvText = Csv(lineDelimiter: '\n').encode(rows);
      final output = await FilePicker.saveFile(
        fileName: 'wifi-card-vouchers.csv',
        bytes: utf8.encode('\uFEFF$csvText'),
      );
      if (!mounted) return;
      _showMessage(
        output == null ? strings.exportCancelled : strings.exportCompleted,
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage(strings.exportFailed, isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revealVoucher(Voucher voucher) async {
    if (_busy) return;
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.revealVoucher),
        content: Text(strings.revealVoucherWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.confirmReveal),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final code = await widget.repository.revealCode(voucher.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(strings.voucherCodeRevealed),
          content: SelectableText(
            code,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(strings.hideCode),
            ),
          ],
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage(strings.exportFailed, isError: true);
    }
  }

  Future<void> _changeState(
    Voucher voucher,
    VoucherLocalState newState,
  ) async {
    if (_busy || newState == voucher.localState) return;
    setState(() => _busy = true);
    try {
      await widget.repository.updateLocalState(voucher.id, newState);
      await _load();
    } catch (_) {
      if (!mounted) return;
      _showMessage(AppStrings.of(context).voucherSaveFailed, isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
              isError ? Theme.of(context).colorScheme.error : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final visible = _visibleVouchers;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.voucherInventoryTitle,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                  if (_busy)
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : _addManually,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(strings.addVoucher),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _importFile,
                    icon: const Icon(Icons.file_upload_outlined),
                    label: Text(strings.importVouchers),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _exportVouchers,
                    icon: const Icon(Icons.file_download_outlined),
                    label: Text(strings.exportVouchers),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: strings.searchVouchers,
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _stateFilter,
                decoration: InputDecoration(
                  labelText: strings.filterVoucherState,
                  prefixIcon: const Icon(Icons.filter_list_rounded),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'all',
                    child: Text(strings.allVouchers),
                  ),
                  DropdownMenuItem(
                    value: 'available',
                    child: Text(strings.availableVouchers),
                  ),
                  DropdownMenuItem(
                    value: 'assigned',
                    child: Text(strings.assignedVouchers),
                  ),
                  DropdownMenuItem(
                    value: 'archived',
                    child: Text(strings.archivedVouchers),
                  ),
                  DropdownMenuItem(
                    value: 'unknown',
                    child: Text(strings.unknownVoucherState),
                  ),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value == null) return;
                        setState(() => _stateFilter = value);
                        _load();
                      },
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody(context, visible)),
      ],
    );
  }

  Widget _buildBody(BuildContext context, List<Voucher> visible) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadFailed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, color: colors.error, size: 40),
            const SizedBox(height: 12),
            Text(strings.voucherLoadFailed),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(strings.retry),
            ),
          ],
        ),
      );
    }
    if (visible.isEmpty) {
      final emptyMessage = _vouchers.isEmpty
          ? strings.voucherInventoryEmpty
          : strings.noMatchingVouchers;
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(26, 80, 26, 24),
          children: [
            Icon(
              Icons.confirmation_number_outlined,
              size: 64,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 18),
            Text(
              emptyMessage,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.5,
                  ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: visible.length,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) => _VoucherCard(
          voucher: visible[index],
          busy: _busy,
          onReveal: () => _revealVoucher(visible[index]),
          onStateSelected: (state) => _changeState(visible[index], state),
        ),
      ),
    );
  }
}

class _VoucherCard extends StatelessWidget {
  const _VoucherCard({
    required this.voucher,
    required this.busy,
    required this.onReveal,
    required this.onStateSelected,
  });

  final Voucher voucher;
  final bool busy;
  final VoidCallback onReveal;
  final ValueChanged<VoucherLocalState> onStateSelected;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final stateLabel = switch (voucher.localState) {
      VoucherLocalState.available => strings.availableVouchers,
      VoucherLocalState.assigned => strings.assignedVouchers,
      VoucherLocalState.archived => strings.archivedVouchers,
      VoucherLocalState.unknown => strings.unknownVoucherState,
    };
    final stateColor = switch (voucher.localState) {
      VoucherLocalState.available => AppPalette.successDark,
      VoucherLocalState.assigned => AppPalette.networkErrorDark,
      VoucherLocalState.archived => colors.onSurfaceVariant,
      VoucherLocalState.unknown => AppPalette.warningDark,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  voucher.maskedCode,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.2,
                      ),
                ),
              ),
              IconButton(
                tooltip: strings.revealVoucher,
                onPressed: busy ? null : onReveal,
                icon: const Icon(Icons.visibility_outlined),
              ),
              PopupMenuButton<VoucherLocalState>(
                tooltip: strings.changeVoucherState,
                enabled: !busy,
                onSelected: onStateSelected,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: VoucherLocalState.available,
                    child: Text(strings.availableVouchers),
                  ),
                  PopupMenuItem(
                    value: VoucherLocalState.assigned,
                    child: Text(strings.assignedVouchers),
                  ),
                  PopupMenuItem(
                    value: VoucherLocalState.archived,
                    child: Text(strings.archivedVouchers),
                  ),
                  PopupMenuItem(
                    value: VoucherLocalState.unknown,
                    child: Text(strings.unknownVoucherState),
                  ),
                ],
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.more_vert_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _VoucherChip(label: stateLabel, color: stateColor),
              _VoucherChip(
                label: strings.verificationUnknown,
                color: AppPalette.warningDark,
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Icon(
                Icons.source_outlined,
                size: 15,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  voucher.sourceLabel.isEmpty
                      ? strings.manualSource
                      : voucher.sourceLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                ),
              ),
              Text(
                _dateLabel(voucher.createdAt),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
            ],
          ),
          if (voucher.notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              voucher.notes,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
          ],
        ],
      ),
    );
  }

  String _dateLabel(DateTime date) {
    final local = date.toLocal();
    final year = local.year.toString().padLeft(4, '0');
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

class _VoucherChip extends StatelessWidget {
  const _VoucherChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _VoucherEntry {
  const _VoucherEntry({
    required this.code,
    required this.sourceLabel,
    required this.notes,
  });

  final String code;
  final String sourceLabel;
  final String notes;
}

class _VoucherEntryDialog extends StatefulWidget {
  const _VoucherEntryDialog();

  @override
  State<_VoucherEntryDialog> createState() => _VoucherEntryDialogState();
}

class _VoucherEntryDialogState extends State<_VoucherEntryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _sourceController = TextEditingController(text: 'manual');
  final _notesController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    _sourceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      _VoucherEntry(
        code: _codeController.text.trim(),
        sourceLabel: _sourceController.text.trim(),
        notes: _notesController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);

    return AlertDialog(
      title: Text(strings.addVoucher),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _codeController,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: strings.voucherCode,
                    prefixIcon: const Icon(Icons.confirmation_number_outlined),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? strings.voucherCodeRequired
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _sourceController,
                  decoration: InputDecoration(
                    labelText: strings.sourceLabel,
                    prefixIcon: const Icon(Icons.source_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  decoration: InputDecoration(
                    labelText: strings.notes,
                    prefixIcon: const Icon(Icons.notes_rounded),
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(strings.cancel),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.save_rounded),
          label: Text(strings.save),
        ),
      ],
    );
  }
}

class _ImportCountRow extends StatelessWidget {
  const _ImportCountRow({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            value.toString(),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
