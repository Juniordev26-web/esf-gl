import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app_scope.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/password_policy.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    final confirmed = await confirmDialog(
      context,
      title: 'Se déconnecter',
      message: 'Voulez-vous fermer votre session sur cet appareil ?',
      confirmLabel: 'Se déconnecter',
      destructive: true,
    );
    if (!confirmed) return;
    if (!context.mounted) return;
    await AppScope.of(context).auth.logout();
  }

  Future<void> _changePassword(BuildContext context) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => const _ChangePasswordDialog(),
    );
    if (changed == true && context.mounted) {
      showSuccessSnack(context, 'Mot de passe modifié.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user;
    if (user == null) return const SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(title: const Text('Mon profil')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: AppColors.primary,
                    child: Text(
                      user.initials,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.fullName,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 5),
                        StatusPill(
                          label: roleLabel(user.role),
                          color: AppColors.primary,
                          icon: Icons.verified_user_outlined,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SectionCard(
            title: 'Coordonnées',
            child: Column(
              children: [
                InfoRow(label: 'Téléphone', value: user.phone),
                InfoRow(label: 'Email', value: user.email ?? 'Non renseigné'),
                InfoRow(label: 'Identifiant', value: user.id),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SectionCard(
            title: 'Sécurité',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Ne partagez jamais votre mot de passe. Les jetons de session '
                  'sont conservés dans le coffre chiffré de l’appareil.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => _changePassword(context),
                  icon: const Icon(Icons.password_outlined),
                  label: const Text('Changer le mot de passe'),
                ),
                if (user.isSuperAdmin) ...[
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 14),
                  const _TwoFactorPanel(),
                ],
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: () => _logout(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: BorderSide(
                      color: AppColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  icon: const Icon(Icons.logout),
                  label: const Text('Se déconnecter'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (user.isSuperAdmin) ...[
            SectionCard(
              title: 'Application',
              child: Column(
                children: [
                  const InfoRow(label: 'Version', value: '1.1.5 (MVP)'),
                  InfoRow(
                    label: 'Serveur',
                    value: AppScope.of(context).api.baseUrl,
                  ),
                  const InfoRow(label: 'Devise', value: 'FCFA (XOF)'),
                  const InfoRow(label: 'Pays', value: 'Burkina Faso'),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
          const Text(
            '${AppConfig.appName} — ${AppConfig.appTagline}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_current.text.isEmpty) {
      setState(() => _error = 'Saisissez votre mot de passe actuel.');
      return;
    }
    final policyError = validatePassword(_next.text);
    if (policyError != null) {
      setState(() => _error = policyError);
      return;
    }
    if (_next.text != _confirm.text) {
      setState(() => _error = 'Les deux mots de passe ne correspondent pas.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.of(context).auth.changePassword(
        _current.text,
        _next.text,
      );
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
      title: const Text('Changer le mot de passe'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _current,
                obscureText: _obscure,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Mot de passe actuel',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _next,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Nouveau mot de passe',
                  helperText:
                      '12 caractères, une majuscule, une minuscule, un chiffre',
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _confirm,
                obscureText: _obscure,
                decoration: const InputDecoration(
                  labelText: 'Confirmer le nouveau mot de passe',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Les autres appareils seront déconnectés. Celui-ci reste '
                'connecté avec une nouvelle session.',
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _submit,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _TwoFactorPanel extends StatefulWidget {
  const _TwoFactorPanel();

  @override
  State<_TwoFactorPanel> createState() => _TwoFactorPanelState();
}

class _TwoFactorPanelState extends State<_TwoFactorPanel> {
  TwoFactorStatus? _status;
  bool _loading = true;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_status == null) _load();
  }

  Future<void> _load() async {
    try {
      final status = await AppScope.of(context).api.twoFactorStatus();
      if (mounted) {
        setState(() {
          _status = status;
          _loading = false;
          _error = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _enable() async {
    try {
      final setup = await AppScope.of(context).api.setupTwoFactor();
      if (!mounted) return;
      final enabled = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _EnableTwoFactorDialog(setup: setup),
      );
      if (enabled == true && mounted) {
        showSuccessSnack(context, 'Double authentification activée.');
        await _load();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _disable() async {
    final disabled = await showDialog<bool>(
      context: context,
      builder: (_) => const _DisableTwoFactorDialog(),
    );
    if (disabled == true && mounted) {
      showSuccessSnack(context, 'Double authentification désactivée.');
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _error!,
            style: const TextStyle(fontSize: 12, color: AppColors.danger),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _load, child: const Text('Réessayer')),
        ],
      );
    }

    final enabled = _status?.enabled ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              enabled ? Icons.lock_rounded : Icons.lock_open_rounded,
              size: 18,
              color: enabled ? AppColors.primary : AppColors.muted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                enabled
                    ? 'Double authentification activée'
                    : 'Double authentification désactivée',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: enabled ? AppColors.primary : AppColors.ink,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          enabled
              ? 'Un code à 6 chiffres est demandé à chaque connexion.'
              : 'Protégez le compte super administrateur avec une application '
                    'd’authentification (Google Authenticator, Authy…).',
          style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: enabled ? _disable : _enable,
          icon: Icon(enabled ? Icons.lock_open : Icons.security),
          label: Text(
            enabled ? 'Désactiver la 2FA' : 'Activer la 2FA',
          ),
        ),
      ],
    );
  }
}

class _EnableTwoFactorDialog extends StatefulWidget {
  const _EnableTwoFactorDialog({required this.setup});

  final TwoFactorSetup setup;

  @override
  State<_EnableTwoFactorDialog> createState() =>
      _EnableTwoFactorDialogState();
}

class _EnableTwoFactorDialogState extends State<_EnableTwoFactorDialog> {
  final _code = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _enable() async {
    final code = _code.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      setState(() => _error = 'Entrez les 6 chiffres du code.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.enableTwoFactor(code);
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
      title: const Text('Activer la double authentification'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                '1. Scannez ce QR code avec Google Authenticator, Authy ou '
                'une application compatible TOTP.',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE1E6DF)),
                  ),
                  child: QrImageView(
                    data: widget.setup.otpauthUrl,
                    version: QrVersions.auto,
                    size: 190,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Impossible de scanner ? Saisissez cette clé dans '
                'l’application :',
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
              const SizedBox(height: 4),
              SelectableText(
                widget.setup.secret,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                '2. Saisissez le code à 6 chiffres affiché par l’application.',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  labelText: 'Code à 6 chiffres',
                  counterText: '',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.danger,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _loading ? null : _enable,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Activer'),
        ),
      ],
    );
  }
}

class _DisableTwoFactorDialog extends StatefulWidget {
  const _DisableTwoFactorDialog();

  @override
  State<_DisableTwoFactorDialog> createState() =>
      _DisableTwoFactorDialogState();
}

class _DisableTwoFactorDialogState extends State<_DisableTwoFactorDialog> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _disable() async {
    final code = _code.text.trim();
    if (_password.text.isEmpty) {
      setState(() => _error = 'Saisissez votre mot de passe.');
      return;
    }
    if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      setState(() => _error = 'Entrez les 6 chiffres du code.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.disableTwoFactor(
        _password.text,
        code,
      );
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
      title: const Text('Désactiver la 2FA'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Confirmez avec votre mot de passe et le code actuel de '
              'l’application d’authentification.',
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Mot de passe',
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'Code à 6 chiffres',
                counterText: '',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _loading ? null : () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: _loading ? null : _disable,
          child: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Désactiver'),
        ),
      ],
    );
  }
}
