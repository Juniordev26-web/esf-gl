const List<String> _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

String monthName(int month) =>
    (month >= 1 && month <= 12) ? _months[month - 1] : '—';

String monthShort(int month) =>
    (month >= 1 && month <= 12)
        ? '${_months[month - 1][0].toUpperCase()}${_months[month - 1].substring(1, 3)}'
        : '—';

String money(int value) {
  final negative = value < 0;
  final digits = value.abs().toString().replaceAllMapped(
    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]} ',
  );
  return '${negative ? '-' : ''}$digits FCFA';
}

String shortDate(DateTime? value) {
  if (value == null) return '—';
  final local = value.toLocal();
  final d = local.day.toString().padLeft(2, '0');
  final m = local.month.toString().padLeft(2, '0');
  return '$d/$m/${local.year}';
}

String longDate(DateTime? value) {
  if (value == null) return '—';
  final local = value.toLocal();
  return '${local.day} ${monthName(local.month)} ${local.year}';
}

String periodLabel(int month, int year) => '${monthName(month)} $year';

String roleLabel(String role) => switch (role) {
  'TENANT' => 'Locataire',
  'LANDLORD' => 'Bailleur',
  'SUPER_ADMIN' => 'Super administrateur',
  _ => role,
};

String methodLabel(String method) => switch (method) {
  'CASH' => 'Espèces',
  'ORANGE_MONEY' => 'Orange Money',
  'MOOV_MONEY' => 'Moov Money',
  'CARD' => 'Carte bancaire',
  _ => method,
};

const Map<String, String> paymentMethods = {
  'CASH': 'Espèces',
  'ORANGE_MONEY': 'Orange Money',
  'MOOV_MONEY': 'Moov Money',
  'CARD': 'Carte bancaire',
};

String paymentStatusLabel(String status) => switch (status) {
  'DRAFT' => 'Brouillon',
  'SUBMITTED' => 'Soumis',
  'PENDING_VALIDATION' => 'En attente de validation',
  'CONFIRMED' => 'Confirmé',
  'RECEIPT_GENERATED' => 'Reçu généré',
  'REJECTED' => 'Rejeté',
  'DISPUTED' => 'Litige',
  _ => status,
};

bool isPaymentValidated(String status) =>
    status == 'CONFIRMED' || status == 'RECEIPT_GENERATED';

String issueStatusLabel(String status) => switch (status) {
  'OPEN' => 'Ouvert',
  'IN_PROGRESS' => 'En cours',
  'RESOLVED' => 'Résolu',
  'CLOSED' => 'Clôturé',
  _ => status,
};

String priorityLabel(String priority) => switch (priority) {
  'LOW' => 'Faible',
  'MEDIUM' => 'Moyenne',
  'HIGH' => 'Haute',
  'URGENT' => 'Urgente',
  _ => priority,
};

const List<String> issueCategories = [
  'PLOMBERIE',
  'ÉLECTRICITÉ',
  'TOITURE',
  'SALUBRITÉ',
  'SÉCURITÉ',
  'AUTRE',
];

String categoryLabel(String category) {
  final cleaned = category.trim().toUpperCase();
  return cleaned.isEmpty
      ? 'Autre'
      : '${cleaned[0]}${cleaned.substring(1).toLowerCase()}';
}
