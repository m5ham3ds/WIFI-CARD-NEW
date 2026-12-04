import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../routers/domain/router_profile.dart';
import '../data/operation_repository.dart';
import '../domain/admin_operation.dart';

class OperationsPage extends StatefulWidget {
  const OperationsPage({
    super.key,
    required this.repository,
    required this.routerRepository,
  });

  final OperationRepository repository;
  final RouterProfileRepository routerRepository;

  @override
  State<OperationsPage> createState() => _OperationsPageState();
}

class _OperationsPageState extends State<OperationsPage> {
  List<AdminOperation> _items = const [];
  List<RouterProfile> _routers = const [];
  bool _loading = true;
  bool _failed = false;
  String _filter = 'all';

  AdminOperationStatus? get _status => switch (_filter) {
        'queued' => AdminOperationStatus.queued,
        'running' => AdminOperationStatus.running,
        'completed' => AdminOperationStatus.completed,
        'failed' => AdminOperationStatus.failed,
        'cancelled' => AdminOperationStatus.cancelled,
        _ => null,
      };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final items = await widget.repository.getAll(status: _status, limit: 500);
      final routers = await widget.routerRepository.getAll();
      if (!mounted) return;
      setState(() {
        _items = items;
        _routers = routers;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _create() async {
    final strings = AppStrings.of(context);
    final input = await showDialog<_OperationDraft>(
      context: context,
      builder: (_) => _OperationDraftDialog(routers: _routers),
    );
    if (input == null || !mounted) return;
    try {
      await widget.repository.create(
        type: input.type,
        title: input.title,
        sourceLabel: input.source,
        routerProfileId: input.router?.id,
        routerNameSnapshot: input.router?.name,
        totalItems: input.totalItems,
      );
      await _load();
      if (mounted) _message(strings.operationCreated);
    } catch (_) {
      if (mounted) _message(strings.operationCreateFailed, error: true);
    }
  }

  Future<void> _open(AdminOperation item) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _OperationDetailDialog(
        id: item.id,
        repository: widget.repository,
        onChanged: _load,
      ),
    );
    if (mounted) await _load();
  }

  void _message(String value, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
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
                      s.operations,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _create,
                    icon: const Icon(Icons.add_task_rounded),
                    label: Text(s.createOperation),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _TrackingNote(text: s.operationTrackingOnly),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _filter,
                decoration: InputDecoration(
                  labelText: s.filterOperations,
                  prefixIcon: const Icon(Icons.filter_list_rounded),
                ),
                items: [
                  DropdownMenuItem(value: 'all', child: Text(s.allOperations)),
                  DropdownMenuItem(value: 'queued', child: Text(s.operationQueued)),
                  DropdownMenuItem(value: 'running', child: Text(s.operationRunning)),
                  DropdownMenuItem(value: 'completed', child: Text(s.operationCompleted)),
                  DropdownMenuItem(value: 'failed', child: Text(s.operationFailed)),
                  DropdownMenuItem(value: 'cancelled', child: Text(s.operationCancelled)),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _filter = value);
                  _load();
                },
              ),
            ],
          ),
        ),
        Expanded(child: _body(context)),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final s = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 40, color: colors.error),
            const SizedBox(height: 10),
            Text(s.operationUpdateFailed),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(s.retry),
            ),
          ],
        ),
      );
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(28, 80, 28, 24),
          children: [
            Icon(Icons.track_changes_rounded,
                size: 64, color: colors.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(
              s.noOperations,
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
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: _items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) {
          final item = _items[index];
          return _OperationCard(item: item, onTap: () => _open(item));
        },
      ),
    );
  }
}

