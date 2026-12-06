import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/security/secure_credential_store.dart';
import '../../../core/theme/app_palette.dart';
import '../data/router_profile_repository.dart';
import '../domain/router_profile.dart';

class RouterProfilesPage extends StatefulWidget {
  const RouterProfilesPage({
    super.key,
    required this.repository,
    required this.credentialStore,
  });

  final RouterProfileRepository repository;
  final SecureCredentialStore credentialStore;

  @override
  State<RouterProfilesPage> createState() => _RouterProfilesPageState();
}

class _RouterProfilesPageState extends State<RouterProfilesPage> {
  List<RouterProfile> _profiles = const [];
  bool _loading = true;
  bool _loadFailed = false;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
    });
    try {
      final profiles = await widget.repository.getAll();
      if (!mounted) return;
      setState(() {
        _profiles = profiles;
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

  Future<void> _openEditor({RouterProfile? profile}) async {
    if (_working) return;

    RouterCredentials? initialCredentials;
    if (profile != null) {
      try {
        initialCredentials = await widget.credentialStore.readRouterCredentials(
          profile.credentialRef ?? profile.id,
        );
      } catch (_) {
        // The profile can still be edited when secure storage is unavailable.
      }
    }
    if (!mounted) return;

    final result = await showDialog<_RouterEditorResult>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        child: _RouterProfileEditorDialog(
          profile: profile,
          initialCredentials: initialCredentials,
          isFirstProfile: _profiles.isEmpty,
        ),
      ),
    );
    if (result == null || !mounted) return;

    setState(() => _working = true);
    try {
      await widget.repository.save(result.profile);

      if (result.credentials != null) {
        final credentialRef = result.profile.credentialRef ?? result.profile.id;
        try {
          await widget.credentialStore.saveRouterCredentials(
            credentialRef,
            result.credentials!,
          );
        } catch (_) {
          await _reload();
          if (!mounted) return;
          _showMessage(AppStrings.of(context).credentialsNotSaved, isError: true);
          return;
        }
      }

      await _reload();
      if (!mounted) return;
      _showMessage(AppStrings.of(context).routerSaved);
    } catch (_) {
      await _reload();
      if (!mounted) return;
      _showMessage(AppStrings.of(context).genericSaveError, isError: true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _deleteProfile(RouterProfile profile) async {
    if (_working) return;
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.delete),
        content: Text(strings.confirmDeleteRouter),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.delete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _working = true);
    try {
      await widget.repository.delete(profile.id);
      await _reload();
      if (!mounted) return;
      _showMessage(strings.routerDeleted);
    } catch (error) {
      await _reload();
      if (!mounted) return;
      if (error is RouterCredentialCleanupException) {
        _showMessage(strings.credentialsCleanupFailed, isError: true);
      } else {
        _showMessage(strings.genericDeleteError, isError: true);
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _setDefault(RouterProfile profile) async {
    if (_working || profile.isDefault) return;
    setState(() => _working = true);
    try {
      await widget.repository.save(profile.copyWith(isDefault: true));
      await _reload();
      if (!mounted) return;
      _showMessage(AppStrings.of(context).routerSaved);
    } catch (_) {
      await _reload();
      if (!mounted) return;
      _showMessage(AppStrings.of(context).genericSaveError, isError: true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _toggleActive(RouterProfile profile, bool active) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await widget.repository.save(
        profile.copyWith(
          isActive: active,
          isDefault: active ? profile.isDefault : false,
        ),
      );
      final profiles = await widget.repository.getAll();
      if (!profiles.any((item) => item.isDefault)) {
        final remainingActive =
            profiles.where((item) => item.isActive).toList(growable: false);
        if (remainingActive.isNotEmpty) {
          await widget.repository.save(
            remainingActive.first.copyWith(isDefault: true),
          );
        }
      }
      await _reload();
    } catch (_) {
      await _reload();
      if (!mounted) return;
      _showMessage(AppStrings.of(context).genericSaveError, isError: true);
    } finally {
      if (mounted) setState(() => _working = false);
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

    return Column(
      children: [
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 126),
          padding: const EdgeInsetsDirectional.fromSTEB(18, 15, 18, 15),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [
                Color(0xFF080B13),
                Color(0xFF151B2A),
                Color(0xFF1A0509),
              ],
            ),
            border: Border(
              bottom: BorderSide(color: Color(0x99FF1E27), width: 1),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0x33FF1E27),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x99FF1E27)),
                    ),
                    child: const Icon(
                      Icons.router_rounded,
                      color: Colors.white,
                      size: 27,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          strings.routerProfilesTitle,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          strings.routersDescription,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFBCC8DC),
                            fontSize: 10,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  onPressed: _working ? null : () => _openEditor(),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppPalette.brandSignalRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: Text(strings.addRouter),
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody(context)),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadFailed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, size: 38, color: colors.error),
              const SizedBox(height: 12),
              Text(strings.loadingError, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _reload,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(strings.retry),
              ),
            ],
          ),
        ),
      );
    }
    if (_profiles.isEmpty) {
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 85),
            Icon(
              Icons.router_outlined,
              size: 64,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: Text(
                strings.noRouterProfiles,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.5,
                    ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        itemCount: _profiles.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final profile = _profiles[index];
          return _RouterProfileCard(
            profile: profile,
            busy: _working,
            onEdit: () => _openEditor(profile: profile),
            onDelete: () => _deleteProfile(profile),
            onMakeDefault: () => _setDefault(profile),
            onActiveChanged: (value) => _toggleActive(profile, value),
          );
        },
      ),
    );
  }
}

