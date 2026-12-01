import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/config.dart';
import '../../core/format.dart';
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
            title: 'Application',
            child: Column(
              children: [
                const InfoRow(label: 'Version', value: '1.0.0 (MVP)'),
                InfoRow(label: 'Serveur', value: AppScope.of(context).api.baseUrl),
                const InfoRow(label: 'Devise', value: 'FCFA (XOF)'),
                const InfoRow(label: 'Pays', value: 'Burkina Faso'),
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
                  'Votre session se ferme automatiquement après une période '
                  'd’inactivité. Ne partagez jamais votre mot de passe.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                ),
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
          const SizedBox(height: 20),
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
