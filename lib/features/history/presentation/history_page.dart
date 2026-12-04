import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../data/history_repository.dart';
import '../domain/history_entry.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.repository});

  final HistoryRepository repository;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final _search = TextEditingController();
  List<HistoryEntry> _entries = const [];
  bool _loading = true;
  bool _failed = false;
  String _sourceFilter = 'all';
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final entries = await widget.repository.getRecent(limit: 500);
      if (!mounted) return;
      setState(() {
        _entries = entries;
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

  List<HistoryEntry> get _visibleEntries {
    final query = _query.trim().toLowerCase();
    return _entries.where((entry) {
      final sourceMatches = switch (_sourceFilter) {
        'audit' => entry.source == HistoryEntrySource.audit,
        'operation' => entry.source == HistoryEntrySource.operation,
        _ => true,
      };
      if (!sourceMatches) return false;
      if (query.isEmpty) return true;
      return entry.title.toLowerCase().contains(query) ||
          entry.summary.toLowerCase().contains(query) ||
          entry.entityType.toLowerCase().contains(query) ||
          entry.entityId.toLowerCase().contains(query) ||
          entry.action.toLowerCase().contains(query);
    }).toList(growable: false);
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
              Text(
                s.historyTitle,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: s.searchHistory,
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: _sourceFilter,
                decoration: InputDecoration(
                  labelText: s.historySource,
                  prefixIcon: const Icon(Icons.filter_list_rounded),
                ),
                items: [
                  DropdownMenuItem(value: 'all', child: Text(s.allHistory)),
                  DropdownMenuItem(value: 'audit', child: Text(s.auditHistory)),
                  DropdownMenuItem(
                    value: 'operation',
                    child: Text(s.operationHistory),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _sourceFilter = value);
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
            Icon(Icons.error_outline_rounded, color: colors.error, size: 40),
            const SizedBox(height: 10),
            Text(s.historyLoadFailed),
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

    final entries = _visibleEntries;
    if (entries.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(26, 80, 26, 24),
          children: [
            Icon(Icons.history_rounded,
                size: 64, color: colors.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(
              _entries.isEmpty ? s.historyEmpty : s.historyNoMatches,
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
        itemCount: entries.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) => _HistoryCard(
          entry: entries[index],
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => _HistoryDetailDialog(entry: entries[index]),
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry, required this.onTap});

  final HistoryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final levelColor = _levelColor(context, entry.level);
    final sourceLabel = entry.source == HistoryEntrySource.audit
        ? s.auditHistory
        : s.operationHistory;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppPalette.darkBorder
                  : AppPalette.lightBorder,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: levelColor.withAlpha(24),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  entry.source == HistoryEntrySource.audit
                      ? Icons.fact_check_outlined
                      : Icons.track_changes_rounded,
                  color: levelColor,
                  size: 19,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _HistoryChip(label: sourceLabel, color: levelColor),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      entry.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.4,
                          ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      _dateLabel(entry.createdAt),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryDetailDialog extends StatelessWidget {
  const _HistoryDetailDialog({required this.entry});

  final HistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final source = entry.source == HistoryEntrySource.audit
        ? s.auditHistory
        : s.operationHistory;
    final metadata = _prettyMetadata(entry.metadataJson);

    return AlertDialog(
      title: Text(s.historyDetails),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DetailRow(label: s.historySource, value: source),
              _DetailRow(label: s.historyEntityType, value: entry.entityType),
              _DetailRow(label: s.historyReference, value: entry.entityId),
              _DetailRow(label: s.historyAction, value: entry.action),
              _DetailRow(label: s.historyTime, value: _dateLabel(entry.createdAt)),
              const SizedBox(height: 10),
              Text(
                entry.title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
              SelectableText(entry.summary),
              if (metadata != null) ...[
                const Divider(height: 24),
                Text(
                  s.historyMetadata,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 7),
                SelectableText(metadata),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.hideCode),
        ),
      ],
    );
  }

  String? _prettyMetadata(String? input) {
    if (input == null || input.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(input);
      return const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {
      return input;
    }
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 116,
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryChip extends StatelessWidget {
  const _HistoryChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: color.withAlpha(22),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      );
}

Color _levelColor(BuildContext context, HistoryEntryLevel level) => switch (level) {
      HistoryEntryLevel.success => AppPalette.successDark,
      HistoryEntryLevel.warning => AppPalette.warningDark,
      HistoryEntryLevel.error => Theme.of(context).colorScheme.error,
      HistoryEntryLevel.info => Theme.of(context).colorScheme.primary,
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
