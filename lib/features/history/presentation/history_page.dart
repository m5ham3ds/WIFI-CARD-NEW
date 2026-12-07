import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../../operations/data/legacy_test_repository.dart';
import '../../operations/data/verification_session_repository.dart';
import '../../operations/domain/verification_session.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../routers/domain/router_profile.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({
    super.key,
    required this.sessionsRepository,
    required this.legacyTestRepository,
    required this.routerRepository,
  });

  final VerificationSessionRepository sessionsRepository;
  final LegacyTestRepository legacyTestRepository;
  final RouterProfileRepository routerRepository;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final _search = TextEditingController();
  List<VerificationSession> _apiSessions = const [];
  List<LegacyTestSessionRecord> _portalSessions = const [];
  List<RouterProfile> _routers = const [];
  bool _loading = true;
  bool _failed = false;
  String _type = 'all';
  String _router = 'all';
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
      final apiFuture = widget.sessionsRepository.getRecent(limit: 500);
      final portalFuture =
          widget.legacyTestRepository.getRecentSessions(limit: 5000);
      final routerFuture = widget.routerRepository.getAll();
      final api = await apiFuture;
      final portal = await portalFuture;
      final routers = await routerFuture;
      if (!mounted) return;
      setState(() {
        _apiSessions = api;
        _portalSessions = portal;
        _routers = routers;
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

  String _routerName(String id) {
    for (final router in _routers) {
      if (router.id == id) return router.name;
    }
    return AppStrings.of(context).noRouterSelected;
  }

  List<_HistorySessionRow> get _visible {
    final q = _query.trim().toLowerCase();
    final rows = <_HistorySessionRow>[
      if (_type != 'api')
        ..._portalSessions
            .where((s) => _router == 'all' || s.routerProfileId == _router)
            .where((s) => q.isEmpty ||
                s.id.toLowerCase().contains(q) ||
                s.routerName.toLowerCase().contains(q) ||
                s.status.toLowerCase().contains(q) ||
                s.message.toLowerCase().contains(q))
            .map(_HistorySessionRow.portal),
      if (_type != 'portal')
        ..._apiSessions
            .where((s) => _router == 'all' || s.routerProfileId == _router)
            .where((s) => q.isEmpty ||
                s.id.toLowerCase().contains(q) ||
                s.verifierId.toLowerCase().contains(q) ||
                _routerName(s.routerProfileId).toLowerCase().contains(q))
            .map(_HistorySessionRow.api),
    ];
    rows.sort((a, b) => b.date.compareTo(a.date));
    return rows;
  }

  void _openPortal(LegacyTestSessionRecord session) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _LegacySessionDetail(
        session: session,
        repository: widget.legacyTestRepository,
      ),
    ));
  }

  void _openApi(VerificationSession session) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _ApiSessionDetail(
        session: session,
        routerName: _routerName(session.routerProfileId),
        repository: widget.sessionsRepository,
      ),
    ));
  }

  Widget _routerPicker(AppStrings s) {
    final c = Theme.of(context).colorScheme;
    final label = _router == 'all' ? s.historyAllRouters : _routerName(_router);
    return PopupMenuButton<String>(
      tooltip: s.historyRouterFilter,
      onSelected: (value) => setState(() => _router = value),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'all',
          child: _RouterMenuLabel(label: s.historyAllRouters, selected: _router == 'all'),
        ),
        ..._routers.map((r) => PopupMenuItem(
              value: r.id,
              child: _RouterMenuLabel(label: r.name, selected: _router == r.id),
            )),
      ],
      child: Container(
        constraints: const BoxConstraints(maxWidth: 154, minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(color: c.outlineVariant),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.router_outlined, size: 17, color: c.primary),
            const SizedBox(width: 7),
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 4),
            Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: c.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(AppStrings s) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          children: [
            TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: s.searchHistorySessions,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: s.cancel,
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _TypeChoice(label: s.historyAllSessionTypes, selected: _type == 'all', onTap: () => setState(() => _type = 'all')),
                        const SizedBox(width: 6),
                        _TypeChoice(label: s.historyPortalSessions, selected: _type == 'portal', onTap: () => setState(() => _type = 'portal')),
                        const SizedBox(width: 6),
                        _TypeChoice(label: s.historyApiSessions, selected: _type == 'api', onTap: () => setState(() => _type = 'api')),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _routerPicker(s),
              ],
            ),
          ],
        ),
      );

  Widget _list(AppStrings s) {
    final rows = _visible;
    if (rows.isEmpty) {
      final isEmpty = _apiSessions.isEmpty && _portalSessions.isEmpty;
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(22, 58, 22, 24),
          children: [
            _EmptyHistory(
              icon: isEmpty ? Icons.history_rounded : Icons.search_off_rounded,
              title: isEmpty ? s.historyNoSessions : s.historyNoMatches,
              subtitle: isEmpty ? s.historyHeaderSubtitle : s.searchHistorySessions,
            ),
          ],
        ),
      );
    }

    final portal = rows.map((r) => r.portal).whereType<LegacyTestSessionRecord>().toList();
    final api = rows.map((r) => r.api).whereType<VerificationSession>().toList();
    final success = portal.fold<int>(0, (sum, x) => sum + x.successCount) +
        api.fold<int>(0, (sum, x) => sum + x.validCount);
    final invalid = portal.fold<int>(0, (sum, x) => sum + x.failureCount) +
        api.fold<int>(0, (sum, x) => sum + x.invalidCount);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
        itemCount: rows.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _HistoryOverview(
                total: rows.length,
                success: success,
                invalid: invalid,
                latest: _date(rows.first.date).split(' ').first,
              ),
            );
          }
          final row = rows[index - 1];
          if (row.portal != null) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PortalSessionCard(
                session: row.portal!,
                onTap: () => _openPortal(row.portal!),
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _ApiSessionCard(
              session: row.api!,
              routerName: _routerName(row.api!.routerProfileId),
              onTap: () => _openApi(row.api!),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Column(
      children: [
        _toolbar(s),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _failed
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.error_outline_rounded, size: 42, color: Theme.of(context).colorScheme.error),
                            const SizedBox(height: 10),
                            Text(s.historyLoadFailed, textAlign: TextAlign.center),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: Text(s.retry)),
                          ],
                        ),
                      ),
                    )
                  : _list(s),
        ),
      ],
    );
  }
}

