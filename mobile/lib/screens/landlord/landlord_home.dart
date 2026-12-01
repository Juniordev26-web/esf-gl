import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class LandlordHomeScreen extends StatefulWidget {
  const LandlordHomeScreen({super.key, required this.onNavigate});

  final ValueChanged<int> onNavigate;

  @override
  State<LandlordHomeScreen> createState() => _LandlordHomeScreenState();
}

class _LandlordHomeScreenState extends State<LandlordHomeScreen> {
  Future<_LandlordData>? _future;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = _load();
    }
  }

  Future<_LandlordData> _load() async {
    final api = AppScope.of(context).api;
    final results = await Future.wait([
      api.get('/payments/summary'),
      api.get('/properties'),
      api.get('/issues'),
      api.get('/payments'),
    ]);

    final properties = (results[1] as List<dynamic>)
        .map((e) => PropertyInfo.fromJson(e as Map<String, dynamic>))
        .toList();
    final issues = (results[2] as List<dynamic>)
        .map((e) => Issue.fromJson(e as Map<String, dynamic>))
        .toList();
    final payments = (results[3] as List<dynamic>)
        .map((e) => Payment.fromJson(e as Map<String, dynamic>))
        .toList();

    return _LandlordData(
      summary: PaymentSummary.fromJson(results[0] as Map<String, dynamic>),
      properties: properties,
      issues: issues,
      pendingPayments: payments.where((p) => p.isPending).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).auth.user;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Bonjour, ${_firstName(user?.fullName)}'),
            Text(
              longDate(DateTime.now()),
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.muted,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: CircleAvatar(
              radius: 19,
              backgroundColor: AppColors.primary.withValues(alpha: 0.12),
              child: Text(
                user?.initials ?? '?',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
      ),
      body: FutureBuilder<_LandlordData>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LoadingView();
          }
          if (snapshot.hasError) {
            return ErrorView(
              message: snapshot.error.toString(),
              onRetry: () => setState(() => _future = _load()),
            );
          }
          final data = snapshot.data!;
          final openIssues = data.issues.where((i) => i.isOpen).length;
          final tenants = data.properties
              .expand((p) => p.units)
              .where((u) => u.activeLease != null)
              .length;

          return RefreshIndicator(
            onRefresh: () async {
              setState(() => _future = _load());
              try {
                await _future;
              } catch (_) {}
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppColors.primary, AppColors.primaryDark],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Loyers confirmés',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        money(data.summary.confirmedAmount),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          _BannerStat(
                            label: 'En attente',
                            value: '${data.summary.pendingCount}',
                          ),
                          const SizedBox(width: 10),
                          _BannerStat(
                            label: 'Validés',
                            value: '${data.summary.confirmedCount}',
                          ),
                          const SizedBox(width: 10),
                          _BannerStat(
                            label: 'Rejetés',
                            value: '${data.summary.rejectedCount}',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: StatTile(
                        label: 'Cours',
                        value: '${data.properties.length}',
                        icon: Icons.apartment_outlined,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatTile(
                        label: 'Locataires',
                        value: '$tenants',
                        icon: Icons.people_alt_outlined,
                        color: AppColors.info,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatTile(
                        label: 'Signalements',
                        value: '$openIssues',
                        icon: Icons.handyman_outlined,
                        color: const Color(0xFFB7791F),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text(
                  'Actions rapides',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                _ActionTile(
                  icon: Icons.fact_check_outlined,
                  title: 'Valider les paiements',
                  subtitle:
                      '${data.pendingPayments.length} déclaration(s) en attente',
                  onTap: () => widget.onNavigate(1),
                ),
                const SizedBox(height: 8),
                _ActionTile(
                  icon: Icons.home_work_outlined,
                  title: 'Gérer mes cours et logements',
                  subtitle: 'Créer, rattacher un locataire, clôturer un bail',
                  color: AppColors.info,
                  onTap: () => widget.onNavigate(2),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'À valider',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    TextButton(
                      onPressed: () => widget.onNavigate(1),
                      child: const Text('Tout voir'),
                    ),
                  ],
                ),
                if (data.pendingPayments.isEmpty)
                  const EmptyState(
                    icon: Icons.task_alt,
                    title: 'Aucun paiement en attente',
                    message: 'Les déclarations de vos locataires apparaîtront ici.',
                  )
                else
                  for (final payment in data.pendingPayments.take(3)) ...[
                    _PendingTile(
                      payment: payment,
                      onTap: () => widget.onNavigate(1),
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }

  static String _firstName(String? fullName) {
    if (fullName == null || fullName.trim().isEmpty) return '';
    return fullName.trim().split(RegExp(r'\s+')).first;
  }
}

class _LandlordData {
  const _LandlordData({
    required this.summary,
    required this.properties,
    required this.issues,
    required this.pendingPayments,
  });

  final PaymentSummary summary;
  final List<PropertyInfo> properties;
  final List<Issue> issues;
  final List<Payment> pendingPayments;
}

class _BannerStat extends StatelessWidget {
  const _BannerStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 10.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color = AppColors.primary,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE7EBE5)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({required this.payment, required this.onTap});

  final Payment payment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFB7791F).withValues(alpha: 0.12),
          child: const Icon(
            Icons.hourglass_top,
            color: Color(0xFFB7791F),
            size: 20,
          ),
        ),
        title: Text(
          payment.tenantName,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          '${payment.unitLabel} · ${periodLabel(payment.periodMonth, payment.periodYear)}',
          style: const TextStyle(fontSize: 11.5),
        ),
        trailing: Text(
          money(payment.amount).replaceAll(' FCFA', ''),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
