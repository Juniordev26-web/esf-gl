import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class TenantHomeScreen extends StatefulWidget {
  const TenantHomeScreen({super.key, required this.onNavigate});

  final ValueChanged<int> onNavigate;

  @override
  State<TenantHomeScreen> createState() => _TenantHomeScreenState();
}

class _TenantHomeScreenState extends State<TenantHomeScreen> {
  Future<_HomeData>? _future;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = _load();
    }
  }

  Future<_HomeData> _load() async {
    final api = AppScope.of(context).api;

    Lease? lease;
    try {
      final data = await api.get('/leases/active');
      if (data is Map<String, dynamic>) lease = Lease.fromJson(data);
    } on ApiException catch (error) {
      if (error.statusCode != 400) rethrow;
    }

    final summaryRaw = await api.get('/payments/summary');
    final paymentsRaw = await api.get('/payments/mine');

    return _HomeData(
      lease: lease,
      summary: PaymentSummary.fromJson(summaryRaw as Map<String, dynamic>),
      payments: (paymentsRaw as List<dynamic>)
          .map((e) => Payment.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    try {
      await _future;
    } catch (_) {
      // L'erreur est affichée par le FutureBuilder.
    }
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
      body: FutureBuilder<_HomeData>(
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
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                if (data.lease == null)
                  _NoLeaseCard()
                else
                  _LeaseBanner(lease: data.lease!),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: StatTile(
                        label: 'En attente',
                        value: '${data.summary.pendingCount}',
                        icon: Icons.hourglass_top_rounded,
                        color: const Color(0xFFB7791F),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatTile(
                        label: 'Validés',
                        value: '${data.summary.confirmedCount}',
                        icon: Icons.check_circle_outline,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StatTile(
                        label: 'Total payé',
                        value: money(data.summary.confirmedAmount)
                            .replaceAll(' FCFA', ''),
                        icon: Icons.savings_outlined,
                        color: AppColors.info,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Actions rapides',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.payments_outlined,
                        title: 'Déclarer un paiement',
                        subtitle: 'Loyer du mois',
                        onTap: () => widget.onNavigate(1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickAction(
                        icon: Icons.report_problem_outlined,
                        title: 'Signaler un problème',
                        subtitle: 'Cour, logement',
                        color: const Color(0xFFB7791F),
                        onTap: () => widget.onNavigate(2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Derniers paiements',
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
                if (data.payments.isEmpty)
                  const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Aucun paiement déclaré',
                    message:
                        'Déclarez votre premier paiement depuis l’onglet Paiements.',
                  )
                else
                  for (final payment in data.payments.take(3)) ...[
                    _RecentPaymentTile(payment: payment),
                    const SizedBox(height: 10),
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

class _HomeData {
  const _HomeData({
    required this.lease,
    required this.summary,
    required this.payments,
  });

  final Lease? lease;
  final PaymentSummary summary;
  final List<Payment> payments;
}

class _LeaseBanner extends StatelessWidget {
  const _LeaseBanner({required this.lease});

  final Lease lease;

  @override
  Widget build(BuildContext context) {
    return Container(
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
          Row(
            children: [
              const Icon(Icons.home_work_outlined, color: Colors.white, size: 18),
              const SizedBox(width: 7),
              Text(
                'Mon logement',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            lease.propertyName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${lease.unitLabel}${lease.city.isEmpty ? '' : ' · ${lease.city}'}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.82),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Loyer mensuel',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    money(lease.monthlyRent),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Bail depuis ${shortDate(lease.startDate)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NoLeaseCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6E5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF4DFB4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.info_outline,
                color: Color(0xFFB7791F),
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'Aucun logement rattaché',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF8A5A12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Demandez à votre bailleur de créer votre bail avec votre numéro '
            'de téléphone. Il pourra ensuite valider vos paiements.',
            style: TextStyle(fontSize: 12.5, color: Color(0xFF8A5A12)),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Rattacher mon logement'),
                  content: const Text(
                    '1. Votre bailleur crée la cour et le logement dans son espace.\n\n'
                    '2. Il vous rattache avec votre numéro de téléphone.\n\n'
                    '3. Votre logement et votre loyer apparaissent ici.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Compris'),
                    ),
                  ],
                ),
              );
            },
            icon: const Icon(Icons.help_outline, size: 18),
            label: const Text('Comment faire ?'),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentPaymentTile extends StatelessWidget {
  const _RecentPaymentTile({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: paymentStatusColor(
                  payment.status,
                ).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                payment.isValidated
                    ? Icons.check_circle_outline
                    : Icons.receipt_long_outlined,
                color: paymentStatusColor(payment.status),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    periodLabel(payment.periodMonth, payment.periodYear),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    '${money(payment.amount)} · ${methodLabel(payment.method)}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            paymentStatusPill(payment.status),
          ],
        ),
      ),
    );
  }
}