class _RouterMenuLabel extends StatelessWidget {
  const _RouterMenuLabel({required this.label, required this.selected});
  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(selected ? Icons.check_rounded : Icons.router_outlined, size: 17, color: selected ? c.primary : c.onSurfaceVariant),
        const SizedBox(width: 8),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

class _TypeChoice extends StatelessWidget {
  const _TypeChoice({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      labelStyle: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.w800 : FontWeight.w600, color: selected ? c.onPrimaryContainer : c.onSurfaceVariant),
      side: BorderSide(color: selected ? c.primary.withAlpha(130) : c.outlineVariant),
    );
  }
}

class _HistoryOverview extends StatelessWidget {
  const _HistoryOverview({required this.total, required this.success, required this.invalid, required this.latest});
  final int total;
  final int success;
  final int invalid;
  final String latest;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = Theme.of(context).colorScheme;
    final items = <_Metric>[
      _Metric(s.historyTotalSessions, total, Icons.folder_copy_outlined, c.primary),
      _Metric(s.verificationValid, success, Icons.check_circle_outline_rounded, AppPalette.successDark),
      _Metric(s.verificationInvalid, invalid, Icons.cancel_outlined, AppPalette.failure),
      _Metric(s.historyLastSession, latest, Icons.schedule_rounded, c.onSurfaceVariant),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - 8) / 2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: items.map((m) => SizedBox(width: width, child: _MetricCard(metric: m))).toList(),
        );
      },
    );
  }
}

