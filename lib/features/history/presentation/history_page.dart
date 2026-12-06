import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../../operations/data/verification_session_repository.dart';
import '../../operations/domain/verification_session.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../routers/domain/router_profile.dart';
import '../data/history_repository.dart';
import '../domain/history_entry.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.repository,
    required this.sessionsRepository,
    required this.routerRepository,
  });
  final HistoryRepository repository;
  final VerificationSessionRepository sessionsRepository;
  final RouterProfileRepository routerRepository;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final _search = TextEditingController();
  List<HistoryEntry> _events = const [];
  List<VerificationSession> _sessions = const [];
  List<RouterProfile> _routers = const [];
  bool _loading = true;
  bool _failed = false;
  String _view = 'sessions';
  String _sourceFilter = 'all';
  String _routerFilter = 'all';
  String _query = '';

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() { _loading = true; _failed = false; });
    try {
      final events = await widget.repository.getRecent(limit: 500);
      final sessions = await widget.sessionsRepository.getRecent(limit: 500);
      final routers = await widget.routerRepository.getAll();
      if (!mounted) return;
      setState(() {
        _events = events; _sessions = sessions; _routers = routers; _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _failed = true; _loading = false; });
    }
  }

  String _routerName(String id) {
    for (final router in _routers) { if (router.id == id) return router.name; }
    return AppStrings.of(context).noRouterSelected;
  }

  List<VerificationSession> get _sessionsFiltered {
    final q = _query.trim().toLowerCase();
    return _sessions.where((session) {
      if (_routerFilter != 'all' && session.routerProfileId != _routerFilter) return false;
      return q.isEmpty || session.id.toLowerCase().contains(q) ||
          session.verifierId.toLowerCase().contains(q) ||
          _routerName(session.routerProfileId).toLowerCase().contains(q);
    }).toList(growable: false);
  }

  List<HistoryEntry> get _eventsFiltered {
    final q = _query.trim().toLowerCase();
    return _events.where((entry) {
      final matchSource = switch (_sourceFilter) {
        'audit' => entry.source == HistoryEntrySource.audit,
        'operation' => entry.source == HistoryEntrySource.operation,
        _ => true,
      };
      if (!matchSource) return false;
      return q.isEmpty || entry.title.toLowerCase().contains(q) ||
          entry.summary.toLowerCase().contains(q) ||
          entry.entityType.toLowerCase().contains(q) ||
          entry.entityId.toLowerCase().contains(q) ||
          entry.action.toLowerCase().contains(q);
    }).toList(growable: false);
  }

  void _openSession(VerificationSession session) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _SessionHistoryDetail(
        session: session,
        routerName: _routerName(session.routerProfileId),
        repository: widget.sessionsRepository,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(children: [
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 'sessions', label: Text(s.historySessions), icon: const Icon(Icons.fact_check_outlined)),
              ButtonSegment(value: 'activity', label: Text(s.historyActivity), icon: const Icon(Icons.history_rounded)),
            ],
            selected: {_view},
            onSelectionChanged: (values) {
              if (values.isNotEmpty) setState(() {
                _view = values.first; _query = ''; _search.clear();
              });
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: _view == 'sessions' ? s.searchHistorySessions : s.searchHistory,
              suffixIcon: _query.isEmpty ? null : IconButton(
                onPressed: () { _search.clear(); setState(() => _query = ''); },
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ),
          const SizedBox(height: 9),
          if (_view == 'sessions')
            DropdownButtonFormField<String>(
              initialValue: _routerFilter,
              decoration: InputDecoration(labelText: s.historyRouterFilter, prefixIcon: const Icon(Icons.router_outlined)),
              items: [
                DropdownMenuItem(value: 'all', child: Text(s.historyAllRouters)),
                ..._routers.map((router) => DropdownMenuItem(value: router.id, child: Text(router.name, overflow: TextOverflow.ellipsis))),
              ],
              onChanged: (value) { if (value != null) setState(() => _routerFilter = value); },
            )
          else
            DropdownButtonFormField<String>(
              initialValue: _sourceFilter,
              decoration: InputDecoration(labelText: s.historySource, prefixIcon: const Icon(Icons.filter_list_rounded)),
              items: [
                DropdownMenuItem(value: 'all', child: Text(s.allHistory)),
                DropdownMenuItem(value: 'audit', child: Text(s.auditHistory)),
                DropdownMenuItem(value: 'operation', child: Text(s.operationHistory)),
              ],
              onChanged: (value) { if (value != null) setState(() => _sourceFilter = value); },
            ),
        ]),
      ),
      Expanded(child: _body(context)),
    ]);
  }

  Widget _body(BuildContext context) {
    final s = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_failed) return Center(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.error_outline_rounded, color: colors.error, size: 40),
        const SizedBox(height: 10),
        Text(s.historyLoadFailed),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: Text(s.retry)),
      ],
    ));
    return _view == 'sessions' ? _sessionsBody(context) : _activityBody(context);
  }

  Widget _sessionsBody(BuildContext context) {
    final s = AppStrings.of(context);
    final sessions = _sessionsFiltered;
    final valid = _sessions.fold<int>(0, (sum, item) => sum + item.validCount);
    final invalid = _sessions.fold<int>(0, (sum, item) => sum + item.invalidCount);
    if (sessions.isEmpty) return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 70, 24, 24),
        children: [
          Icon(Icons.history_rounded, size: 64, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(height: 15),
          Text(_sessions.isEmpty ? s.historyNoSessions : s.historyNoMatches, textAlign: TextAlign.center),
        ],
      ),
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
        children: [
          Wrap(spacing: 7, runSpacing: 7, children: [
            _HistoryStatCard(s.historyTotalSessions, _sessions.length.toString(), Icons.timer_outlined, Theme.of(context).colorScheme.primary),
            _HistoryStatCard(s.verificationValid, valid.toString(), Icons.check_circle_outline_rounded, AppPalette.successDark),
            _HistoryStatCard(s.verificationInvalid, invalid.toString(), Icons.cancel_outlined, AppPalette.failure),
            _HistoryStatCard(s.historyLastSession, _dateLabel(_sessions.first.createdAt).split(' ').first, Icons.event_outlined, Theme.of(context).colorScheme.onSurfaceVariant),
          ]),
          const SizedBox(height: 13),
          for (final session in sessions)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _SessionHistoryCard(session: session, routerName: _routerName(session.routerProfileId), onTap: () => _openSession(session)),
            ),
        ],
      ),
    );
  }

  Widget _activityBody(BuildContext context) {
    final s = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final entries = _eventsFiltered;
    if (entries.isEmpty) return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(26, 80, 26, 24),
        children: [
          Icon(Icons.history_rounded, size: 64, color: colors.onSurfaceVariant),
          const SizedBox(height: 16),
          Text(_events.isEmpty ? s.historyEmpty : s.historyNoMatches, textAlign: TextAlign.center),
        ],
      ),
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
        itemCount: entries.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) => _HistoryCard(
          entry: entries[index],
          onTap: () => showDialog<void>(context: context, builder: (_) => _HistoryDetailDialog(entry: entries[index])),
        ),
      ),
    );
  }
}

