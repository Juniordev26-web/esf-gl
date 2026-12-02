import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/password_policy.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  Future<List<AppUser>>? _future;
  bool _loaded = false;
  String _role = 'ALL';
  String _search = '';
  String? _busyId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = _load();
    }
  }

  Future<List<AppUser>> _load() async {
    final data = await AppScope.of(context).api.get('/admin/users');
    return (data as List<dynamic>)
        .map((e) => AppUser.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  List<AppUser> _filtered(List<AppUser> users) {
    final query = _search.trim().toLowerCase();
    return users.where((user) {
      final roleMatch = _role == 'ALL' || user.role == _role;
      final queryMatch =
          query.isEmpty ||
          user.fullName.toLowerCase().contains(query) ||
          user.phone.toLowerCase().contains(query) ||
          (user.email?.toLowerCase().contains(query) ?? false);
      return roleMatch && queryMatch;
    }).toList();
  }

  Future<void> _toggle(AppUser user) async {
    setState(() => _busyId = user.id);
    try {
      await AppScope.of(context).api.patch(
        '/admin/users/${user.id}/status',
        body: {'isActive': !user.isActive},
      );
      if (mounted) {
        showSuccessSnack(
          context,
          user.isActive ? 'Compte désactivé.' : 'Compte réactivé.',
        );
        _reload();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _resetPassword(AppUser user) async {
    final confirmed = await confirmDialog(
      context,
      title: 'Réinitialiser le mot de passe',
      message:
          'Un mot de passe temporaire sera généré pour ${user.fullName}. '
          'Toutes ses sessions seront fermées.',
      confirmLabel: 'Réinitialiser',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyId = user.id);
    try {
      final data =
          await AppScope.of(context).api.post(
                '/admin/users/${user.id}/reset-password',
              )
              as Map<String, dynamic>;
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Mot de passe temporaire'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Communiquez-le à ${user.fullName} par un canal sûr. '
                'Il devra le changer après connexion.',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SelectableText(
                  '${data['tempPassword']}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Terminé'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _createUser() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const _CreateManagedUserDialog(),
    );
    if (created == true && mounted) {
      showSuccessSnack(context, 'Compte créé.');
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Comptes'),
        actions: [
          IconButton(
            tooltip: 'Ajouter un utilisateur',
            onPressed: _createUser,
            icon: const Icon(Icons.person_add_alt_1),
          ),
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<AppUser>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: snapshot.error.toString(),
              onRetry: _reload,
            );
          }

          final all = snapshot.data ?? const <AppUser>[];
          final users = _filtered(all);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: TextField(
                  onChanged: (value) => setState(() => _search = value),
                  decoration: const InputDecoration(
                    hintText: 'Rechercher un nom, téléphone, email…',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _RoleChip(
                      label: 'Tous (${all.length})',
                      selected: _role == 'ALL',
                      onTap: () => setState(() => _role = 'ALL'),
                    ),
                    _RoleChip(
                      label: 'Locataires',
                      selected: _role == 'TENANT',
                      onTap: () => setState(() => _role = 'TENANT'),
                    ),
                    _RoleChip(
                      label: 'Bailleurs',
                      selected: _role == 'LANDLORD',
                      onTap: () => setState(() => _role = 'LANDLORD'),
                    ),
                    _RoleChip(
                      label: 'Admins',
                      selected: _role == 'SUPER_ADMIN',
                      onTap: () => setState(() => _role = 'SUPER_ADMIN'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: users.isEmpty
                    ? const EmptyState(
                        icon: Icons.person_search_outlined,
                        title: 'Aucun compte trouvé',
                        message: 'Modifiez votre recherche ou le filtre de rôle.',
                      )
                    : RefreshIndicator(
                        onRefresh: () async {
                          _reload();
                          try {
                            await _future;
                          } catch (_) {}
                        },
                        child: ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: users.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, index) {
                            final user = users[index];
                            return _UserTile(
                              user: user,
                              busy: _busyId == user.id,
                              onToggle: () => _toggle(user),
                              onReset: () => _resetPassword(user),
                            );
                          },
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 6, bottom: 6),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        selectedColor: AppColors.primary.withValues(alpha: 0.14),
        backgroundColor: Colors.white,
        side: BorderSide(
          color: selected ? AppColors.primary : const Color(0xFFE1E6DF),
        ),
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? AppColors.primary : AppColors.muted,
        ),
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({
    required this.user,
    required this.busy,
    required this.onToggle,
    required this.onReset,
  });

  final AppUser user;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 21,
              backgroundColor: user.isActive
                  ? AppColors.primary.withValues(alpha: 0.1)
                  : const Color(0xFFE9ECE7),
              child: Text(
                user.initials,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: user.isActive ? AppColors.primary : AppColors.muted,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          user.fullName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      StatusPill(
                        label: roleLabel(user.role),
                        color: user.role == 'SUPER_ADMIN'
                            ? AppColors.danger
                            : user.role == 'LANDLORD'
                            ? const Color(0xFF8A5A12)
                            : AppColors.info,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${user.phone}${user.email == null ? '' : ' · ${user.email}'}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    user.isActive ? 'Compte actif' : 'Compte désactivé',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: user.isActive
                          ? AppColors.primary
                          : AppColors.danger,
                    ),
                  ),
                ],
              ),
            ),
            busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : PopupMenuButton<String>(
                    tooltip: 'Actions',
                    onSelected: (value) {
                      if (value == 'toggle') onToggle();
                      if (value == 'reset') onReset();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'toggle',
                        child: Text(
                          user.isActive ? 'Désactiver le compte' : 'Réactiver',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'reset',
                        child: Text('Réinitialiser le mot de passe'),
                      ),
                    ],
                  ),
          ],
        ),
      ),
    );
  }
}