class _Metric {
  const _Metric(this.label, this.value, this.icon, this.color);
  final String label;
  final Object value;
  final IconData icon;
  final Color color;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});
  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      height: 78,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: c.outlineVariant)),
      child: Row(
        children: [
          Container(width: 38, height: 38, decoration: BoxDecoration(color: metric.color.withAlpha(22), borderRadius: BorderRadius.circular(12)), child: Icon(metric.icon, color: metric.color, size: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(metric.value.toString(), maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: metric.color, fontWeight: FontWeight.w900, fontFamily: metric.value is int ? 'monospace' : null)),
                const SizedBox(height: 2),
                Text(metric.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontSize: 10)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HistorySessionRow {
  _HistorySessionRow.portal(LegacyTestSessionRecord value) : portal = value, api = null, date = value.createdAt;
  _HistorySessionRow.api(VerificationSession value) : portal = null, api = value, date = value.createdAt;
  final LegacyTestSessionRecord? portal;
  final VerificationSession? api;
  final DateTime date;
}

class _PortalSessionCard extends StatelessWidget {
  const _PortalSessionCard({required this.session, required this.onTap});
  final LegacyTestSessionRecord session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = Theme.of(context).colorScheme;
    final statusColor = _legacyColor(context, session.status);
    final pending = (session.requestedCount - session.completedCount).clamp(0, session.requestedCount).toInt();
    final valid = (session.successCount - session.twoDevicesCount).clamp(0, session.successCount).toInt();
    final progress = session.requestedCount == 0 ? 0.0 : (session.completedCount / session.requestedCount).clamp(0.0, 1.0).toDouble();

    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _isActive(session.status) ? c.primary.withAlpha(180) : c.outlineVariant, width: _isActive(session.status) ? 1.4 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _StatusPill(label: s.historyLegacyStatus(session.status), color: statusColor),
                  const SizedBox(width: 6),
                  _StatusPill(label: s.historyPortalSessions, color: c.primary, subtle: true),
                  const Spacer(),
                  Flexible(child: Text('Session #' + _shortId(session.id), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.end, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900))),
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_left_rounded, color: c.onSurfaceVariant),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.router_outlined, size: 17, color: c.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(session.routerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800))),
                  const SizedBox(width: 8),
                  Icon(Icons.calendar_today_outlined, size: 13, color: c.onSurfaceVariant),
                  const SizedBox(width: 5),
                  Text(_date(session.createdAt), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontFamily: 'monospace')),
                ],
              ),
              const SizedBox(height: 13),
              Row(
                children: [
                  Expanded(child: _CountTile(label: s.verificationValid, value: valid, color: AppPalette.successDark)),
                  const SizedBox(width: 6),
                  Expanded(child: _CountTile(label: s.historyTwoDevices, value: session.twoDevicesCount, color: AppPalette.warningDark)),
                  const SizedBox(width: 6),
                  Expanded(child: _CountTile(label: s.verificationInvalid, value: session.failureCount, color: AppPalette.failure)),
                  const SizedBox(width: 6),
                  Expanded(child: _CountTile(label: s.historyTechnical, value: session.technicalCount, color: c.onSurfaceVariant)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 6, backgroundColor: c.surfaceContainerHighest))),
                  const SizedBox(width: 10),
                  Text(session.completedCount.toString() + '/' + session.requestedCount.toString(), textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w800, fontFamily: 'monospace')),
                  const SizedBox(width: 8),
                  Text(s.historyPendingCards + ': ' + pending.toString(), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ApiSessionCard extends StatelessWidget {
  const _ApiSessionCard({required this.session, required this.routerName, required this.onTap});
  final VerificationSession session;
  final String routerName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = Theme.of(context).colorScheme;
    final processed = session.validCount + session.invalidCount + session.suspendedCount + session.unknownCount;
    final progress = session.requestedCount == 0 ? 0.0 : (processed / session.requestedCount).clamp(0.0, 1.0).toDouble();
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: c.outlineVariant)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _StatusPill(label: _apiStatusLabel(s, session.status), color: _apiColor(context, session.status)),
                  const SizedBox(width: 6),
                  _StatusPill(label: s.historyApiSessions, color: c.tertiary, subtle: true),
                  const Spacer(),
                  Flexible(child: Text('Session #' + _shortId(session.id), maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w900))),
                  const SizedBox(width: 6),
                  Icon(Icons.chevron_left_rounded, color: c.onSurfaceVariant),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.router_outlined, size: 17, color: c.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(routerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800))),
                  const SizedBox(width: 8),
                  Text(_date(session.createdAt), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontFamily: 'monospace')),
                ],
              ),
              const SizedBox(height: 13),
              Row(
                children: [
                  Expanded(child: _CountTile(label: s.verificationValid, value: session.validCount, color: AppPalette.successDark)),
                  const SizedBox(width: 6),
                  Expanded(child: _CountTile(label: s.verificationInvalid, value: session.invalidCount, color: AppPalette.failure)),
                  const SizedBox(width: 6),
                  Expanded(child: _CountTile(label: s.verificationSuspended, value: session.suspendedCount, color: AppPalette.warningDark)),
                  const SizedBox(width: 6),
                  Expanded(child: _CountTile(label: s.verificationResultUnknown, value: session.unknownCount, color: c.onSurfaceVariant)),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 6, backgroundColor: c.surfaceContainerHighest))),
                  const SizedBox(width: 10),
                  Text(processed.toString() + '/' + session.requestedCount.toString(), textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontFamily: 'monospace', fontWeight: FontWeight.w800)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
      decoration: BoxDecoration(color: color.withAlpha(15), borderRadius: BorderRadius.circular(11), border: Border.all(color: color.withAlpha(60))),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(value.toString(), style: TextStyle(color: color, fontFamily: 'monospace', fontSize: 15, fontWeight: FontWeight.w900)),
          const SizedBox(height: 3),
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant, fontSize: 9, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color, this.subtle = false});
  final String label;
  final Color color;
  final bool subtle;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(color: color.withAlpha(subtle ? 14 : 25), borderRadius: BorderRadius.circular(30), border: Border.all(color: color.withAlpha(subtle ? 45 : 90))),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800)),
      );
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: c.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(subtitle, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant, height: 1.4)),
          ],
        ),
      ),
    );
  }
}