class _HistoryStatCard extends StatelessWidget {
  const _HistoryStatCard(this.title, this.value, this.icon, this.color);
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 130, minHeight: 82),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withAlpha(110))),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, color: color, size: 16),
      const SizedBox(height: 5),
      Text(value, style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w900, fontFamily: 'monospace')),
      const SizedBox(height: 3),
      Text(title, maxLines: 2, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 9)),
    ]),
  );
}

class _SessionHistoryCard extends StatelessWidget {
  const _SessionHistoryCard({required this.session, required this.routerName, required this.onTap});
  final VerificationSession session;
  final String routerName;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final color = _sessionStatusColor(context, session.status);
    final id = session.id.length > 8 ? session.id.substring(0, 8) : session.id;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: session.status == VerificationSessionStatus.running ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant),
          ),
          child: Column(children: [
            Row(children: [
              _HistoryChip(label: _sessionStatusLabel(s, session.status), color: color),
              const Spacer(),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('Session #${id}', style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w900)),
                const SizedBox(height: 3),
                Text(_dateLabel(session.createdAt), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, fontFamily: 'monospace')),
              ]),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.router_rounded, size: 16, color: colors.primary),
              const SizedBox(width: 7),
              Expanded(child: Text(routerName, textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant, fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 11),
            Wrap(spacing: 13, runSpacing: 9, children: [
              _SessionCount(s.verificationSuspended, session.suspendedCount, AppPalette.warningDark),
              _SessionCount(s.verificationInvalid, session.invalidCount, AppPalette.failure),
              _SessionCount(s.verificationValid, session.validCount, AppPalette.successDark),
              _SessionCount(s.homeTotalResults, session.requestedCount, colors.onSurfaceVariant),
              _SessionCount(s.historyUnknownCount(session.unknownCount), session.unknownCount, AppPalette.warningDark),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _SessionCount extends StatelessWidget {
  const _SessionCount(this.label, this.value, this.color);
  final String label;
  final int value;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Text('$value', style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w900, fontFamily: 'monospace')),
    const SizedBox(width: 4),
    Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 9)),
  ]);
}

