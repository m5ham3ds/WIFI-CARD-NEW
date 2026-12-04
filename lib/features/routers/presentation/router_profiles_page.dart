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

    final result = await showDialog<_RouterEditorResult>(
      context: context,
      builder: (_) => _RouterProfileEditorDialog(
        profile: profile,
        isFirstProfile: _profiles.isEmpty,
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
      await widget.repository.save(profile.copyWith(isActive: active));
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.routerProfilesTitle,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      strings.routersDescription,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _working ? null : () => _openEditor(),
                icon: const Icon(Icons.add_rounded),
                label: Text(strings.addRouter),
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

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(24),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.router_rounded, color: colors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${profile.protocol.databaseValue.toUpperCase()} • ${profile.host}:${profile.port}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: strings.editRouter,
                onPressed: busy ? null : onEdit,
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: strings.delete,
                onPressed: busy ? null : onDelete,
                color: colors.error,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (profile.isDefault)
                _StatusChip(
                  label: strings.defaultLabel,
                  color: AppPalette.brandSignalRed,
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
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
            ),
          ],
          const Divider(height: 22),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: busy || profile.isDefault ? null : onMakeDefault,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          profile.isDefault
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: profile.isDefault
                              ? AppPalette.brandSignalRed
                              : colors.onSurfaceVariant,
                          size: 19,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            strings.setAsDefault,
                            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Switch(
                value: profile.isActive,
                onChanged: busy ? null : onActiveChanged,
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

class _RouterEditorResult {
  const _RouterEditorResult({required this.profile, this.credentials});

  final RouterProfile profile;
  final RouterCredentials? credentials;
}

class _RouterProfileEditorDialog extends StatefulWidget {
  const _RouterProfileEditorDialog({
    required this.profile,
    required this.isFirstProfile,
  });

  final RouterProfile? profile;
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
  late final TextEditingController _usernameController;
  late final TextEditingController _passwordController;
  late final TextEditingController _tokenController;

  late RouterProtocol _protocol;
  late RouterIntegrationKind _integrationKind;
  late bool _isActive;
  late bool _isDefault;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _nameController = TextEditingController(text: profile?.name ?? '');
    _hostController = TextEditingController(text: profile?.host ?? '');
    _portController = TextEditingController(text: (profile?.port ?? 443).toString());
    _descriptionController = TextEditingController(text: profile?.description ?? '');
    _usernameController = TextEditingController();
    _passwordController = TextEditingController();
    _tokenController = TextEditingController();
    _protocol = profile?.protocol ?? RouterProtocol.https;
    _integrationKind =
        profile?.integrationKind ?? RouterIntegrationKind.manual;
    _isActive = profile?.isActive ?? true;
    _isDefault = profile?.isDefault ?? widget.isFirstProfile;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _hostController.dispose();
    _portController.dispose();
    _descriptionController.dispose();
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

  String? _validateCredentialPair(String? _) {
    final username = _usernameController.text.trim();
    final password = _passwordController.text;

    if (username.isEmpty == password.isEmpty) return null;
    return AppStrings.of(context).usernamePasswordPairRequired;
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
          );

    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    final apiToken = _tokenController.text.trim();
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

    return AlertDialog(
      title: Text(isEditing ? strings.editRouter : strings.addRouter),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<RouterProtocol>(
                        initialValue: _protocol,
                        decoration: InputDecoration(labelText: strings.routerProtocol),
                        items: [
                          DropdownMenuItem(
                            value: RouterProtocol.https,
                            child: Text(strings.httpsProtocol),
                          ),
                          DropdownMenuItem(
                            value: RouterProtocol.http,
                            child: Text(strings.httpProtocol),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;
                          final previousDefault =
                              _protocol == RouterProtocol.https ? 443 : 80;
                          final nextDefault =
                              value == RouterProtocol.https ? 443 : 80;
                          setState(() {
                            _protocol = value;
                            if (_portController.text.trim().isEmpty ||
                                _portController.text.trim() == previousDefault.toString()) {
                              _portController.text = nextDefault.toString();
                            }
                          });
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _portController,
                        decoration: InputDecoration(labelText: strings.port),
                        keyboardType: TextInputType.number,
                        validator: _validatePort,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<RouterIntegrationKind>(
                  initialValue: _integrationKind,
                  decoration: InputDecoration(labelText: strings.integrationKind),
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
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      strings.officialAdminApiNote,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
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
                const SizedBox(height: 16),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    strings.credentialsOptionalNote,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _usernameController,
                  decoration: InputDecoration(
                    labelText: strings.username,
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                  ),
                  validator: _validateCredentialPair,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordController,
                  decoration: InputDecoration(
                    labelText: strings.password,
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                  ),
                  obscureText: true,
                  validator: _validateCredentialPair,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _tokenController,
                  decoration: InputDecoration(
                    labelText: strings.apiToken,
                    prefixIcon: const Icon(Icons.key_rounded),
                  ),
                  obscureText: true,
                ),
                const SizedBox(height: 8),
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