class _LegacySessionDetail extends StatefulWidget {
  const _LegacySessionDetail({required this.session, required this.repository});
  final LegacyTestSessionRecord session;
  final LegacyTestRepository repository;

  @override
  State<_LegacySessionDetail> createState() => _LegacySessionDetailState();
}

class _LegacySessionDetailState extends State<_LegacySessionDetail> {
  final _search = TextEditingController();
  late LegacyTestSessionRecord _session = widget.session;
  List<LegacyTestResultRecord> _results = const [];
  bool _loading = true;
  bool _failed = false;
  String _filter = 'all';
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
    setState(() { _loading = true; _failed = false; });
    try {
      final s = await widget.repository.getSession(widget.session.id);
      final results = await widget.repository.getResults(widget.session.id);
      if (!mounted) return;
      setState(() {
        _session = s ?? widget.session;
        _results = results;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() { _failed = true; _loading = false; });
    }
  }

  bool _two(LegacyTestResultRecord item) => item.category == 'SUCCESS' &&
      (item.subReason == 'TWO_DEVICES_SUCCESS' || item.successReason == 'TWO_DEVICES_ACTIVE_CARD');
  bool _technical(LegacyTestResultRecord item) =>
      const {'TIMEOUT', 'NETWORK_ERROR', 'ENGINE_ERROR'}.contains(item.category);

  bool _match(LegacyTestResultRecord item) => switch (_filter) {
    'success' => item.category == 'SUCCESS' && !_two(item),
    'failure' => item.category == 'FAILURE',
    'two_devices' => _two(item),
    'technical' => _technical(item),
    _ => true,
  };

  List<LegacyTestResultRecord> get _visible {
    final q = _query.trim().toLowerCase();
    return _results.where((item) => _match(item) &&
      (q.isEmpty || item.maskedCode.toLowerCase().contains(q) ||
       item.message.toLowerCase().contains(q) || item.subReason.toLowerCase().contains(q)))
      .toList(growable: false);
  }

  int _count(String filter) => _results.where((item) {
    final two = _two(item);
    return switch (filter) {
      'success' => item.category == 'SUCCESS' && !two,
      'failure' => item.category == 'FAILURE',
      'two_devices' => two,
      'technical' => _technical(item),
      _ => true,
    };
  }).length;

  String _label(LegacyTestResultRecord item, AppStrings s) {
    if (_two(item)) return s.historyTwoDevices;
    if (item.category == 'SUCCESS') return s.verificationValid;
    if (item.category == 'FAILURE') return s.verificationInvalid;
    return s.historyTechnical;
  }

  Color _color(BuildContext context, LegacyTestResultRecord item) {
    if (_two(item)) return AppPalette.warningDark;
    if (item.category == 'SUCCESS') return AppPalette.successDark;
    if (item.category == 'FAILURE') return Theme.of(context).colorScheme.error;
    return AppPalette.warningDark;
  }

