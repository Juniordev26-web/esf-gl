class AppUser {
  const AppUser({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.role,
    this.email,
    this.isActive = true,
    this.twoFactorEnabled = false,
  });

  final String id;
  final String fullName;
  final String phone;
  final String role;
  final String? email;
  final bool isActive;
  final bool twoFactorEnabled;

  bool get isTenant => role == 'TENANT';
  bool get isLandlord => role == 'LANDLORD';
  bool get isSuperAdmin => role == 'SUPER_ADMIN';
  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: (json['id'] ?? '') as String,
    fullName: (json['fullName'] ?? '') as String,
    phone: (json['phone'] ?? '') as String,
    role: (json['role'] ?? 'TENANT') as String,
    email: json['email'] as String?,
    isActive: (json['isActive'] ?? true) as bool,
    twoFactorEnabled: (json['twoFactorEnabled'] ?? false) as bool,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'fullName': fullName,
    'phone': phone,
    'role': role,
    'email': email,
    'isActive': isActive,
    'twoFactorEnabled': twoFactorEnabled,
  };
}

class AuthResult {
  const AuthResult({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final AppUser user;

  factory AuthResult.fromJson(Map<String, dynamic> json) => AuthResult(
    accessToken: json['accessToken'] as String,
    refreshToken: json['refreshToken'] as String,
    user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
  );
}

/// Résultat d'une connexion : soit une session complète, soit un défi 2FA
/// à résoudre avec un code à 6 chiffres.
class LoginOutcome {
  const LoginOutcome.session(this.session) : challengeToken = null;
  const LoginOutcome.challenge(this.challengeToken) : session = null;

  final AuthResult? session;
  final String? challengeToken;

  bool get requiresTwoFactor => challengeToken != null;

  factory LoginOutcome.fromJson(Map<String, dynamic> json) {
    if (json['twoFactorRequired'] == true) {
      return LoginOutcome.challenge(json['challengeToken'] as String);
    }
    return LoginOutcome.session(AuthResult.fromJson(json));
  }
}

class TwoFactorStatus {
  const TwoFactorStatus({required this.enabled, required this.configured});

  final bool enabled;
  final bool configured;

  factory TwoFactorStatus.fromJson(Map<String, dynamic> json) =>
      TwoFactorStatus(
        enabled: (json['enabled'] ?? false) as bool,
        configured: (json['configured'] ?? false) as bool,
      );
}

class TwoFactorSetup {
  const TwoFactorSetup({required this.secret, required this.otpauthUrl});

  final String secret;
  final String otpauthUrl;

  factory TwoFactorSetup.fromJson(Map<String, dynamic> json) =>
      TwoFactorSetup(
        secret: (json['secret'] ?? '') as String,
        otpauthUrl: (json['otpauthUrl'] ?? '') as String,
      );
}

class PropertyInfo {
  const PropertyInfo({
    required this.id,
    required this.name,
    this.address = '',
    this.city = '',
    this.units = const [],
    this.landlord,
  });

  final String id;
  final String name;
  final String address;
  final String city;
  final List<UnitInfo> units;
  final AppUser? landlord;

  int get totalUnits => units.length;
  int get occupiedUnits => units.where((u) => u.activeLease != null).length;

  factory PropertyInfo.fromJson(Map<String, dynamic> json) {
    final units = (json['units'] as List<dynamic>? ?? [])
        .map((e) => UnitInfo.fromJson(e as Map<String, dynamic>))
        .toList();
    return PropertyInfo(
      id: json['id'] as String,
      name: (json['name'] ?? '') as String,
      address: (json['address'] ?? '') as String,
      city: (json['city'] ?? '') as String,
      units: units,
      landlord: json['landlord'] is Map<String, dynamic>
          ? AppUser.fromJson(json['landlord'] as Map<String, dynamic>)
          : null,
    );
  }
}

class UnitInfo {
  const UnitInfo({
    required this.id,
    required this.label,
    required this.monthlyRent,
    this.property,
    this.leases = const [],
  });

  final String id;
  final String label;
  final int monthlyRent;
  final PropertyInfo? property;
  final List<Lease> leases;

  Lease? get activeLease {
    for (final lease in leases) {
      if (lease.isActive) return lease;
    }
    return null;
  }

  factory UnitInfo.fromJson(Map<String, dynamic> json) => UnitInfo(
    id: json['id'] as String,
    label: (json['label'] ?? '') as String,
    monthlyRent: _toInt(json['monthlyRent']),
    property: json['property'] != null
        ? PropertyInfo.fromJson(json['property'] as Map<String, dynamic>)
        : null,
    leases: (json['leases'] as List<dynamic>? ?? [])
        .map((e) => Lease.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class Lease {
  const Lease({
    required this.id,
    required this.monthlyRent,
    required this.isActive,
    required this.startDate,
    this.endDate,
    this.unit,
    this.tenant,
  });

  final String id;
  final int monthlyRent;
  final bool isActive;
  final DateTime startDate;
  final DateTime? endDate;
  final UnitInfo? unit;
  final AppUser? tenant;

  String get propertyName => unit?.property?.name ?? '—';
  String get unitLabel => unit?.label ?? '—';
  String get city => unit?.property?.city ?? '';
  AppUser? get landlord => unit?.property?.landlord;

  factory Lease.fromJson(Map<String, dynamic> json) => Lease(
    id: json['id'] as String,
    monthlyRent: _toInt(json['monthlyRent']),
    isActive: (json['isActive'] ?? true) as bool,
    startDate: _toDate(json['startDate']) ?? DateTime.now(),
    endDate: _toDate(json['endDate']),
    unit: json['unit'] != null
        ? UnitInfo.fromJson(json['unit'] as Map<String, dynamic>)
        : null,
    tenant: json['tenant'] != null
        ? AppUser.fromJson(json['tenant'] as Map<String, dynamic>)
        : null,
  );
}

class ReceiptInfo {
  const ReceiptInfo({
    required this.id,
    required this.number,
    required this.hash,
    required this.issuedAt,
  });

  final String id;
  final String number;
  final String hash;
  final DateTime issuedAt;

  factory ReceiptInfo.fromJson(Map<String, dynamic> json) => ReceiptInfo(
    id: json['id'] as String,
    number: (json['number'] ?? '') as String,
    hash: (json['hash'] ?? '') as String,
    issuedAt: _toDate(json['issuedAt']) ?? DateTime.now(),
  );
}

class Payment {
  const Payment({
    required this.id,
    required this.leaseId,
    required this.periodMonth,
    required this.periodYear,
    required this.amount,
    required this.method,
    required this.status,
    required this.submittedAt,
    this.transactionRef,
    this.note,
    this.rejectionReason,
    this.reviewedAt,
    this.receipt,
    this.lease,
    this.proofCount = 0,
  });

  final String id;
  final String leaseId;
  final int periodMonth;
  final int periodYear;
  final int amount;
  final String method;
  final String status;
  final DateTime submittedAt;
  final String? transactionRef;
  final String? note;
  final String? rejectionReason;
  final DateTime? reviewedAt;
  final ReceiptInfo? receipt;
  final Lease? lease;
  final int proofCount;

  bool get isValidated =>
      status == 'CONFIRMED' || status == 'RECEIPT_GENERATED';
  bool get isPending => status == 'PENDING_VALIDATION';
  String get tenantName => lease?.tenant?.fullName ?? '—';
  String get unitLabel => lease?.unitLabel ?? '—';
  String get propertyName => lease?.propertyName ?? '—';

  factory Payment.fromJson(Map<String, dynamic> json) => Payment(
    id: json['id'] as String,
    leaseId: (json['leaseId'] ?? '') as String,
    periodMonth: _toInt(json['periodMonth']),
    periodYear: _toInt(json['periodYear']),
    amount: _toInt(json['amount']),
    method: (json['method'] ?? 'CASH') as String,
    status: (json['status'] ?? 'PENDING_VALIDATION') as String,
    submittedAt: _toDate(json['submittedAt']) ?? DateTime.now(),
    transactionRef: json['transactionRef'] as String?,
    note: json['note'] as String?,
    rejectionReason: json['rejectionReason'] as String?,
    reviewedAt: _toDate(json['reviewedAt']),
    receipt: json['receipt'] != null
        ? ReceiptInfo.fromJson(json['receipt'] as Map<String, dynamic>)
        : null,
    lease: json['lease'] != null
        ? Lease.fromJson(json['lease'] as Map<String, dynamic>)
        : null,
    proofCount: (json['proofs'] as List<dynamic>? ?? []).length,
  );
}

class PaymentSummary {
  const PaymentSummary({
    required this.pendingCount,
    required this.confirmedCount,
    required this.rejectedCount,
    required this.confirmedAmount,
  });

  final int pendingCount;
  final int confirmedCount;
  final int rejectedCount;
  final int confirmedAmount;

  factory PaymentSummary.fromJson(Map<String, dynamic> json) => PaymentSummary(
    pendingCount: _toInt(json['pendingCount']),
    confirmedCount: _toInt(json['confirmedCount']),
    rejectedCount: _toInt(json['rejectedCount']),
    confirmedAmount: _toInt(json['confirmedAmount']),
  );
}

class IssueMessage {
  const IssueMessage({
    required this.id,
    required this.body,
    required this.createdAt,
    this.author,
  });

  final String id;
  final String body;
  final DateTime createdAt;
  final AppUser? author;

  factory IssueMessage.fromJson(Map<String, dynamic> json) => IssueMessage(
    id: json['id'] as String,
    body: (json['body'] ?? '') as String,
    createdAt: _toDate(json['createdAt']) ?? DateTime.now(),
    author: json['author'] != null
        ? AppUser.fromJson(json['author'] as Map<String, dynamic>)
        : null,
  );
}

class Issue {
  const Issue({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.priority,
    required this.status,
    required this.createdAt,
    this.author,
    this.property,
    this.messages = const [],
    this.messageCount = 0,
    this.photoKey,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final String priority;
  final String status;
  final DateTime createdAt;
  final AppUser? author;
  final PropertyInfo? property;
  final List<IssueMessage> messages;
  final int messageCount;
  final String? photoKey;

  bool get isOpen => status == 'OPEN' || status == 'IN_PROGRESS';

  factory Issue.fromJson(Map<String, dynamic> json) {
    final count = json['_count'] as Map<String, dynamic>?;
    return Issue(
      id: json['id'] as String,
      title: (json['title'] ?? '') as String,
      description: (json['description'] ?? '') as String,
      category: (json['category'] ?? 'AUTRE') as String,
      priority: (json['priority'] ?? 'MEDIUM') as String,
      status: (json['status'] ?? 'OPEN') as String,
      createdAt: _toDate(json['createdAt']) ?? DateTime.now(),
      author: json['author'] != null
          ? AppUser.fromJson(json['author'] as Map<String, dynamic>)
          : null,
      property: json['property'] != null
          ? PropertyInfo.fromJson(json['property'] as Map<String, dynamic>)
          : null,
      messages: (json['messages'] as List<dynamic>? ?? [])
          .map((e) => IssueMessage.fromJson(e as Map<String, dynamic>))
          .toList(),
      messageCount: _toInt(count?['messages'] ?? json['messageCount']),
      photoKey: json['photoKey'] as String?,
    );
  }
}

class AdminStats {
  const AdminStats({
    required this.users,
    required this.tenants,
    required this.landlords,
    required this.properties,
    required this.activeLeases,
    required this.pendingPayments,
    required this.confirmedPayments,
    required this.openIssues,
    required this.collectedAmount,
  });

  final int users;
  final int tenants;
  final int landlords;
  final int properties;
  final int activeLeases;
  final int pendingPayments;
  final int confirmedPayments;
  final int openIssues;
  final int collectedAmount;

  factory AdminStats.fromJson(Map<String, dynamic> json) => AdminStats(
    users: _toInt(json['users']),
    tenants: _toInt(json['tenants']),
    landlords: _toInt(json['landlords']),
    properties: _toInt(json['properties']),
    activeLeases: _toInt(json['activeLeases']),
    pendingPayments: _toInt(json['pendingPayments']),
    confirmedPayments: _toInt(json['confirmedPayments']),
    openIssues: _toInt(json['openIssues']),
    collectedAmount: _toInt(json['collectedAmount']),
  );
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    this.targetType,
    this.targetId,
    this.actor,
  });

  final String id;
  final String action;
  final DateTime createdAt;
  final String? targetType;
  final String? targetId;
  final AppUser? actor;

  factory AuditEntry.fromJson(Map<String, dynamic> json) => AuditEntry(
    id: json['id'] as String,
    action: (json['action'] ?? '') as String,
    createdAt: _toDate(json['createdAt']) ?? DateTime.now(),
    targetType: json['targetType'] as String?,
    targetId: json['targetId'] as String?,
    actor: json['actor'] != null
        ? AppUser.fromJson(json['actor'] as Map<String, dynamic>)
        : null,
  );
}

int _toInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? 0;
  return 0;
}

DateTime? _toDate(dynamic value) {
  if (value is String && value.isNotEmpty) {
    return DateTime.tryParse(value);
  }
  return null;
}