class _RouterProfileCard extends StatelessWidget {
  const _RouterProfileCard({
    required this.profile,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
    required this.onMakeDefault,
    required this.onActiveChanged,
  });

  final RouterProfile profile;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onMakeDefault;
  final ValueChanged<bool> onActiveChanged;

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final endpoint =
        '${profile.protocol.databaseValue.toUpperCase()}://${profile.host}:${profile.port}';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.darkSurface : AppPalette.lightSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: profile.isDefault
              ? AppPalette.brandSignalRed
              : (isDark ? AppPalette.darkBorder : AppPalette.lightBorder),
          width: profile.isDefault ? 1.5 : 1,
        ),
        boxShadow: profile.isDefault
            ? [
                BoxShadow(
                  color: AppPalette.brandSignalRed.withAlpha(18),
                  blurRadius: 14,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      profile.createdAt.toLocal().toString().split(' ').first,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFamily: 'monospace',
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 11),
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0x1FFF1E27),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: AppPalette.brandSignalRed.withAlpha(95),
                  ),
                ),
                child: const Icon(
                  Icons.router_rounded,
                  color: AppPalette.brandSignalRed,
                  size: 24,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 5, 8, 5),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF070A10)
                  : AppPalette.lightSurfaceRaised,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: isDark ? const Color(0xFF161E2E) : AppPalette.lightBorder,
              ),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: strings.homeCopyRouterAddress,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.copy_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: endpoint));
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(content: Text(strings.homeRouterAddressCopied)),
                      );
                  },
                ),
                Expanded(
                  child: SelectableText(
                    endpoint,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurface,
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                const SizedBox(width: 7),
                const Icon(
                  Icons.language_rounded,
                  color: AppPalette.brandSignalRed,
                  size: 18,
                ),
              ],
            ),
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            alignment: WrapAlignment.end,
            children: [
              if (profile.isDefault)
                _StatusChip(
                  label: strings.routerDefaultBadge,
                  color: AppPalette.successDark,
                ),
              _StatusChip(
                label: profile.isActive ? strings.active : strings.inactive,
                color: profile.isActive
                    ? AppPalette.successDark
                    : colors.onSurfaceVariant,
              ),
              _StatusChip(
                label: profile.integrationKind == RouterIntegrationKind.officialAdminApi
                    ? strings.officialAdminApi
                    : strings.manualProfile,
                color: colors.primary,
              ),
            ],
          ),
          if (profile.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              profile.description,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
            ),
          ],
          const SizedBox(height: 12),
          Divider(height: 1, color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  strings.active,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              Switch(
                value: profile.isActive,
                onChanged: busy ? null : onActiveChanged,
              ),
              const SizedBox(width: 8),
              if (!profile.isDefault)
                TextButton.icon(
                  onPressed: busy ? null : onMakeDefault,
                  style: TextButton.styleFrom(
                    foregroundColor: AppPalette.brandSignalRed,
                    textStyle: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(Icons.star_border_rounded, size: 17),
                  label: Text(strings.setAsDefault),
                )

            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : onEdit,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF2979FF),
                    side: const BorderSide(color: Color(0x662979FF)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 16),
                  label: Text(strings.editRouter),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : onDelete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppPalette.failure,
                    side: BorderSide(color: AppPalette.failure.withAlpha(130)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(strings.delete),
                ),
              ),
            ],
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


