import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/models.dart';
import '../../core/receipt_download.dart';
import '../../ui/theme.dart';
import '../../ui/widgets.dart';

class TenantPaymentsScreen extends StatefulWidget {
  const TenantPaymentsScreen({super.key});

  @override
  State<TenantPaymentsScreen> createState() => _TenantPaymentsScreenState();
}

class _TenantPaymentsScreenState extends State<TenantPaymentsScreen> {
  Future<List<Payment>>? _future;
  bool _loaded = false;
  String _filter = 'ALL';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loaded) {
      _loaded = true;
      _future = _load();
    }
  }

  Future<List<Payment>> _load() async {
    final api = AppScope.of(context).api;
    final data = await api.get('/payments/mine');
    return (data as List<dynamic>)
        .map((e) => Payment.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _declare() async {
    final api = AppScope.of(context).api;
    Lease? lease;

    try {
      final data = await api.get('/leases/active');
      if (data is Map<String, dynamic>) lease = Lease.fromJson(data);
    } on ApiException catch (error) {
      if (mounted) {
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Aucun logement rattaché'),
            content: Text(error.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Compris'),
              ),
            ],
          ),
        );
      }
      return;
    }

    if (!mounted || lease == null) return;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => DeclarePaymentSheet(lease: lease!),
    );

    if (created == true && mounted) {
      showSuccessSnack(
        context,
        'Paiement déclaré. Votre bailleur doit maintenant le valider.',
      );
      _reload();
    }
  }

  List<Payment> _filtered(List<Payment> payments) {
    return switch (_filter) {
      'PENDING' => payments.where((p) => p.isPending).toList(),
      'VALIDATED' => payments.where((p) => p.isValidated).toList(),
      'REJECTED' => payments.where((p) => p.status == 'REJECTED').toList(),
      _ => payments,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mes paiements')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _declare,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Déclarer'),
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
                    _FilterChip(
                      label: 'Tous (${all.length})',
                      selected: _filter == 'ALL',
                      onSelected: () => setState(() => _filter = 'ALL'),
                    ),
                    _FilterChip(
                      label: 'En attente',
                      selected: _filter == 'PENDING',
                      onSelected: () => setState(() => _filter = 'PENDING'),
                    ),
                    _FilterChip(
                      label: 'Validés',
                      selected: _filter == 'VALIDATED',
                      onSelected: () => setState(() => _filter = 'VALIDATED'),
                    ),
                    _FilterChip(
                      label: 'Rejetés',
                      selected: _filter == 'REJECTED',
                      onSelected: () => setState(() => _filter = 'REJECTED'),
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
                              icon: Icons.receipt_long_outlined,
                              title: 'Aucun paiement',
                              message:
                                  'Déclarez un paiement avec l’option Espèces, '
                                  'Orange Money, Moov Money ou carte bancaire.',
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                          itemCount: payments.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, index) =>
                              _PaymentCard(payment: payments[index]),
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

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onSelected(),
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
        showCheckmark: false,
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.payment});

  final Payment payment;

  @override
  Widget build(BuildContext context) {
    final color = paymentStatusColor(payment.status);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    periodLabel(payment.periodMonth, payment.periodYear),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                paymentStatusPill(payment.status),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              money(payment.amount),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
            const SizedBox(height: 8),
            InfoRow(label: 'Moyen', value: methodLabel(payment.method)),
            InfoRow(label: 'Déclaré le', value: shortDate(payment.submittedAt)),
            if (payment.transactionRef != null &&
                payment.transactionRef!.isNotEmpty)
              InfoRow(label: 'Référence', value: payment.transactionRef!),
            if (payment.reviewedAt != null)
              InfoRow(
                label: 'Traité le',
                value: shortDate(payment.reviewedAt),
              ),
            if (payment.proofCount > 0)
              InfoRow(
                label: 'Justificatif',
                value: '${payment.proofCount} fichier(s) joint(s)',
              ),
            if (payment.note != null && payment.note!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                payment.note!,
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
            ],
            if (payment.status == 'REJECTED' &&
                payment.rejectionReason != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.07),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Motif du rejet : ${payment.rejectionReason}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.danger,
                  ),
                ),
              ),
            ],
            if (payment.receipt != null) ...[
              const SizedBox(height: 12),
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
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Reçu ${payment.receipt!.number}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                          Text(
                            'Émis le ${shortDate(payment.receipt!.issuedAt)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Télécharger le reçu',
                      onPressed: () => downloadAndOpenReceipt(
                        context,
                        paymentId: payment.id,
                        receiptNumber: payment.receipt!.number,
                      ),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ] else if (payment.isPending) ...[
              const SizedBox(height: 10),
              const Row(
                children: [
                  Icon(
                    Icons.schedule,
                    size: 15,
                    color: Color(0xFFB7791F),
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'En attente de la confirmation de votre bailleur.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFFB7791F),
                      ),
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

class DeclarePaymentSheet extends StatefulWidget {
  const DeclarePaymentSheet({super.key, required this.lease});

  final Lease lease;

  @override
  State<DeclarePaymentSheet> createState() => _DeclarePaymentSheetState();
}

class _DeclarePaymentSheetState extends State<DeclarePaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reference = TextEditingController();
  final _note = TextEditingController();

  late int _month;
  late int _year;
  String _method = 'CASH';
  UploadFile? _proof;
  String? _proofName;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = now.month;
    _year = now.year;
    _amount.text = widget.lease.monthlyRent.toString();
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickProof() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
    );
    if (file == null) return;

    final size = await file.length();
    if (size != null && size > 5 * 1024 * 1024) {
      if (mounted) {
        showErrorSnack(context, 'Fichier trop volumineux (5 Mo max).');
      }
      return;
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      if (mounted) showErrorSnack(context, 'Lecture du fichier impossible.');
      return;
    }

    if (!mounted) return;
    setState(() {
      _proof = UploadFile(
        bytes: bytes,
        filename: file.name,
        mimeType: _mimeType(file.name),
      );
      _proofName = file.name;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await AppScope.of(context).api.upload(
        '/payments',
        fields: {
          'leaseId': widget.lease.id,
          'periodMonth': '$_month',
          'periodYear': '$_year',
          'amount': _amount.text.trim(),
          'method': _method,
          if (_reference.text.trim().isNotEmpty)
            'transactionRef': _reference.text.trim(),
          if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
        },
        file: _proof,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static String _mimeType(String name) {
    final extension = name.split('.').last.toLowerCase();
    return switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'pdf' => 'application/pdf',
      _ => 'application/octet-stream',
    };
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final years = [DateTime.now().year - 1, DateTime.now().year];

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD5DCD4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Déclarer un paiement',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${widget.lease.propertyName} · ${widget.lease.unitLabel}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<int>(
                      initialValue: _month,
                      decoration: const InputDecoration(labelText: 'Mois'),
                      items: [
                        for (var m = 1; m <= 12; m++)
                          DropdownMenuItem(
                            value: m,
                            child: Text(monthName(m)),
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _month = value ?? _month),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int>(
                      initialValue: _year,
                      decoration: const InputDecoration(labelText: 'Année'),
                      items: [
                        for (final y in years)
                          DropdownMenuItem(value: y, child: Text('$y')),
                      ],
                      onChanged: (value) =>
                          setState(() => _year = value ?? _year),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Montant',
                  suffixText: 'FCFA',
                  helperText: 'Loyer convenu avec votre bailleur',
                ),
                validator: (value) {
                  final amount = int.tryParse(value?.trim() ?? '');
                  if (amount == null || amount <= 0) {
                    return 'Montant invalide.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              const Text(
                'Moyen de paiement',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in paymentMethods.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _method == entry.key,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _method = entry.key),
                      selectedColor: AppColors.primary.withValues(alpha: 0.14),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _method == entry.key
                            ? AppColors.primary
                            : AppColors.muted,
                      ),
                      side: BorderSide(
                        color: _method == entry.key
                            ? AppColors.primary
                            : const Color(0xFFE1E6DF),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (_method == 'ORANGE_MONEY' || _method == 'MOOV_MONEY') ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.18),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Numéro pour le dépôt',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.lease.landlord?.phone ?? 'Numéro du bailleur indisponible',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          letterSpacing: 0.3,
                        ),
                      ),
                      if (widget.lease.landlord?.fullName.isNotEmpty == true) ...[
                        const SizedBox(height: 2),
                        Text(
                          widget.lease.landlord!.fullName,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        _method == 'ORANGE_MONEY'
                            ? 'Faites le dépôt Orange Money sur ce numéro, puis saisissez la référence du SMS de confirmation.'
                            : 'Faites le dépôt Moov Money sur ce numéro, puis saisissez la référence du SMS de confirmation.',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _reference,
                  decoration: const InputDecoration(
                    labelText: 'Référence de transaction',
                    hintText: 'Ex. OM-123456789',
                  ),
                ),
                const SizedBox(height: 12),
              ] else if (_method != 'CASH') ...[
                TextFormField(
                  controller: _reference,
                  decoration: const InputDecoration(
                    labelText: 'Référence de transaction',
                    hintText: 'Ex. OM-123456789',
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _note,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Note (facultatif)',
                  hintText: 'Précision pour votre bailleur',
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _loading ? null : _pickProof,
                icon: const Icon(Icons.attach_file, size: 18),
                label: Text(
                  _proofName == null
                      ? 'Joindre une preuve (facultatif)'
                      : 'Preuve : $_proofName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'JPG, PNG, WEBP ou PDF — 5 Mo maximum.',
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Envoyer la déclaration'),
              ),
              const SizedBox(height: 8),
              const Text(
                'Votre bailleur reçoit une notification et valide le paiement '
                'avec un code de confirmation.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