class _CreateManagedUserDialog extends StatefulWidget {
  const _CreateManagedUserDialog();

  @override
  State<_CreateManagedUserDialog> createState() => _CreateManagedUserDialogState();
}

class _CreateManagedUserDialogState extends State<_CreateManagedUserDialog> {
  final _formKey = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _phone = TextEditingController(text: '+226');
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _role = 'LANDLORD';
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _fullName.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() { _loading = true; _error = null; });
    try {
      await AppScope.of(context).api.post('/admin/users', body: {
        'fullName': _fullName.text.trim(),
        'phone': _phone.text.trim(),
        'password': _password.text,
        'role': _role,
        if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ajouter un utilisateur'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Créez un compte bailleur ou locataire. Communiquez les identifiants par un canal sûr.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'LANDLORD', label: Text('Bailleur'), icon: Icon(Icons.home_work_outlined)),
                    ButtonSegment(value: 'TENANT', label: Text('Locataire'), icon: Icon(Icons.key_outlined)),
                    ButtonSegment(value: 'SUPER_ADMIN', label: Text('Admin'), icon: Icon(Icons.admin_panel_settings_outlined)),
                  ],
                  selected: {_role},
                  onSelectionChanged: (v) => setState(() => _role = v.first),
                  expandedInsets: EdgeInsets.zero,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _fullName,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nom complet'),
                  validator: (v) => (v == null || v.trim().length < 2) ? 'Nom requis.' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Téléphone', hintText: '+22670000000'),
                  validator: (v) => RegExp(r'^\+?[0-9]{8,15}$').hasMatch(v?.trim() ?? '') ? null : 'Numéro invalide.',
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email (facultatif)'),
                  validator: (v) {
                    final e = v?.trim() ?? '';
                    if (e.isEmpty) return null;
                    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e) ? null : 'Email invalide.';
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _password,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: 'Mot de passe initial',
                    helperText:
                        '12 caractères, une majuscule, une minuscule, un chiffre',
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    ),
                  ),
                  validator: (v) => validatePassword(v),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(fontSize: 12.5, color: AppColors.danger)),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _loading ? null : () => Navigator.of(context).pop(false), child: const Text('Annuler')),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Créer'),
        ),
      ],
    );
  }
}

