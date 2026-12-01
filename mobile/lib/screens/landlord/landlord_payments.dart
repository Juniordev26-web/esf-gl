import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/receipt_download.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class LandlordPaymentsScreen extends StatefulWidget {
  const LandlordPaymentsScreen({super.key});

  @override
  State<LandlordPaymentsScreen> createState() => _LandlordPaymentsScreenState();
}

class _LandlordPaymentsScreenState extends State<LandlordPaymentsScreen> {
  Future<List<Payment>>? _future;
  bool _loaded = false;
  String _filter = 'PENDING';
  String? _busyId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = _load();
    }
  }

  Future<List<Payment>> _load() async {
    final data = await AppScope.of(context).api.get('/payments');
    return (data as List<dynamic>)
        .map((e) => Payment.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _validate(Payment payment) async {
    final api = AppScope.of(context).api;
    setState(() => _busyId = payment.id);

    try {
      final data =
          await api.post('/payments/${payment.id}/confirmation-otp')
              as Map<String, dynamic>;
      if (!mounted) return;

      setState(() => _busyId = null);
      final code = await showDialog<String>(
        context: context,
        builder: (_) => OtpDialog(
          devCode: data['devCode'] as String?,
          amount: payment.amount,
          tenantName: payment.tenantName,
        ),
      );

      if (code == null || !mounted) return;
      setState(() => _busyId = payment.id);

      await api.post(
        '/payments/${payment.id}/confirm',
        body: {'otp': code},
      );

      if (mounted) {
        showSuccessSnack(
          context,
          'Paiement validé. Le reçu a été généré automatiquement.',
        );
        _reload();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _reject(Payment payment) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const RejectPaymentDialog(),
    );
    if (reason == null || !mounted) return;

    setState(() => _busyId = payment.id);
    try {
      await AppScope.of(context).api.post(
        '/payments/${payment.id}/reject',
        body: {'reason': reason},
      );
      if (mounted) {
        showSuccessSnack(context, 'Paiement rejeté. Le locataire est notifié.');
        _reload();
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  List<Payment> _filtered(List<Payment> payments) => switch (_filter) {
    'PENDING' => payments.where((p) => p.isPending).toList(),
    'VALIDATED' => payments.where((p) => p.isValidated).toList(),
    'REJECTED' => payments.where((p) => p.status == 'REJECTED').toList(),
    _ => payments,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Paiements reçus'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: FutureBuilder<List<Payment>>(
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
          final all = snapshot.data ?? const <Payment>[];
          final payments = _filtered(all);

          return Column(
            children: [
              SizedBox(
                height: 54,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _Filter(
                      label: 'À valider',
                      selected: _filter == 'PENDING',
                      onTap: () => setState(() => _filter = 'PENDING'),
                    ),
                    _Filter(
                      label: 'Validés',
                      selected: _filter == 'VALIDATED',
                      onTap: () => setState(() => _filter = 'VALIDATED'),
                    ),
                    _Filter(
                      label: 'Rejetés',
                      selected: _filter == 'REJECTED',
                      onTap: () => setState(() => _filter = 'REJECTED'),
                    ),
                    _Filter(
                      label: 'Tous (${all.length})',
                      selected: _filter == 'ALL',
                      onTap: () => setState(() => _filter = 'ALL'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    _reload();
                    try {
                      await _future;
                    } catch (_) {}
                  },
                  child: payments.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 60),
                            EmptyState(
                              icon: Icons.task_alt,
                              title: 'Rien à afficher',
                              message:
                                  'Les paiements déclarés par vos locataires '
                                  'apparaîtront ici.',
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: payments.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, index) {
                            final payment = payments[index];
                            return _LandlordPaymentCard(
                              payment: payment,
                              busy: _busyId == payment.id,
                              onValidate: () => _validate(payment),
                              onReject: () => _reject(payment),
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

class _Filter extends StatelessWidget {
  const _Filter({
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
      padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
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

class _LandlordPaymentCard extends StatelessWidget {
  const _LandlordPaymentCard({
    required this.payment,
    required this.busy,
    required this.onValidate,
    required this.onReject,
  });

  final Payment payment;
  final bool busy;
  final VoidCallback onValidate;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  child: Text(
                    payment.tenantName.isEmpty
                        ? '?'
                        : payment.tenantName[0].toUpperCase(),
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        payment.tenantName,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        '${payment.propertyName} · ${payment.unitLabel}',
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
            const Divider(height: 22),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        periodLabel(payment.periodMonth, payment.periodYear),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        money(payment.amount),
                        style: const TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          color: AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusPill(
                  label: methodLabel(payment.method),
                  color: AppColors.info,
                  icon: Icons.account_balance_wallet_outlined,
                ),
              ],
            ),
            const SizedBox(height: 6),
            InfoRow(label: 'Déclaré le', value: shortDate(payment.submittedAt)),
            if (payment.transactionRef != null &&
                payment.transactionRef!.isNotEmpty)
              InfoRow(label: 'Référence', value: payment.transactionRef!),
            if (payment.proofCount > 0)
              InfoRow(
                label: 'Preuve',
                value: '${payment.proofCount} fichier(s) joint(s)',
              ),
            if (payment.note != null && payment.note!.isNotEmpty)
              InfoRow(label: 'Note', value: payment.note!),
            if (payment.rejectionReason != null &&
                payment.rejectionReason!.isNotEmpty)
              InfoRow(
                label: 'Motif rejet',
                value: payment.rejectionReason!,
                valueColor: AppColors.danger,
              ),
            if (payment.receipt != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.verified_outlined,
                      color: AppColors.primary,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Reçu ${payment.receipt!.number}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => downloadAndOpenReceipt(
                        context,
                        paymentId: payment.id,
                        receiptNumber: payment.receipt!.number,
                      ),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                      label: const Text('PDF'),
                    ),
                  ],
                ),
              ),
            ],
            if (payment.isPending) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : onReject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: BorderSide(
                          color: AppColors.danger.withValues(alpha: 0.4),
                        ),
                      ),
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Rejeter'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: busy ? null : onValidate,
                      icon: busy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check, size: 18),
                      label: const Text('Valider'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class OtpDialog extends StatefulWidget {
  const OtpDialog({
    super.key,
    required this.amount,
    required this.tenantName,
    this.devCode,
  });

  final int amount;
  final String tenantName;
  final String? devCode;

  @override
  State<OtpDialog> createState() => _OtpDialogState();
}

class _OtpDialogState extends State<OtpDialog> {
  late final TextEditingController _code = TextEditingController(
    text: widget.devCode ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(value)) {
      setState(() => _error = 'Saisissez les 6 chiffres du code.');
      return;
    }
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Confirmer la réception'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.tenantName} — ${money(widget.amount)}',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Un code à 6 chiffres a été envoyé par SMS. Il confirme que vous '
            'avez bien reçu cet argent.',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textAlign: TextAlign.center,
            autofocus: true,
            style: const TextStyle(
              fontSize: 22,
              letterSpacing: 8,
              fontWeight: FontWeight.w800,
            ),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••••',
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (widget.devCode != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF6E5),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Mode développement — code : ${widget.devCode}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF8A5A12),
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Confirmer')),
      ],
    );
  }
}

class RejectPaymentDialog extends StatefulWidget {
  const RejectPaymentDialog({super.key});

  @override
  State<RejectPaymentDialog> createState() => _RejectPaymentDialogState();
}

class _RejectPaymentDialogState extends State<RejectPaymentDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _reason.text.trim();
    if (value.length < 3) {
      setState(() => _error = 'Indiquez un motif (3 caractères minimum).');
      return;
    }
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rejeter le paiement'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Le locataire recevra votre motif et pourra déclarer à nouveau.',
            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _reason,
            maxLines: 3,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Motif du rejet',
              hintText: 'Ex. Montant incomplet, preuve illisible…',
              errorText: _error,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: _submit,
          child: const Text('Rejeter'),
        ),
      ],
    );
  }
}