class _SessionHistoryDetail extends StatefulWidget {
  const _SessionHistoryDetail({required this.session, required this.routerName, required this.repository});
  final VerificationSession session;
  final String routerName;
  final VerificationSessionRepository repository;
  @override
  State<_SessionHistoryDetail> createState() => _SessionHistoryDetailState();
}
class _SessionHistoryDetailState extends State<_SessionHistoryDetail> {
  final _search = TextEditingController();
  List<VerificationSessionItem> _items = const [];
  bool _loading = true;
  bool _failed = false;
  String _filter = 'all';
  String _query = '';
  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _search.dispose(); super.dispose(); }
  Future<void> _load() async {
    if (!mounted) return;
    setState(() { _loading = true; _failed = false; });
    try {
      final result = await widget.repository.getItemsForSession(widget.session.id);
      if (!mounted) return;
      setState(() { _items = result; _loading = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _failed = true; _loading = false; });
    }
  }
  List<VerificationSessionItem> get _visible {
    final q = _query.trim().toLowerCase();
    return _items.where((item) {
      if (_filter != 'all' && item.status != _filter) return false;
      return q.isEmpty || item.maskedCode.toLowerCase().contains(q) || item.safeMessage.toLowerCase().contains(q);
    }).toList(growable: false);
  }
  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final id = widget.session.id.length > 8 ? widget.session.id.substring(0, 8) : widget.session.id;
    return Scaffold(
      appBar: AppBar(title: Text(s.historySessionDetails)),
      body: _loading ? const Center(child: CircularProgressIndicator())
          : _failed ? Center(child: OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: Text(s.retry)))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('Session #${id}', textAlign: TextAlign.end, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 5),
                      Text(widget.routerName, textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: const Theme.of(context).colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 10),
                      _HistoryChip(label: _sessionStatusLabel(s, widget.session.status), color: _sessionStatusColor(context, widget.session.status)),
                      const Divider(height: 20),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        _HistorySummaryChip(s.verificationValid, widget.session.validCount, AppPalette.successDark),
                        _HistorySummaryChip(s.verificationInvalid, widget.session.invalidCount, AppPalette.failure),
                        _HistorySummaryChip(s.verificationSuspended, widget.session.suspendedCount, AppPalette.warningDark),
                        _HistorySummaryChip(s.verificationResultUnknown, widget.session.unknownCount, Theme.of(context).colorScheme.onSurfaceVariant),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: s.searchHistoryResults, suffixIcon: _query.isEmpty ? null : IconButton(onPressed: () { _search.clear(); setState(() => _query = ''); }, icon: const Icon(Icons.close_rounded))),
                  ),
                  const SizedBox(height: 9),
                  DropdownButtonFormField<String>(
                    initialValue: _filter,
                    decoration: InputDecoration(labelText: s.historyResultFilter, prefixIcon: const Icon(Icons.filter_list_rounded)),
                    items: [
                      DropdownMenuItem(value: 'all', child: Text(s.historyAllResults)),
                      DropdownMenuItem(value: 'valid', child: Text(s.verificationValid)),
                      DropdownMenuItem(value: 'invalid', child: Text(s.verificationInvalid)),
                      DropdownMenuItem(value: 'suspended', child: Text(s.verificationSuspended)),
                      DropdownMenuItem(value: 'unknown', child: Text(s.verificationResultUnknown)),
                    ],
                    onChanged: (v) { if (v != null) setState(() => _filter = v); },
                  ),
                  const SizedBox(height: 12),
                  Text(s.historyResultCount(_visible.length, _items.length), textAlign: TextAlign.end),
                  const SizedBox(height: 9),
                  if (_items.isEmpty)
                    Text(s.historyNoSessionItems, textAlign: TextAlign.center)
                  else if (_visible.isEmpty)
                    Text(s.historyNoMatches, textAlign: TextAlign.center)
                  else
                    for (final item in _visible)
                      Padding(padding: const EdgeInsets.only(bottom: 8), child: _SessionResultCard(item: item)),
                ],
              ),
            ),
    );
  }
}