  Widget _filterChip(String value, String label) {
    final selected = _filter == value;
    final c = Theme.of(context).colorScheme;
    return ChoiceChip(
      label: Text(label + '  ' + _count(value).toString()),
      selected: selected,
      onSelected: (_) => setState(() => _filter = value),
      showCheckmark: false,
      labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? c.onPrimaryContainer : c.onSurfaceVariant),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final session = _session;
    final c = Theme.of(context).colorScheme;
    final pending = (session.requestedCount - session.completedCount).clamp(0, session.requestedCount).toInt();
    final valid = (session.successCount - session.twoDevicesCount).clamp(0, session.successCount).toInt();
    final visible = _visible;

    return Scaffold(
      appBar: AppBar(title: Text(s.historySessionDetails), actions: [
        IconButton(tooltip: s.retry, onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
              ? Center(child: OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: Text(s.retry)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        sliver: SliverToBoxAdapter(
                          child: _PortalHero(session: session, pending: pending, valid: valid),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                        sliver: SliverToBoxAdapter(
                          child: _SessionMetadata(fields: [
                            _Metadata(s.historyRouterId, session.routerProfileId),
                            _Metadata(s.historyBatchId, session.batchId),
                            _Metadata(s.historySessionCreated, _date(session.createdAt)),
                            _Metadata(s.historySessionStarted, session.startedAt == null ? '—' : _date(session.startedAt!)),
                            _Metadata(s.historySessionFinished, session.finishedAt == null ? '—' : _date(session.finishedAt!)),
                            _Metadata(s.historySessionDuration, _duration(_between(session.startedAt, session.finishedAt))),
                            _Metadata(s.historyBatchPrefix, session.batchPrefix.isEmpty ? '—' : session.batchPrefix),
                            _Metadata(s.historyBatchLength, session.batchCodeLength == 0 ? '—' : session.batchCodeLength.toString()),
                            _Metadata(s.historyBatchCharset, session.batchCharset.isEmpty ? '—' : session.batchCharset),
                            if (session.message.trim().isNotEmpty) _Metadata(s.historySessionMessage, session.message),
                          ]),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 5),
                        sliver: SliverToBoxAdapter(
                          child: _SectionHeading(s.legacyTestResultsTitle, s.historyResultCount(visible.length, _results.length)),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                        sliver: SliverToBoxAdapter(
                          child: TextField(
                            controller: _search,
                            onChanged: (v) => setState(() => _query = v),
                            decoration: InputDecoration(
                              hintText: s.searchHistoryResults,
                              prefixIcon: const Icon(Icons.search_rounded),
                              suffixIcon: _query.isEmpty ? null : IconButton(onPressed: () { _search.clear(); setState(() => _query = ''); }, icon: const Icon(Icons.close_rounded)),
                            ),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 43,
                          child: ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            scrollDirection: Axis.horizontal,
                            children: [
                              _filterChip('all', s.historyAllResults),
                              const SizedBox(width: 6),
                              _filterChip('success', s.verificationValid),
                              const SizedBox(width: 6),
                              _filterChip('failure', s.verificationInvalid),
                              const SizedBox(width: 6),
                              _filterChip('two_devices', s.historyTwoDevices),
                              const SizedBox(width: 6),
                              _filterChip('technical', s.historyTechnical),
                            ],
                          ),
                        ),
                      ),
                      if (_results.isEmpty)
                        SliverFillRemaining(hasScrollBody: false, child: _EmptyHistory(icon: Icons.credit_card_off_outlined, title: s.historyNoLegacyResults, subtitle: s.historyNoSessionItems))
                      else if (visible.isEmpty)
                        SliverFillRemaining(hasScrollBody: false, child: _EmptyHistory(icon: Icons.search_off_rounded, title: s.historyNoMatches, subtitle: s.searchHistoryResults))
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, i) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _LegacyResultCard(
                                  result: visible[i],
                                  label: _label(visible[i], s),
                                  color: _color(context, visible[i]),
                                  duration: _durationMs(visible[i].durationMs, s),
                                ),
                              ),
                              childCount: visible.length,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _PortalHero extends StatelessWidget {
  const _PortalHero({required this.session, required this.pending, required this.valid});
  final LegacyTestSessionRecord session;
  final int pending;
  final int valid;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = Theme.of(context).colorScheme;
    final progress = session.requestedCount == 0 ? 0.0 : (session.completedCount / session.requestedCount).clamp(0.0, 1.0).toDouble();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.outlineVariant)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Session #' + _shortId(session.id), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 5),
                    Text(session.routerName, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(_date(session.createdAt), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontFamily: 'monospace')),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusPill(s.historyLegacyStatus(session.status), _legacyColor(context, session.status)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 7, backgroundColor: c.surfaceContainerHighest))),
              const SizedBox(width: 10),
              Text(session.completedCount.toString() + '/' + session.requestedCount.toString(), textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w900, fontFamily: 'monospace')),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _CountTile(s.verificationValid, valid, AppPalette.successDark)),
              const SizedBox(width: 7),
              Expanded(child: _CountTile(s.historyTwoDevices, session.twoDevicesCount, AppPalette.warningDark)),
              const SizedBox(width: 7),
              Expanded(child: _CountTile(s.verificationInvalid, session.failureCount, AppPalette.failure)),
              const SizedBox(width: 7),
              Expanded(child: _CountTile(s.historyTechnical, session.technicalCount, c.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _StatusPill(s.historyRequestedCards + ': ' + session.requestedCount.toString(), c.onSurfaceVariant, subtle: true),
              _StatusPill(s.historyTestedCards + ': ' + session.completedCount.toString(), c.primary, subtle: true),
              _StatusPill(s.historyPendingCards + ': ' + pending.toString(), AppPalette.warningDark, subtle: true),
            ],
          ),
        ],
      ),
    );
  }
}

