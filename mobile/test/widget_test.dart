import 'package:flutter_test/flutter_test.dart';

import 'package:esf_gl/core/format.dart';

void main() {
  group('formatage', () {
    test('money affiche des montants en FCFA', () {
      expect(money(50000), contains('FCFA'));
      expect(money(50000), contains('50'));
    });

    test('les statuts de paiement sont traduits', () {
      expect(paymentStatusLabel('PENDING_VALIDATION'), 'En attente de validation');
      expect(paymentStatusLabel('CONFIRMED'), 'Confirmé');
    });

    test('isPaymentValidated reconnaît les paiements confirmés', () {
      expect(isPaymentValidated('CONFIRMED'), isTrue);
      expect(isPaymentValidated('RECEIPT_GENERATED'), isTrue);
      expect(isPaymentValidated('PENDING_VALIDATION'), isFalse);
      expect(isPaymentValidated('REJECTED'), isFalse);
    });

    test('periodLabel formate le mois et l’année', () {
      expect(periodLabel(1, 2026), contains('2026'));
      expect(periodLabel(12, 2025), contains('2025'));
    });

    test('roleLabel traduit les rôles', () {
      expect(roleLabel('TENANT'), 'Locataire');
      expect(roleLabel('LANDLORD'), 'Bailleur');
      expect(roleLabel('SUPER_ADMIN'), 'Super administrateur');
    });
  });
}