class _TrackingNote extends StatelessWidget {
  const _TrackingNote({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppPalette.darkBorder
              : AppPalette.lightBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: colors.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.45,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OperationDraft {
  const _OperationDraft({
    required this.type,
    required this.title,
    required this.source,
    required this.total,
    this.router,
  });

  final AdminOperationType type;
  final String title;
  final String source;
  final int total;
  final RouterProfile? router;
}

class _OperationDraftDialog extends StatefulWidget {
  const _OperationDraftDialog({required this.routers});
  final List<RouterProfile> routers;

  @override
  State<_OperationDraftDialog> createState() => _OperationDraftDialogState();
}

class _OperationDraftDialogState extends State<_OperationDraftDialog> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _source = TextEditingController();
  final _total = TextEditingController(text: '0');
  AdminOperationType _type = AdminOperationType.profileMaintenance;
  String _routerId = '';

  @override
  void dispose() {
    _title.dispose();
    _source.dispose();
    _total.dispose();
    super.dispose();
  }

  String _typeName(AppStrings s, AdminOperationType type) => switch (type) {
        AdminOperationType.voucherImport => s.typeVoucherImport,
        AdminOperationType.voucherExport => s.typeVoucherExport,
        AdminOperationType.backupRestore => s.typeBackupRestore,
        AdminOperationType.officialApiSync => s.typeOfficialApiSync,
        AdminOperationType.profileMaintenance => s.typeProfileMaintenance,
      };

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final selected = widget.routers.where((router) => router.id == _routerId);
    Navigator.of(context).pop(
      _OperationDraft(
        type: _type,
        title: _title.text.trim(),
        source: _source.text.trim(),
        total: int.parse(_total.text.trim()),
        router: selected.isEmpty ? null : selected.first,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(s.createOperation),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _title,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: s.operationTitle,
                    prefixIcon: const Icon(Icons.title_rounded),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? s.operationTitleRequired
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<AdminOperationType>(
                  initialValue: _type,
                  decoration: InputDecoration(labelText: s.operationType),
                  items: AdminOperationType.values
                      .map((type) => DropdownMenuItem(
                            value: type,
                            child: Text(_typeName(s, type)),
                          ))
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value != null) setState(() => _type = value);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _source,
                  decoration: InputDecoration(
                    labelText: s.operationSource,
                    prefixIcon: const Icon(Icons.source_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _routerId,
                  decoration: InputDecoration(labelText: s.operationRouter),
                  items: [
                    DropdownMenuItem(value: '', child: Text(s.noRouterSelected)),
                    ...widget.routers.map((router) => DropdownMenuItem(
                          value: router.id,
                          child: Text(router.name),
                        )),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _routerId = value);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _total,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: s.operationTotalItems),
                  validator: (value) {
                    final count = int.tryParse(value?.trim() ?? '');
                    return count == null || count < 0
                        ? s.operationCountInvalid
                        : null;
                  },
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    s.operationNoExecution,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.add_rounded),
          label: Text(s.save),
        ),
      ],
    );
  }
}

class _OperationCard extends StatelessWidget {
  const _OperationCard({required this.item, required this.onTap});
  final AdminOperation item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final statusColor = _statusColor(context, item.status);
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppPalette.darkBorder
                  : AppPalette.lightBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusChip(
                    label: _statusName(s, item.status),
                    color: statusColor,
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                _typeName(s, item.type),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
              if (item.routerNameSnapshot != null) ...[
                const SizedBox(height: 5),
                Text(item.routerNameSnapshot!,
                    style: Theme.of(context).textTheme.labelSmall),
              ],
              if (item.totalItems > 0) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: item.completedItems / item.totalItems,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(12),
                ),
                const SizedBox(height: 5),
                Text(
                  '${item.completedItems} / ${item.totalItems}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  _dateLabel(item.createdAt),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OperationDetailDialog extends StatefulWidget {
  const _OperationDetailDialog({
    required this.id,
    required this.repository,
    required this.onChanged,
  });

  final String id;
  final OperationRepository repository;
  final Future<void> Function() onChanged;

  @override
  State<_OperationDetailDialog> createState() => _OperationDetailDialogState();
}

class _OperationDetailDialogState extends State<_OperationDetailDialog> {
  AdminOperation? _item;
  List<OperationEvent> _events = const [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final item = await widget.repository.getById(widget.id);
      if (item == null) throw StateError('Task not found.');
      final events = await widget.repository.getEvents(widget.id);
      if (!mounted) return;
      setState(() {
        _item = item;
        _events = events;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _change(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _reload();
      await widget.onChanged();
    } catch (_) {
      if (mounted) _message(AppStrings.of(context).operationUpdateFailed, true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    final item = _item;
    if (item == null) return;
    await _change(
      () => widget.repository.updateProgress(
        operationId: item.id,
        status: AdminOperationStatus.running,
        completedItems: item.completedItems,
        totalItems: item.totalItems,
      ),
    );
  }

  Future<void> _progress() async {
    final item = _item;
    if (item == null) return;
    final value = await showDialog<_ProgressValue>(
      context: context,
      builder: (_) => _ProgressDialog(
        completed: item.completedItems,
        total: item.totalItems,
      ),
    );
    if (value == null || !mounted) return;
    await _change(
      () => widget.repository.updateProgress(
        operationId: item.id,
        status: AdminOperationStatus.running,
        completedItems: value.completed,
        totalItems: value.total,
      ),
    );
  }

  Future<void> _complete() async {
    final item = _item;
    if (item == null) return;
    await _change(
      () => widget.repository.updateProgress(
        operationId: item.id,
        status: AdminOperationStatus.completed,
        completedItems: item.totalItems,
        totalItems: item.totalItems,
        resultSummary: AppStrings.of(context).operationCompleted,
      ),
    );
  }

  Future<void> _closeAs(AdminOperationStatus status) async {
    final item = _item;
    if (item == null) return;
    final s = AppStrings.of(context);
    final cancel = status == AdminOperationStatus.cancelled;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(cancel ? s.operationCancel : s.operationMarkFailed),
        content: Text(cancel ? s.operationConfirmCancel : s.operationConfirmFail),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(s.confirmReveal),
          ),
        ],
      ),
    );
    if (result != true || !mounted) return;
    await _change(
      () => widget.repository.updateProgress(
        operationId: item.id,
        status: status,
        completedItems: item.completedItems,
        totalItems: item.totalItems,
        resultSummary: cancel ? s.operationCancelled : s.operationFailed,
      ),
    );
  }