class _SessionMetadata extends StatelessWidget {
  const _SessionMetadata({required this.fields});
  final List<_Metadata> fields;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          leading: Icon(Icons.info_outline_rounded, color: Theme.of(context).colorScheme.primary),
          title: Text(AppStrings.of(context).historySessionDetails, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          children: fields.map((f) => _DetailField(f.label, f.value)).toList(growable: false),
        ),
      );
}

class _Metadata {
  const _Metadata(this.label, this.value);
  final String label;
  final String value;
}

class _DetailField extends StatelessWidget {
  const _DetailField(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          SelectableText(value, textDirection: value.contains('-') || value.contains('_') ? TextDirection.ltr : null, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _LegacyResultCard extends StatelessWidget {
  const _LegacyResultCard({required this.result, required this.label, required this.color, required this.duration});
  final LegacyTestResultRecord result;
  final String label;
  final Color color;
  final String duration;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final two = result.category == 'SUCCESS' && (result.subReason == 'TWO_DEVICES_SUCCESS' || result.successReason == 'TWO_DEVICES_ACTIVE_CARD');
    final icon = two ? Icons.devices_other_rounded : result.category == 'SUCCESS' ? Icons.check_circle_rounded : result.category == 'FAILURE' ? Icons.cancel_rounded : Icons.error_outline_rounded;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withAlpha(90))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withAlpha(20), borderRadius: BorderRadius.circular(11)), child: Icon(icon, color: color, size: 19)),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: SelectableText(result.maskedCode, textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontFamily: 'monospace', fontWeight: FontWeight.w900))),
                    const SizedBox(width: 8),
                    _StatusPill(label, color),
                  ],
                ),
                if (result.message.trim().isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(result.message, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant, height: 1.4)),
                ],
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(child: Text(_date(result.testedAt), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontFamily: 'monospace'))),
                    Text(duration, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ApiSessionDetail extends StatefulWidget {
  const _ApiSessionDetail({required this.session, required this.routerName, required this.repository});
  final VerificationSession session;
  final String routerName;
  final VerificationSessionRepository repository;

  @override
  State<_ApiSessionDetail> createState() => _ApiSessionDetailState();
}

class _ApiSessionDetailState extends State<_ApiSessionDetail> {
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
      final items = await widget.repository.getItemsForSession(widget.session.id);
      if (!mounted) return;
      setState(() { _items = items; _loading = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _failed = true; _loading = false; });
    }
  }

  List<VerificationSessionItem> get _visible {
    final q = _query.trim().toLowerCase();
    return _items.where((item) {
      if (_filter != 'all' && item.status != _filter) return false;
      return q.isEmpty || item.maskedCode.toLowerCase().contains(q) ||
          item.safeMessage.toLowerCase().contains(q) ||
          (item.providerReference?.toLowerCase().contains(q) ?? false);
    }).toList(growable: false);
  }

  int _count(String filter) => _items.where((item) => filter == 'all' || item.status == filter).length;

  Widget _chip(String value, String label) {
    final selected = _filter == value;
    final c = Theme.of(context).colorScheme;
    return ChoiceChip(
      label: Text(label + '  ' + _count(value).toString()),
      selected: selected,
      onSelected: (_) => setState(() => _filter = value),
      showCheckmark: false,
      labelStyle: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: selected ? c.onPrimaryContainer : c.onSurfaceVariant),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = Theme.of(context).colorScheme;
    final session = widget.session;
    final visible = _visible;
    final processed = session.validCount + session.invalidCount + session.suspendedCount + session.unknownCount;
    final progress = session.requestedCount == 0 ? 0.0 : (processed / session.requestedCount).clamp(0.0, 1.0).toDouble();
    return Scaffold(
      appBar: AppBar(title: Text(s.historySessionDetails), actions: [IconButton(tooltip: s.retry, onPressed: _load, icon: const Icon(Icons.refresh_rounded))]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
              ? Center(child: OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh_rounded), label: Text(s.retry)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        sliver: SliverToBoxAdapter(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: c.outlineVariant)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Session #' + _shortId(session.id), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                                          const SizedBox(height: 5),
                                          Text(widget.routerName, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w700)),
                                          const SizedBox(height: 4),
                                          Text(_date(session.createdAt), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontFamily: 'monospace')),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _StatusPill(_apiStatus(s, session.status), _apiColor(context, session.status)),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 7, backgroundColor: c.surfaceContainerHighest))),
                                    const SizedBox(width: 10),
                                    Text(processed.toString() + '/' + session.requestedCount.toString(), textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w900, fontFamily: 'monospace')),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  children: [
                                    Expanded(child: _CountTile(s.verificationValid, session.validCount, AppPalette.successDark)),
                                    const SizedBox(width: 7),
                                    Expanded(child: _CountTile(s.verificationInvalid, session.invalidCount, AppPalette.failure)),
                                    const SizedBox(width: 7),
                                    Expanded(child: _CountTile(s.verificationSuspended, session.suspendedCount, AppPalette.warningDark)),
                                    const SizedBox(width: 7),
                                    Expanded(child: _CountTile(s.verificationResultUnknown, session.unknownCount, c.onSurfaceVariant)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                        sliver: SliverToBoxAdapter(
                          child: _SessionMetadata(fields: [
                            _Metadata(s.historyRouterId, session.routerProfileId),
                            _Metadata(s.historySessionCreated, _date(session.createdAt)),
                            _Metadata(s.historySessionStarted, _date(session.startedAt)),
                            _Metadata(s.historySessionFinished, session.finishedAt == null ? '—' : _date(session.finishedAt!)),
                            _Metadata(s.historySessionDuration, _duration(_between(session.startedAt, session.finishedAt))),
                            _Metadata(s.historyVerifier, session.verifierId),
                          ]),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 5),
                        sliver: SliverToBoxAdapter(child: _SectionHeading(s.legacyTestResultsTitle, s.historyResultCount(visible.length, _items.length))),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                        sliver: SliverToBoxAdapter(
                          child: TextField(
                            controller: _search,
                            onChanged: (v) => setState(() => _query = v),
                            decoration: InputDecoration(
                              hintText: s.searchHistoryResults,
                              prefixIcon: const Icon(Icons.search_rounded),
                              suffixIcon: _query.isEmpty ? null : IconButton(onPressed: () { _search.clear(); setState(() => _query = ''); }, icon: const Icon(Icons.close_rounded)),
                            ),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 43,
                          child: ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            scrollDirection: Axis.horizontal,
                            children: [
                              _chip('all', s.historyAllResults),
                              const SizedBox(width: 6),
                              _chip('valid', s.verificationValid),
                              const SizedBox(width: 6),
                              _chip('invalid', s.verificationInvalid),
                              const SizedBox(width: 6),
                              _chip('suspended', s.verificationSuspended),
                              const SizedBox(width: 6),
                              _chip('unknown', s.verificationResultUnknown),
                            ],
                          ),
                        ),
                      ),
                      if (_items.isEmpty)
                        SliverFillRemaining(hasScrollBody: false, child: _EmptyHistory(icon: Icons.credit_card_off_outlined, title: s.historyNoSessionItems, subtitle: s.historyNoSessionItems))
                      else if (visible.isEmpty)
                        SliverFillRemaining(hasScrollBody: false, child: _EmptyHistory(icon: Icons.search_off_rounded, title: s.historyNoMatches, subtitle: s.searchHistoryResults))
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, i) => Padding(padding: const EdgeInsets.only(bottom: 8), child: _ApiResultCard(item: visible[i])),
                              childCount: visible.length,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}

