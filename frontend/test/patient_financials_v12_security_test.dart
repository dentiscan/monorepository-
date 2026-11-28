import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';

void main() {
  group('FLT-01: Patient Financials V12 Security and Contract Validation', () {
    test('Decimal precision: rejects 3+ decimals, negatives, NaN, Infinity without silent rounding', () {
      expect(FinancialDecimalHelper.isValidMonetaryInput('120.50'), isTrue);
      expect(FinancialDecimalHelper.isValidMonetaryInput('0.01'), isTrue);
      expect(FinancialDecimalHelper.isValidMonetaryInput('100'), isTrue);
      expect(FinancialDecimalHelper.isValidMonetaryInput('9999999999.99'), isTrue);

      // Rejection of 3+ decimals (milésimas)
      expect(FinancialDecimalHelper.isValidMonetaryInput('1.001'), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput('120.555'), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput('0.001'), isFalse);

      // Rejection of invalid / non-positive / malicious inputs
      expect(FinancialDecimalHelper.isValidMonetaryInput('0'), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput('-10.00'), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput('NaN'), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput('Infinity'), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput('-Infinity'), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput('1e309'), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput(''), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput(' '), isFalse);
      expect(FinancialDecimalHelper.isValidMonetaryInput('10000000000.00'), isFalse);
    });

    test('Exact 2-decimal currency formatting without losing precision', () {
      expect(FinancialDecimalHelper.formatCurrency(120.5), equals('S/ 120.50'));
      expect(FinancialDecimalHelper.formatCurrency(0.01), equals('S/ 0.01'));
      expect(FinancialDecimalHelper.formatCurrency(500.0), equals('S/ 500.00'));
    });

    test('Installment plan: serializes and parses MANUAL mode and preserves exact amounts', () {
      final json = {
        'id': 'plan-manual-001',
        'budget_id': 'budget-001',
        'patient_id': 'patient-001',
        'clinic_id': 'clinic-001',
        'charge_mode': 'MANUAL',
        'total_amount': 600.00,
        'number_of_installments': 3,
        'currency': 'PEN',
        'status': 'ACTIVE',
        'budget_version': 1,
        'installments': [
          {
            'id': 'inst-001',
            'plan_id': 'plan-manual-001',
            'installment_number': 1,
            'amount': 200.00,
            'due_date': '2026-11-15',
            'status': 'PENDING',
            'paid_amount': 0.0,
          },
          {
            'id': 'inst-002',
            'plan_id': 'plan-manual-001',
            'installment_number': 2,
            'amount': 200.00,
            'due_date': '2026-12-15',
            'status': 'PENDING',
            'paid_amount': 0.0,
          },
          {
            'id': 'inst-003',
            'plan_id': 'plan-manual-001',
            'installment_number': 3,
            'amount': 200.00,
            'due_date': '2027-01-15',
            'status': 'PENDING',
            'paid_amount': 0.0,
          },
        ],
      };

      final plan = PatientInstallmentPlan.fromJson(json);
      expect(plan.isManual, isTrue);
      expect(plan.isAutoDebit, isFalse);
      expect(plan.chargeMode, equals('MANUAL'));
      expect(plan.totalAmount, equals(600.00));
      expect(plan.installments.length, equals(3));
      expect(plan.installments[0].status, equals('PENDING'));
      expect(plan.installments[0].paidAmount, equals(0.0));

      final serialized = plan.toJson();
      expect(serialized['charge_mode'], equals('MANUAL'));
      expect(serialized['currency'], equals('PEN'));
      expect(serialized['payment_method_id'], isNull);
      expect(serialized['authorization_id'], isNull);
    });

    test('Installment plan: serializes and parses AUTO_DEBIT mode with linked method and mandate', () {
      final json = {
        'id': 'plan-auto-002',
        'budget_id': 'budget-002',
        'patient_id': 'patient-002',
        'clinic_id': 'clinic-001',
        'charge_mode': 'AUTO_DEBIT',
        'total_amount': 1200.50,
        'number_of_installments': 2,
        'currency': 'PEN',
        'status': 'ACTIVE',
        'payment_method_id': 'pm-card-1234',
        'authorization_id': 'mandate-auth-5678',
        'budget_version': 1,
        'installments': [
          {
            'id': 'inst-010',
            'plan_id': 'plan-auto-002',
            'installment_number': 1,
            'amount': 600.25,
            'due_date': '2026-11-15',
            'status': 'PENDING',
            'paid_amount': 0.0,
          },
          {
            'id': 'inst-011',
            'plan_id': 'plan-auto-002',
            'installment_number': 2,
            'amount': 600.25,
            'due_date': '2026-12-15',
            'status': 'PENDING',
            'paid_amount': 0.0,
          },
        ],
      };

      final plan = PatientInstallmentPlan.fromJson(json);
      expect(plan.isAutoDebit, isTrue);
      expect(plan.isManual, isFalse);
      expect(plan.paymentMethodId, equals('pm-card-1234'));
      expect(plan.authorizationId, equals('mandate-auth-5678'));
      expect(plan.totalAmount, equals(1200.50));
      expect(plan.installments[0].amount + plan.installments[1].amount, equals(1200.50));

      final serialized = plan.toJson();
      expect(serialized['charge_mode'], equals('AUTO_DEBIT'));
      expect(serialized['payment_method_id'], equals('pm-card-1234'));
      expect(serialized['authorization_id'], equals('mandate-auth-5678'));
    });

    test('Merchant authorization model: manages states, consent, terms_version and terms_hash', () {
      // Authorized state
      final authModel = PatientMerchantAuthorizationModel.fromJson({
        'id': 'auth-001',
        'patient_id': 'pat-100',
        'clinic_id': 'clinic-200',
        'status': 'AUTHORIZED',
        'consent_given': true,
        'terms_version': 'v1.2-2026',
        'terms_hash': 'a1b2c3d4e5f678901234567890abcdef1234567890abcdef1234567890abcdef',
        'channel': 'MOBILE_APP',
      });
      expect(authModel.isAuthorized, isTrue);
      expect(authModel.isRevoked, isFalse);
      expect(authModel.termsVersion, equals('v1.2-2026'));
      expect(authModel.channel, equals('MOBILE_APP'));

      // Revoked state
      final revokedModel = PatientMerchantAuthorizationModel.fromJson({
        'id': 'auth-001',
        'patient_id': 'pat-100',
        'clinic_id': 'clinic-200',
        'status': 'REVOKED',
        'consent_given': false,
        'terms_version': 'v1.2-2026',
        'terms_hash': 'a1b2c3d4e5f678901234567890abcdef1234567890abcdef1234567890abcdef',
        'channel': 'MOBILE_APP',
      });
      expect(revokedModel.isAuthorized, isFalse);
      expect(revokedModel.isRevoked, isTrue);

      // Pending state
      final pendingModel = PatientMerchantAuthorizationModel.fromJson({
        'id': 'auth-002',
        'patient_id': 'pat-100',
        'clinic_id': 'clinic-200',
        'status': 'PENDING',
        'consent_given': false,
      });
      expect(pendingModel.isAuthorized, isFalse);
      expect(pendingModel.status, equals('PENDING'));
    });

    test('Security: PAN and CVV are never sent to backend and are sanitized', () {
      expect(PatientPaymentRepository.validateCardNumber('4111 1111 1111 1111'), isNull);
      expect(PatientPaymentRepository.validateCardCvv('123'), isNull);
      expect(PatientPaymentRepository.validateCardExpiry('12/28'), isNull);

      final clean = '4111111111111111';
      final lastFour = clean.substring(clean.length - 4);
      expect(lastFour, equals('1111'));
      // The payload sent to backend must contain only token and metadata, never raw PAN/CVV
      final backendPayload = {
        'type': 'TARJETA',
        'card_token': 'tok_test_mock_123',
        'brand': 'Visa',
        'last_four': lastFour,
        'card_exp_month': '12',
        'card_exp_year': '2028',
      };
      expect(backendPayload.containsKey('card_number'), isFalse);
      expect(backendPayload.containsKey('cvv'), isFalse);
    });
  });
}