class _SessionResultCard extends StatelessWidget {
  const _SessionResultCard({required this.item});
  final VerificationSessionItem item;
  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final color = _itemStatusColor(context, item.status);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(15), border: Border.all(color: color.withAlpha(90))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(_itemStatusIcon(item.status), color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            _HistoryChip(label: _itemStatusLabel(s, item.status), color: color),
            const Spacer(),
            Text(item.maskedCode, textDirection: TextDirection.ltr, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 13, fontWeight: FontWeight.w900, fontFamily: 'monospace')),
          ]),
          if (item.safeMessage.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(item.safeMessage, textAlign: TextAlign.end, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: const Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
          const SizedBox(height: 6),
          Text(_dateLabel(item.verifiedAt), textAlign: TextAlign.end, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: const Theme.of(context).colorScheme.onSurfaceVariant, fontFamily: 'monospace')),
        ])),
      ]),
    );
  }
}

String _sessionStatusLabel(AppStrings s, VerificationSessionStatus v) => switch (v) {
  VerificationSessionStatus.running => s.verificationStatusRunning,
  VerificationSessionStatus.completed => s.verificationStatusCompleted,
  VerificationSessionStatus.partial => s.verificationStatusPartial,
  VerificationSessionStatus.indeterminate => s.verificationStatusIndeterminate,
  VerificationSessionStatus.failed => s.verificationStatusFailed,
};
Color _sessionStatusColor(BuildContext c, VerificationSessionStatus v) => switch (v) {
  VerificationSessionStatus.running => Theme.of(c).colorScheme.primary,
  VerificationSessionStatus.completed => AppPalette.successDark,
  VerificationSessionStatus.partial => AppPalette.warningDark,
  VerificationSessionStatus.indeterminate => AppPalette.warningDark,
  VerificationSessionStatus.failed => Theme.of(c).colorScheme.error,
};
String _itemStatusLabel(AppStrings s, String v) => switch (v) {
  'valid' => s.verificationValid,
  'invalid' => s.verificationInvalid,
  'suspended' => s.verificationSuspended,
  _ => s.verificationResultUnknown,
};
Color _itemStatusColor(BuildContext c, String v) => switch (v) {
  'valid' => AppPalette.successDark,
  'invalid' => AppPalette.failure,
  'suspended' => AppPalette.warningDark,
  _ => Theme.of(c).colorScheme.onSurfaceVariant,
};
IconData _itemStatusIcon(String v) => switch (v) {
  'valid' => Icons.check_circle_outline_rounded,
  'invalid' => Icons.cancel_outlined,
  'suspended' => Icons.pause_circle_outline_rounded,
  _ => Icons.help_outline_rounded,
};
class _HistorySummaryChip extends StatelessWidget {
  const _HistorySummaryChip(this.label, this.value, this.color);
  final String label;
  final int value;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(color: color.withAlpha(20), borderRadius: BorderRadius.circular(30), border: Border.all(color: color.withAlpha(75))),
    child: Text('$label: $value', style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800)),
  );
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
                  ? Theme.of(context).colorScheme.outlineVariant
                  : Theme.of(context).colorScheme.outlineVariant,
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