  Future<void> _note() async {
    final item = _item;
    if (item == null) return;
    final value = await showDialog<String>(
      context: context,
      builder: (_) => const _OperationNoteDialog(),
    );
    if (value == null || !mounted) return;
    await _change(
      () => widget.repository.appendEvent(
        operationId: item.id,
        level: OperationEventLevel.info,
        eventCode: 'operation.note',
        message: value,
      ),
    );
  }

  void _message(String value, bool error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(s.operationDetails),
      content: SizedBox(
        width: 520,
        child: _loading
            ? const SizedBox(
                height: 160,
                child: Center(child: CircularProgressIndicator()),
              )
            : _item == null
                ? Text(s.operationUpdateFailed)
                : _content(context, _item!),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(s.hideCode),
        ),
      ],
    );
  }

  Widget _content(BuildContext context, AdminOperation item) {
    final s = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final terminal = _isTerminal(item.status);
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StatusChip(
            label: _statusName(s, item.status),
            color: _statusColor(context, item.status),
          ),
          const SizedBox(height: 10),
          Text(item.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 5),
          Text(_typeName(s, item.type)),
          if (item.routerNameSnapshot != null) ...[
            const SizedBox(height: 5),
            Text(item.routerNameSnapshot!),
          ],
          if (item.sourceLabel.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(item.sourceLabel),
          ],
          if (item.totalItems > 0) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: Text(s.operationProgress)),
                Text('${item.completedItems} / ${item.totalItems}'),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: item.completedItems / item.totalItems,
              minHeight: 7,
            ),
          ],
          if (item.resultSummary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(item.resultSummary),
          ],
          const SizedBox(height: 12),
          if (terminal)
            Text(
              s.operationStateReadOnly,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            )
          else ...[
            if (item.status == AdminOperationStatus.queued)
              FilledButton.icon(
                onPressed: _busy ? null : _start,
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(s.operationStartTracking),
              ),
            if (item.status == AdminOperationStatus.running) ...[
              OutlinedButton.icon(
                onPressed: _busy ? null : _progress,
                icon: const Icon(Icons.tune_rounded),
                label: Text(s.operationUpdateProgress),
              ),
              const SizedBox(height: 6),
              FilledButton.icon(
                onPressed: _busy ? null : _complete,
                icon: const Icon(Icons.check_rounded),
                label: Text(s.operationMarkCompleted),
              ),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _closeAs(AdminOperationStatus.failed),
                  icon: const Icon(Icons.error_outline_rounded),
                  label: Text(s.operationMarkFailed),
                ),
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _closeAs(AdminOperationStatus.cancelled),
                  icon: const Icon(Icons.cancel_outlined),
                  label: Text(s.operationCancel),
                ),
              ],
            ),
            TextButton.icon(
              onPressed: _busy ? null : _note,
              icon: const Icon(Icons.note_add_outlined),
              label: Text(s.operationNote),
            ),
          ],
          if (terminal)
            TextButton.icon(
              onPressed: _busy ? null : _note,
              icon: const Icon(Icons.note_add_outlined),
              label: Text(s.operationNote),
            ),
          const Divider(height: 24),
          Text(s.operationEvents,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  )),
          const SizedBox(height: 8),
          if (_events.isEmpty)
            Text(
              s.noOperationEvents,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            )
          else
            ..._events.map((event) => _EventTile(event: event)),
        ],
      ),
    );
  }
}