class _RouterFormSection extends StatelessWidget {
  const _RouterFormSection({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.darkSurface : AppPalette.lightSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: colors.primary, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _RouterFormInfo extends StatelessWidget {
  const _RouterFormInfo({
    required this.icon,
    required this.text,
    this.warning = false,
  });

  final IconData icon;
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = warning ? colors.error : colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(65)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: color,
                    height: 1.5,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RouterEditorResult {
  const _RouterEditorResult({required this.profile, this.credentials});

  final RouterProfile profile;
  final RouterCredentials? credentials;
}

class _RouterProfileEditorDialog extends StatefulWidget {
  const _RouterProfileEditorDialog({
    required this.profile,
    required this.initialCredentials,
    required this.isFirstProfile,
  });

  final RouterProfile? profile;
  final RouterCredentials? initialCredentials;
  final bool isFirstProfile;

  @override
  State<_RouterProfileEditorDialog> createState() =>
      _RouterProfileEditorDialogState();
}

class _RouterProfileEditorDialogState
    extends State<_RouterProfileEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _loginPathController;
  late final TextEditingController _usernameSelectorController;
  late final TextEditingController _passwordSelectorController;
  late final TextEditingController _submitSelectorController;
  late final TextEditingController _logoutSelectorController;
  late final TextEditingController _successIndicatorController;
  late final TextEditingController _failureIndicatorController;
  late final TextEditingController _md5SaltController;
  late final TextEditingController _customJsController;
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _tokenController;

  late RouterProtocol _protocol;
  late RouterIntegrationKind _integrationKind;
  late RouterAuthType _authType;
  late String _strategyId;
  late bool _passwordEnabled;
  late bool _isActive;
  late bool _isDefault;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _nameController = TextEditingController(text: profile?.name ?? '');
    _hostController = TextEditingController(text: profile?.host ?? '192.168.1.1');
    _portController = TextEditingController(text: (profile?.port ?? 80).toString());
    _descriptionController = TextEditingController(text: profile?.description ?? '');
    _loginPathController = TextEditingController(text: profile?.loginPath ?? '/login');
    _usernameSelectorController = TextEditingController(
      text: profile?.usernameSelector ?? 'input[name=username]',
    );
    _passwordSelectorController = TextEditingController(
      text: profile?.passwordSelector ?? 'input[name=password]',
    );
    _submitSelectorController = TextEditingController(
      text: profile?.submitSelector ?? 'input[type=submit]',
    );
    _logoutSelectorController = TextEditingController(
      text: profile?.logoutSelector ?? 'a[href*=logout]',
    );
    _successIndicatorController = TextEditingController(
      text: profile?.successIndicator ?? 'logout',
    );
    _failureIndicatorController = TextEditingController(
      text: profile?.failureIndicator ?? 'error',
    );
    _md5SaltController = TextEditingController(text: profile?.md5Salt ?? '');
    _customJsController = TextEditingController(text: profile?.customJs ?? '');
    _usernameController = TextEditingController(
      text: widget.initialCredentials?.username ?? '',
    );
    _passwordController = TextEditingController();
    _tokenController = TextEditingController();
    _protocol = profile?.protocol ?? RouterProtocol.http;
    _integrationKind =
        profile?.integrationKind ?? RouterIntegrationKind.manual;
    _authType = profile?.authType ?? RouterAuthType.form;
    _strategyId = profile?.strategyId ?? 'generic';
    _passwordEnabled = profile?.passwordEnabled ?? false;
    _isActive = profile?.isActive ?? true;
    _isDefault = profile?.isDefault ?? widget.isFirstProfile;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _descriptionController.dispose();
    _loginPathController.dispose();
    _usernameSelectorController.dispose();
    _passwordSelectorController.dispose();
    _submitSelectorController.dispose();
    _logoutSelectorController.dispose();
    _successIndicatorController.dispose();
    _failureIndicatorController.dispose();
    _md5SaltController.dispose();
    _customJsController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    return value == null || value.trim().isEmpty
        ? AppStrings.of(context).routerNameRequired
        : null;
  }

  String? _validateHost(String? value) {
    final strings = AppStrings.of(context);
    final host = value?.trim() ?? '';
    if (host.isEmpty) return strings.routerHostRequired;

    final uri = Uri.tryParse('${_protocol.databaseValue}://$host');
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.hasFragment) {
      return strings.routerHostInvalid;
    }
    return null;
  }

  String? _validatePort(String? value) {
    final port = int.tryParse(value ?? '');
    if (port == null || port < 1 || port > 65535) {
      return AppStrings.of(context).routerPortInvalid;
    }
    return null;
  }


  void _submit() {
    if (!_formKey.currentState!.validate()) return;

    final profile = widget.profile == null
        ? RouterProfile.create(
            name: _nameController.text,
            host: _hostController.text,
            protocol: _protocol,
            port: int.parse(_portController.text),
            description: _descriptionController.text,
            integrationKind: _integrationKind,
            isActive: _isActive,
            isDefault: _isDefault,
            strategyId: _strategyId,
            loginPath: _loginPathController.text,
            usernameSelector: _usernameSelectorController.text,
            passwordSelector: _passwordSelectorController.text,
            submitSelector: _submitSelectorController.text,
            logoutSelector: _logoutSelectorController.text,
            successIndicator: _successIndicatorController.text,
            failureIndicator: _failureIndicatorController.text,
            authType: _authType,
            passwordEnabled: _passwordEnabled,
            md5Salt: _md5SaltController.text,
            customJs: _customJsController.text,
          )
        : widget.profile!.copyWith(
            name: _nameController.text.trim(),
            host: _hostController.text.trim(),
            protocol: _protocol,
            port: int.parse(_portController.text),
            description: _descriptionController.text.trim(),
            integrationKind: _integrationKind,
            isActive: _isActive,
            isDefault: _isDefault,
            strategyId: _strategyId,
            loginPath: _loginPathController.text,
            usernameSelector: _usernameSelectorController.text,
            passwordSelector: _passwordSelectorController.text,
            submitSelector: _submitSelectorController.text,
            logoutSelector: _logoutSelectorController.text,
            successIndicator: _successIndicatorController.text,
            failureIndicator: _failureIndicatorController.text,
            authType: _authType,
            passwordEnabled: _passwordEnabled,
            md5Salt: _md5SaltController.text,
            customJs: _customJsController.text,
          );

    final username = _usernameController.text.trim();
    final password = _passwordController.text.isNotEmpty
        ? _passwordController.text
        : (widget.initialCredentials?.password ?? '');
    final apiToken = _tokenController.text.isNotEmpty
        ? _tokenController.text.trim()
        : (widget.initialCredentials?.apiToken ?? '');
    final hasCredentials =
        username.isNotEmpty || password.isNotEmpty || apiToken.isNotEmpty;

    final credentials = hasCredentials
        ? RouterCredentials(
            username: username,
            password: password,
            apiToken: apiToken.isEmpty ? null : apiToken,
          )
        : null;

    Navigator.of(context).pop(
      _RouterEditorResult(
        profile: profile,
        credentials: credentials,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final isEditing = widget.profile != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        toolbarHeight: 74,
        backgroundColor: AppPalette.darkSurface,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: strings.cancel,
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isEditing ? strings.editRouter : strings.addRouter,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              strings.routerProfilesTitle,
              style: const TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _RouterFormSection(
              title: strings.routerConnectionSection,
              icon: Icons.router_rounded,
              child: Column(
                children: [
                  TextFormField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: strings.routerName,
                      prefixIcon: const Icon(Icons.label_outline_rounded),
                    ),
                    textInputAction: TextInputAction.next,
                    validator: _validateName,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _hostController,
                    decoration: InputDecoration(
                      labelText: strings.routerHost,
                      prefixIcon: const Icon(Icons.language_rounded),
                      hintText: '192.168.1.1',
                    ),
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.next,
                    validator: _validateHost,
                  ),
                  const SizedBox(height: 13),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(
                      strings.routerProtocol,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text('HTTPS')),
                          selected: _protocol == RouterProtocol.https,
                          onSelected: (_) => setState(() {
                            final previousDefault =
                                _protocol == RouterProtocol.https ? 443 : 80;
                            _protocol = RouterProtocol.https;
                            if (_portController.text.trim().isEmpty ||
                                _portController.text.trim() == previousDefault.toString()) {
                              _portController.text = '443';
                            }
                          }),
                          selectedColor: AppPalette.brandSignalRed.withAlpha(28),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: ChoiceChip(
                          label: const Center(child: Text('HTTP')),
                          selected: _protocol == RouterProtocol.http,
                          onSelected: (_) => setState(() {
                            final previousDefault =
                                _protocol == RouterProtocol.https ? 443 : 80;
                            _protocol = RouterProtocol.http;
                            if (_portController.text.trim().isEmpty ||
                                _portController.text.trim() == previousDefault.toString()) {
                              _portController.text = '80';
                            }
                          }),
                          selectedColor: AppPalette.brandSignalRed.withAlpha(28),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _portController,
                    decoration: InputDecoration(
                      labelText: strings.port,
                      prefixIcon: const Icon(Icons.numbers_rounded),
                    ),
                    keyboardType: TextInputType.number,
                    validator: _validatePort,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _descriptionController,
                    decoration: InputDecoration(
                      labelText: strings.description,
                      prefixIcon: const Icon(Icons.notes_rounded),
                    ),
                    maxLines: 2,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _loginPathController,
                    decoration: InputDecoration(
                      labelText: strings.routerLoginPath,
                      prefixIcon: const Icon(Icons.route_outlined),
                    ),
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _strategyId,
                    decoration: InputDecoration(
                      labelText: strings.routerStrategy,
                      prefixIcon: const Icon(Icons.account_tree_outlined),
                    ),
                    items: [
                      DropdownMenuItem(value: 'generic', child: Text('Generic')),
                      DropdownMenuItem(value: 'motasem', child: Text('Motasem')),
                      DropdownMenuItem(value: 'bello', child: Text('Bello')),
                      DropdownMenuItem(value: 'abasha', child: Text('Al Basha')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _strategyId = value);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 13),
            const SizedBox(height: 13),
            _RouterFormSection(
              title: strings.routerPortalFieldsSection,
              icon: Icons.code_rounded,
              child: Column(
                children: [
                  TextFormField(
                    controller: _usernameSelectorController,
                    decoration: InputDecoration(labelText: strings.routerUsernameSelector),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _passwordSelectorController,
                    decoration: InputDecoration(labelText: strings.routerPasswordSelector),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _submitSelectorController,
                    decoration: InputDecoration(labelText: strings.routerSubmitSelector),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _logoutSelectorController,
                    decoration: InputDecoration(labelText: strings.routerLogoutSelector),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 13),
            _RouterFormSection(
              title: strings.routerStatusIndicatorsSection,
              icon: Icons.rule_folder_outlined,
              child: Column(
                children: [
                  TextFormField(
                    controller: _successIndicatorController,
                    decoration: InputDecoration(labelText: strings.routerSuccessIndicator),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _failureIndicatorController,
                    decoration: InputDecoration(labelText: strings.routerFailureIndicator),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 13),
            _RouterFormSection(
              title: strings.routerFixedDataSection,
              icon: Icons.tune_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _RouterFormInfo(
                    icon: Icons.info_outline_rounded,
                    text: strings.routerFixedDataDescription,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _usernameController,
                    decoration: InputDecoration(
                      labelText: strings.routerFixedUsername,
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.routerPasswordEnabled),
                    value: _passwordEnabled,
                    onChanged: (value) => setState(() => _passwordEnabled = value),
                  ),
                  const Divider(height: 18),
                  Text(
                    strings.routerManagementSection,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<RouterIntegrationKind>(
                    initialValue: _integrationKind,
                    decoration: InputDecoration(
                      labelText: strings.integrationKind,
                      prefixIcon: const Icon(Icons.hub_outlined),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: RouterIntegrationKind.manual,
                        child: Text(strings.manualProfile),
                      ),
                      DropdownMenuItem(
                        value: RouterIntegrationKind.officialAdminApi,
                        child: Text(strings.officialAdminApi),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _integrationKind = value);
                    },
                  ),
                  if (_integrationKind == RouterIntegrationKind.officialAdminApi) ...[
                    const SizedBox(height: 10),
                    _RouterFormInfo(
                      icon: Icons.verified_user_outlined,
                      text: strings.officialAdminApiNote,
                    ),
                  ],
                  const Divider(height: 18),
                  Text(
                    strings.routerSecretCredentialsSection,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<RouterAuthType>(
                    initialValue: _authType,
                    decoration: InputDecoration(
                      labelText: strings.routerAuthType,
                      prefixIcon: const Icon(Icons.security_rounded),
                    ),
                    items: const [
                      DropdownMenuItem(value: RouterAuthType.form, child: Text('FORM')),
                      DropdownMenuItem(value: RouterAuthType.basic, child: Text('BASIC')),
                      DropdownMenuItem(value: RouterAuthType.mikrotikApi, child: Text('MIKROTIK_API')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _authType = value);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _passwordController,
                    decoration: InputDecoration(
                      labelText: strings.password,
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                    ),
                    obscureText: true,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _tokenController,
                    decoration: InputDecoration(
                      labelText: strings.apiToken,
                      prefixIcon: const Icon(Icons.key_rounded),
                    ),
                    obscureText: true,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _md5SaltController,
                    decoration: InputDecoration(
                      labelText: strings.routerMd5Salt,
                      prefixIcon: const Icon(Icons.key_outlined),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _customJsController,
                    minLines: 2,
                    maxLines: 5,
                    decoration: InputDecoration(
                      labelText: strings.routerCustomJs,
                      alignLabelWithHint: true,
                      prefixIcon: const Icon(Icons.javascript_rounded),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _RouterFormInfo(
                    icon: Icons.info_outline_rounded,
                    text: strings.routerCustomJsNote,
                  ),
                  const Divider(height: 18),
                  Text(
                    strings.routerProfileStateSection,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.active),
                    value: _isActive,
                    onChanged: (value) => setState(() => _isActive = value),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(strings.setAsDefault),
                    value: _isDefault,
                    onChanged: (value) => setState(() => _isDefault = value ?? false),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: AppPalette.darkSurface,
            border: const Border(
              top: BorderSide(color: AppPalette.darkBorder),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppPalette.brandSignalRed,
                    side: BorderSide(
                      color: AppPalette.brandSignalRed.withAlpha(150),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  child: Text(strings.cancel),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppPalette.brandSignalRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  icon: const Icon(Icons.save_rounded, size: 17),
                  label: Text(strings.save),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