class _SessionMetadata extends StatelessWidget {
  const _SessionMetadata({required this.fields});
  final List<_Metadata> fields;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          leading: Icon(Icons.info_outline_rounded, color: Theme.of(context).colorScheme.primary),
          title: Text(AppStrings.of(context).historySessionDetails, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          children: fields.map((f) => _DetailField(f.label, f.value)).toList(growable: false),
        ),
      );
}

class _Metadata {
  const _Metadata(this.label, this.value);
  final String label;
  final String value;
}

class _DetailField extends StatelessWidget {
  const _DetailField(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          SelectableText(value, textDirection: value.contains('-') || value.contains('_') ? TextDirection.ltr : null, style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _LegacyResultCard extends StatelessWidget {
  const _LegacyResultCard({required this.result, required this.label, required this.color, required this.duration});
  final LegacyTestResultRecord result;
  final String label;
  final Color color;
  final String duration;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final two = result.category == 'SUCCESS' && (result.subReason == 'TWO_DEVICES_SUCCESS' || result.successReason == 'TWO_DEVICES_ACTIVE_CARD');
    final icon = two ? Icons.devices_other_rounded : result.category == 'SUCCESS' ? Icons.check_circle_rounded : result.category == 'FAILURE' ? Icons.cancel_rounded : Icons.error_outline_rounded;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withAlpha(90))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withAlpha(20), borderRadius: BorderRadius.circular(11)), child: Icon(icon, color: color, size: 19)),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: SelectableText(result.maskedCode, textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontFamily: 'monospace', fontWeight: FontWeight.w900))),
                    const SizedBox(width: 8),
                    _StatusPill(label, color),
                  ],
                ),
                if (result.message.trim().isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(result.message, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant, height: 1.4)),
                ],
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(child: Text(_date(result.testedAt), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontFamily: 'monospace'))),
                    Text(duration, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ApiResultCard extends StatelessWidget {
  const _ApiResultCard({required this.item});
  final VerificationSessionItem item;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final c = Theme.of(context).colorScheme;
    final color = _itemColor(context, item.status);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withAlpha(85))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(width: 36, height: 36, decoration: BoxDecoration(color: color.withAlpha(20), borderRadius: BorderRadius.circular(11)), child: Icon(_itemIcon(item.status), color: color, size: 19)),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: SelectableText(item.maskedCode, textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontFamily: 'monospace', fontWeight: FontWeight.w900))),
                    const SizedBox(width: 8),
                    _StatusPill(_itemLabel(s, item.status), color),
                  ],
                ),
                if (item.safeMessage.trim().isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(item.safeMessage, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant, height: 1.4)),
                ],
                const SizedBox(height: 7),
                Text(_date(item.verifiedAt), style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant, fontFamily: 'monospace')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.title, this.trailing);
  final String title;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900))),
        Text(trailing, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant)),
      ],
    );
  }
}