class _ProgressValue {
  const _ProgressValue({required this.completed, required this.total});
  final int completed;
  final int total;
}

class _ProgressDialog extends StatefulWidget {
  const _ProgressDialog({required this.completed, required this.total});
  final int completed;
  final int total;

  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _completed;
  late final TextEditingController _total;
  String? _error;

  @override
  void initState() {
    super.initState();
    _completed = TextEditingController(text: widget.completed.toString());
    _total = TextEditingController(text: widget.total.toString());
  }

  @override
  void dispose() {
    _completed.dispose();
    _total.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    final number = int.tryParse(value?.trim() ?? '');
    return number == null || number < 0
        ? AppStrings.of(context).operationCountInvalid
        : null;
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final completed = int.parse(_completed.text.trim());
    final total = int.parse(_total.text.trim());
    if (completed > total) {
      setState(() => _error = AppStrings.of(context).operationProgressInvalid);
      return;
    }
    Navigator.of(context).pop(
      _ProgressValue(completed: completed, total: total),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(s.operationUpdateProgress),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _completed,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.operationCompletedItems),
              validator: _validate,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _total,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: s.operationTotalItemsLabel),
              validator: _validate,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(s.save)),
      ],
    );
  }
}

class _OperationNoteDialog extends StatefulWidget {
  const _OperationNoteDialog();

  @override
  State<_OperationNoteDialog> createState() => _OperationNoteDialogState();
}

class _OperationNoteDialogState extends State<_OperationNoteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(s.operationNote),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 4,
        decoration: InputDecoration(hintText: s.operationNoteRequired),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isNotEmpty) Navigator.of(context).pop(value);
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({required this.event});
  final OperationEvent event;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = switch (event.level) {
      OperationEventLevel.success => AppPalette.successDark,
      OperationEventLevel.warning => AppPalette.warningDark,
      OperationEventLevel.error => colors.error,
      OperationEventLevel.info => colors.primary,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event.message, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 3),
                Text(
                  _dateLabel(event.createdAt),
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

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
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

bool _isTerminal(AdminOperationStatus status) =>
    status == AdminOperationStatus.completed ||
    status == AdminOperationStatus.failed ||
    status == AdminOperationStatus.cancelled;

String _statusName(AppStrings s, AdminOperationStatus status) => switch (status) {
      AdminOperationStatus.queued => s.operationQueued,
      AdminOperationStatus.running => s.operationRunning,
      AdminOperationStatus.completed => s.operationCompleted,
      AdminOperationStatus.failed => s.operationFailed,
      AdminOperationStatus.cancelled => s.operationCancelled,
    };

Color _statusColor(BuildContext context, AdminOperationStatus status) =>
    switch (status) {
      AdminOperationStatus.queued =>
        Theme.of(context).colorScheme.onSurfaceVariant,
      AdminOperationStatus.running => Theme.of(context).colorScheme.primary,
      AdminOperationStatus.completed => AppPalette.successDark,
      AdminOperationStatus.failed => Theme.of(context).colorScheme.error,
      AdminOperationStatus.cancelled => AppPalette.warningDark,
    };

String _typeName(AppStrings s, AdminOperationType type) => switch (type) {
      AdminOperationType.voucherImport => s.typeVoucherImport,
      AdminOperationType.voucherExport => s.typeVoucherExport,
      AdminOperationType.backupRestore => s.typeBackupRestore,
      AdminOperationType.officialApiSync => s.typeOfficialApiSync,
      AdminOperationType.profileMaintenance => s.typeProfileMaintenance,
    };

String _dateLabel(DateTime date) {
  final value = date.toLocal();
  final year = value.year.toString().padLeft(4, '0');
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  return '$year-$month-$day $hour:$minute';
}
