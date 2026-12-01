import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class AdminAuditScreen extends StatefulWidget {
  const AdminAuditScreen({super.key});

  @override
  State<AdminAuditScreen> createState() => _AdminAuditScreenState();
}

class _AdminAuditScreenState extends State<AdminAuditScreen> {
  Future<List<AuditEntry>>? _future;
  bool _loaded = false;
  String _search = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = _load();
    }
  }

  Future<List<AuditEntry>> _load() async {
    final data = await AppScope.of(context).api.get(
      '/admin/audit',
      query: {'limit': '150'},
    );
    return (data as List<dynamic>)
        .map((e) => AuditEntry.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  List<AuditEntry> _filtered(List<AuditEntry> entries) {
    final query = _search.trim().toLowerCase();
    if (query.isEmpty) return entries;
    return entries
        .where(
          (entry) =>
              entry.action.toLowerCase().contains(query) ||
              auditActionLabel(entry.action).toLowerCase().contains(query) ||
              (entry.actor?.fullName.toLowerCase().contains(query) ?? false),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Journal d’audit'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<AuditEntry>>(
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
          final entries = _filtered(snapshot.data ?? const <AuditEntry>[]);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: TextField(
                  onChanged: (value) => setState(() => _search = value),
                  decoration: const InputDecoration(
                    hintText: 'Filtrer une action ou un utilisateur…',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? const EmptyState(
                        icon: Icons.history,
                        title: 'Aucune entrée',
                        message: 'Les actions sensibles apparaîtront ici.',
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
                          itemCount: entries.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (_, index) =>
                              _AuditTile(entry: entries[index]),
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

class _AuditTile extends StatelessWidget {
  const _AuditTile({required this.entry});

  final AuditEntry entry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.verified_outlined,
                size: 18,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    auditActionLabel(entry.action),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${entry.actor?.fullName ?? 'Système'} · ${roleLabel(entry.actor?.role ?? '')}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${entry.targetType ?? '—'} ${entry.targetId == null ? '' : '· ${entry.targetId!.substring(0, entry.targetId!.length > 8 ? 8 : entry.targetId!.length)}…'}',
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              shortDate(entry.createdAt),
              style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

String auditActionLabel(String action) => switch (action) {
  'USER_REGISTERED' => 'Inscription',
  'USER_LOGIN' => 'Connexion',
  'PROPERTY_CREATED' => 'Cour créée',
  'PROPERTY_UPDATED' => 'Cour modifiée',
  'PROPERTY_DELETED' => 'Cour supprimée',
  'UNIT_CREATED' => 'Logement ajouté',
  'LEASE_CREATED' => 'Bail créé',
  'LEASE_ENDED' => 'Bail clôturé',
  'PAYMENT_DECLARED' => 'Paiement déclaré',
  'PAYMENT_CONFIRMED' => 'Paiement confirmé + reçu',
  'PAYMENT_REJECTED' => 'Paiement rejeté',
  'ISSUE_CREATED' => 'Signalement créé',
  'ISSUE_STATUS_UPDATED' => 'Statut de signalement',
  'ADMIN_USER_ENABLED' => 'Compte réactivé',
  'ADMIN_USER_DISABLED' => 'Compte désactivé',
  'ADMIN_PASSWORD_RESET' => 'Mot de passe réinitialisé',
  _ => action.replaceAll('_', ' ').toLowerCase(),
};