bool _isActive(String status) => const {'queued', 'running', 'paused', 'waiting_wifi'}.contains(status);

Color _legacyColor(BuildContext context, String status) {
  final c = Theme.of(context).colorScheme;
  return switch (status) {
    'completed' => AppPalette.successDark,
    'partial' || 'indeterminate' || 'paused' || 'waiting_wifi' => AppPalette.warningDark,
    'failed' => c.error,
    'cancelled' => c.onSurfaceVariant,
    _ => c.primary,
  };
}

String _apiStatus(AppStrings s, VerificationSessionStatus status) => switch (status) {
  VerificationSessionStatus.running => s.verificationStatusRunning,
  VerificationSessionStatus.completed => s.verificationStatusCompleted,
  VerificationSessionStatus.partial => s.verificationStatusPartial,
  VerificationSessionStatus.indeterminate => s.verificationStatusIndeterminate,
  VerificationSessionStatus.failed => s.verificationStatusFailed,
};

Color _apiColor(BuildContext context, VerificationSessionStatus status) => switch (status) {
  VerificationSessionStatus.running => Theme.of(context).colorScheme.primary,
  VerificationSessionStatus.completed => AppPalette.successDark,
  VerificationSessionStatus.partial => AppPalette.warningDark,
  VerificationSessionStatus.indeterminate => AppPalette.warningDark,
  VerificationSessionStatus.failed => Theme.of(context).colorScheme.error,
};

String _itemLabel(AppStrings s, String status) => switch (status) {
  'valid' => s.verificationValid,
  'invalid' => s.verificationInvalid,
  'suspended' => s.verificationSuspended,
  _ => s.verificationResultUnknown,
};

Color _itemColor(BuildContext context, String status) => switch (status) {
  'valid' => AppPalette.successDark,
  'invalid' => AppPalette.failure,
  'suspended' => AppPalette.warningDark,
  _ => Theme.of(context).colorScheme.onSurfaceVariant,
};

IconData _itemIcon(String status) => switch (status) {
  'valid' => Icons.check_circle_outline_rounded,
  'invalid' => Icons.cancel_outlined,
  'suspended' => Icons.pause_circle_outline_rounded,
  _ => Icons.help_outline_rounded,
};

String _shortId(String id) => id.length > 8 ? id.substring(0, 8) : id;

String _date(DateTime date) {
  final d = date.toLocal();
  return d.year.toString().padLeft(4, '0') + '-' +
      d.month.toString().padLeft(2, '0') + '-' +
      d.day.toString().padLeft(2, '0') + ' ' +
      d.hour.toString().padLeft(2, '0') + ':' +
      d.minute.toString().padLeft(2, '0');
}

Duration? _between(DateTime? start, DateTime? end) {
  if (start == null) return null;
  return (end ?? DateTime.now()).difference(start);
}

String _duration(Duration? d) {
  if (d == null || d.isNegative) return '—';
  if (d.inHours > 0) return d.inHours.toString() + 'h ' + (d.inMinutes % 60).toString() + 'm';
  if (d.inMinutes > 0) return d.inMinutes.toString() + 'm ' + (d.inSeconds % 60).toString() + 's';
  return d.inSeconds.toString() + 's';
}

String _durationMs(int ms, AppStrings s) {
  if (ms <= 0) return '—';
  final seconds = ms / 1000;
  return seconds.toStringAsFixed(seconds >= 10 ? 1 : 2) + ' ' + s.legacySecondsSuffix;
}
