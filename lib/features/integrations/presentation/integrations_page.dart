import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../routers/domain/router_profile.dart';
import '../application/integration_service.dart';

class IntegrationsPage extends StatefulWidget {
  const IntegrationsPage({
    super.key,
    required this.routerRepository,
    required this.integrationService,
  });

  final RouterProfileRepository routerRepository;
  final IntegrationService integrationService;

  @override
  State<IntegrationsPage> createState() => _IntegrationsPageState();
}

class _IntegrationsPageState extends State<IntegrationsPage> {
  List<RouterProfile> _profiles = const [];
  final Map<String, IntegrationCheckResult> _results = {};
  bool _loading = true;
  bool _loadFailed = false;
  String? _workingProfileId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final profiles = await widget.routerRepository.getAll();
      if (!mounted) return;
      setState(() {
        _profiles = profiles
            .where((p) =>
                p.integrationKind == RouterIntegrationKind.officialAdminApi)
            .toList(growable: false);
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

  Future<void> _check(RouterProfile profile) async {
    if (_workingProfileId != null) return;
    setState(() => _workingProfileId = profile.id);
    final result =
        await widget.integrationService.checkAdministrativeAccess(profile.id);
    if (!mounted) return;
    setState(() {
      _results[profile.id] = result;
      _workingProfileId = null;
    });
  }

  String _statusLabel(AppStrings s, IntegrationStatus status) => switch (status) {
        IntegrationStatus.connected => s.integrationConnected,
        IntegrationStatus.accessDenied => s.integrationAccessDenied,
        IntegrationStatus.unavailable => s.integrationUnavailable,
        IntegrationStatus.connectorMissing => s.integrationAdapterMissing,
        IntegrationStatus.credentialsMissing => s.integrationCredentialsMissing,
        IntegrationStatus.insecureTransport => s.integrationInsecureTransport,
        IntegrationStatus.profileMissing => s.integrationProfileMissing,
        IntegrationStatus.profileInactive => s.integrationProfileInactive,
        IntegrationStatus.notOfficialApi => s.integrationNotOfficial,
      };

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final connectors = widget.integrationService.connectors;

    return Scaffold(
      appBar: AppBar(title: Text(s.integrationsTitle)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.verified_user_outlined, color: colors.primary),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.integrationSafetyTitle,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.integrationSafetyDescription,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.5,
                          ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.integrationAdapterCount(connectors.length),
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              s.integrationProfilesTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_loadFailed)
              _IntegrationMessage(
                icon: Icons.error_outline_rounded,
                text: s.integrationProfilesLoadFailed,
                actionLabel: s.retry,
                onAction: _load,
              )
            else if (_profiles.isEmpty)
              _IntegrationMessage(
                icon: Icons.link_off_rounded,
                text: s.integrationNoProfiles,
              )
            else
              ..._profiles.map((profile) {
                final connector =
                    widget.integrationService.connectorFor(profile);
                final result = _results[profile.id];
                final isWorking = _workingProfileId == profile.id;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          !profile.isActive
                              ? s.integrationProfileInactive
                              : (connector == null
                                  ? s.integrationAdapterMissing
                                  : connector.displayName),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                        ),
                        if (result != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _statusLabel(s, result.status),
                            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                  color: result.succeeded
                                      ? colors.primary
                                      : colors.error,
                                ),
                          ),
                          Text(
                            s.integrationCheckedAt +
                                ': ' +
                                result.checkedAt.toLocal().toString(),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                        if (connector != null && profile.isActive) ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: FilledButton.icon(
                              onPressed:
                                  isWorking ? null : () => _check(profile),
                              icon: isWorking
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.verified_user_outlined),
                              label: Text(s.integrationCheckAccess),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _IntegrationMessage extends StatelessWidget {
  const _IntegrationMessage({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, size: 32),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 10),
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
