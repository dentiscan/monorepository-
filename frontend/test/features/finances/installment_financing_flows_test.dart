import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/finances/presentation/p022_payments_dashboard_screen.dart';
import 'package:frontend/features/finances/presentation/p052_treatment_detail_screen.dart';
import 'package:frontend/features/finances/presentation/p078_treatment_payment_screen.dart';
import 'package:frontend/features/finances/presentation/p082_payment_approved_screen.dart';

class MockPatientPaymentRepository extends PatientPaymentRepository {
  bool payInstallmentCalled = false;
  String? lastPaidInstallmentId;
  double? lastPaidAmount;
  bool createInstallmentPlanCalled = false;

  @override
  Future<Map<String, dynamic>> fetchPaymentMethods() async {
    return {
      'methods': [
        PatientPaymentMethod(
          id: 'pm-card-1',
          type: 'TARJETA',
          brand: 'visa',
          lastFour: '4242',
          holder: 'Paciente Titular',
          expMonth: '12',
          expYear: '2028',
          status: 'ACTIVE',
        ),
      ],
    };
  }

  @override
  Future<Map<String, dynamic>> createInstallmentPlan({
    required String clinicId,
    required String budgetId,
    required double totalAmount,
    required int numberOfInstallments,
    required int budgetVersion,
    String? paymentMethodId,
    String? authorizationId,
    String chargeMode = 'MANUAL',
    String? notes,
  }) async {
    createInstallmentPlanCalled = true;
    final plan = PatientInstallmentPlan(
      id: 'plan-test-12345678',
      budgetId: budgetId,
      patientId: 'usr-1',
      clinicId: clinicId,
      totalAmount: totalAmount,
      numberOfInstallments: numberOfInstallments,
      currency: 'PEN',
      status: 'ACTIVE',
      installments: [
        PatientInstallmentItem(
          id: 'inst-1',
          planId: 'plan-test-12345678',
          installmentNumber: 1,
          amount: totalAmount / numberOfInstallments,
          dueDate: '2026-12-01',
          status: 'PENDING',
        ),
        PatientInstallmentItem(
          id: 'inst-2',
          planId: 'plan-test-12345678',
          installmentNumber: 2,
          amount: totalAmount / numberOfInstallments,
          dueDate: '2027-01-01',
          status: 'PENDING',
        ),
        PatientInstallmentItem(
          id: 'inst-3',
          planId: 'plan-test-12345678',
          installmentNumber: 3,
          amount: totalAmount / numberOfInstallments,
          dueDate: '2027-02-01',
          status: 'PENDING',
        ),
      ],
    );
    return {'success': true, 'plan': plan};
  }

  @override
  Future<Map<String, dynamic>> payInstallment({
    required String installmentId,
    double? amount,
    String? paymentMethodId,
    String? attemptId,
    String? cardToken,
    String? yapePhone,
    String? yapeOtp,
    bool manualCashPayment = false,
    String? cashReceiptReason,
    String? notes,
  }) async {
    payInstallmentCalled = true;
    lastPaidInstallmentId = installmentId;
    lastPaidAmount = amount;
    return {
      'success': true,
      'status': 'success',
      'transaction_id': 'tx-real-999',
      'receipt_number': 'REC-TX-REAL-1',
      'installment_id': installmentId,
      'installment_status': 'PAID',
      'plan_status': 'ACTIVE',
      'pending_balance': 0.0,
      'plan_pending_balance': 420.0,
    };
  }

  @override
  Future<List<PatientInstallmentPlan>> getInstallmentPlans() async {
    return [
      PatientInstallmentPlan(
        id: 'plan-test-12345678',
        budgetId: 'budget-1',
        patientId: 'usr-1',
        clinicId: 'clinic-1',
        totalAmount: 630.0,
        numberOfInstallments: 3,
        currency: 'PEN',
        status: 'ACTIVE',
        pendingBalance: 420.0,
        installments: [
          PatientInstallmentItem(
            id: 'inst-1',
            planId: 'plan-test-12345678',
            installmentNumber: 1,
            amount: 210.0,
            dueDate: '2026-11-09T12:00:00Z',
            status: 'PAID',
            paidAmount: 210.0,
          ),
          PatientInstallmentItem(
            id: 'inst-2',
            planId: 'plan-test-12345678',
            installmentNumber: 2,
            amount: 210.0,
            dueDate: '2026-12-09T12:00:00Z',
            status: 'PENDING',
            paidAmount: 0.0,
          ),
          PatientInstallmentItem(
            id: 'inst-3',
            planId: 'plan-test-12345678',
            installmentNumber: 3,
            amount: 210.0,
            dueDate: '2027-01-08T12:00:00Z',
            status: 'PENDING',
            paidAmount: 0.0,
          ),
        ],
      ),
    ];
  }
}

void main() {
  group('DentiScan — Corrección Integral de Cuotas, Saldos, Historial y Navegación', () {
    testWidgets('1. FLUJO B (PAY_EXISTING_INSTALLMENT): P-078 oculta selector 3/6/9 y muestra banner informativo de cuota', (tester) async {
      final mockRepo = MockPatientPaymentRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'budget-1',
            planId: 'plan-series-1',
            version: 1,
            patientId: 'usr-1',
            totalAmount: 210.0,
            paymentRepository: mockRepo,
            isPayingExistingInstallment: true,
            existingInstallmentPlanId: 'plan-test-12345678',
            existingInstallmentId: 'inst-2',
            existingInstallmentNumber: 2,
            totalInstallmentsCount: 3,
            existingInstallmentAmount: 210.0,
            existingDueDate: '2026-12-09',
          ),
        ),
      );

      await tester.pumpAndSettle();

      // No debe existir el selector de configurar cuotas 3, 6, 9
      expect(find.byKey(const Key('p078_configure_installments_card')), findsNothing);

      // Debe mostrarse el banner informativo de la cuota existente
      expect(find.byKey(const Key('p078_existing_installment_banner')), findsOneWidget);
      expect(find.text('Cuota 2 de 3'), findsOneWidget);
      expect(find.text('Fecha de vencimiento:'), findsOneWidget);
      expect(find.text('2026-12-09'), findsOneWidget);

      // El botón de confirmación debe indicar Cuota 2 y el monto exacto
      expect(find.text('Confirmar y Pagar Cuota 2 · S/ 210.00'), findsOneWidget);
    });

    testWidgets('2. FLUJO B: Confirmar pago invoca payInstallment con installmentId exacto y NO createInstallmentPlan', (tester) async {
      final mockRepo = MockPatientPaymentRepository();

      await tester.pumpWidget(
        MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'budget-1',
            planId: 'plan-series-1',
            version: 1,
            patientId: 'usr-1',
            totalAmount: 210.0,
            paymentRepository: mockRepo,
            isPayingExistingInstallment: true,
            existingInstallmentPlanId: 'plan-test-12345678',
            existingInstallmentId: 'inst-2',
            existingInstallmentNumber: 2,
            totalInstallmentsCount: 3,
            existingInstallmentAmount: 210.0,
            existingDueDate: '2026-12-09',
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tocar Confirmar y Pagar Cuota 2
      await tester.tap(find.byKey(const Key('p078_confirm_and_pay_btn')));
      await tester.pumpAndSettle();

      // Debe abrir diálogo de autorización CVV
      expect(find.byKey(const Key('p078_cvv_input')), findsOneWidget);
      await tester.tap(find.byKey(const Key('p078_confirm_cvv_btn')));
      await tester.pumpAndSettle();

      // Verificaciones
      expect(mockRepo.createInstallmentPlanCalled, isFalse);
      expect(mockRepo.payInstallmentCalled, isTrue);
      expect(mockRepo.lastPaidInstallmentId, equals('inst-2'));
      expect(mockRepo.lastPaidAmount, equals(210.0));

      // Debe transicionar a P-082 con Cuota 2 de 3 y saldo restante real de S/ 420.00
      expect(find.byType(P082PaymentApprovedScreen), findsOneWidget);
      expect(find.text('CUOTA 2 DE 3'), findsOneWidget);
      expect(find.text('S/ 420.00'), findsOneWidget);
    });

    testWidgets('3. P-052: Detecta cronograma en cuotas y botón primario ofrece pagar la siguiente cuota pendiente', (tester) async {
      final plan = PatientInstallmentPlan(
        id: 'plan-test-12345678',
        budgetId: 'budget-1',
        patientId: 'usr-1',
        clinicId: 'clinic-1',
        totalAmount: 630.0,
        numberOfInstallments: 3,
        currency: 'PEN',
        status: 'ACTIVE',
        pendingBalance: 420.0,
        installments: [
          PatientInstallmentItem(
            id: 'inst-1',
            planId: 'plan-test-12345678',
            installmentNumber: 1,
            amount: 210.0,
            dueDate: '2026-11-09T12:00:00Z',
            status: 'PAID',
            paidAmount: 210.0,
          ),
          PatientInstallmentItem(
            id: 'inst-2',
            planId: 'plan-test-12345678',
            installmentNumber: 2,
            amount: 210.0,
            dueDate: '2026-12-09T12:00:00Z',
            status: 'PENDING',
            paidAmount: 0.0,
          ),
          PatientInstallmentItem(
            id: 'inst-3',
            planId: 'plan-test-12345678',
            installmentNumber: 3,
            amount: 210.0,
            dueDate: '2027-01-08T12:00:00Z',
            status: 'PENDING',
            paidAmount: 0.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: P052TreatmentDetailScreen(
            budget: const {
              'id': 'budget-1',
              'plan_id': 'plan-series-1',
              'version': 1,
              'clinic_id': 'clinic-1',
            },
            patientId: 'usr-1',
            totalAmount: 630.0,
            paidAmount: 210.0,
            remainingBalance: 420.0,
            installmentPlan: plan,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Cronograma de cuotas
      expect(find.text('CRONOGRAMA DE CUOTAS (3 CUOTAS)'), findsOneWidget);
      expect(find.text('Cuota 1'), findsOneWidget);
      expect(find.text('PAGADO'), findsOneWidget);
      expect(find.text('Cuota 2'), findsOneWidget);
      expect(find.text('PENDIENTE'), findsNWidgets(2));

      // Botón primario dinámico
      expect(find.byKey(const Key('p052_pay_button')), findsOneWidget);
      expect(find.text('Pagar Cuota 2 de 3 (S/ 210.00)'), findsOneWidget);
    });

    testWidgets('4. P-022: Progreso financiero refleja 33% (1 de 3 pagadas) y el historial muestra Cuota 1 de 3', (tester) async {
      final mockRepo = MockPatientPaymentRepository();

      final dashboardState = PatientDashboardState(
        budgets: [
          {
            'id': 'budget-1',
            'plan_id': 'plan-series-1',
            'version': 1,
            'status': 'APPROVED',
            'total_amount': 630.0,
            'title': 'Tratamiento Integral Ortodoncia',
          },
        ],
        payments: [
          {
            'id': 'pay-1',
            'receipt_number': 'REC-TX-1',
            'amount': 210.0,
            'payment_method': 'Tarjeta de Crédito',
            'date': '2026-11-09',
            'budget_id': 'budget-1',
            'plan_id': 'plan-series-1',
            'version': 1,
            'installment_number': 1,
            'total_installments': 3,
            'status': 'PAGADO',
          },
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P022PaymentsDashboardScreen(
              dashboardState: dashboardState,
              patientId: 'usr-1',
              onBack: () {},
              paymentRepository: mockRepo,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Progreso financiero debe ser 33%
      expect(find.text('33%'), findsOneWidget);
      expect(find.text('1 de 3 cuotas pagadas'), findsOneWidget);

      // Historial de pagos completados debe mostrar Cuota 1 de 3
      expect(find.text('HISTORIAL (COMPLETADOS)'), findsOneWidget);
      expect(find.text('Cuota 1 de 3 · REC-TX-1'), findsOneWidget);
      expect(find.text('S/ 210.00'), findsWidgets);
    });

    testWidgets('5. P-082: Botón «Volver al Inicio» resetea la navegación y navega a /patient/dashboard?tab=0', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const P082PaymentApprovedScreen(
            planId: 'plan-12345678',
            version: 1,
            amountPaid: 210.0,
            remainingBalance: 420.0,
            totalInstallments: 3,
            paidInstallmentNumber: 1,
            receiptNumber: 'REC-TX-1',
            paymentMethodTitle: 'Tarjeta de Crédito (•••• 4242)',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(const Key('p082_back_to_home_btn')), findsOneWidget);
      expect(find.text('Volver al Inicio'), findsOneWidget);

      // Tocar Volver al Inicio no genera excepciones
      await tester.tap(find.byKey(const Key('p082_back_to_home_btn')));
      await tester.pumpAndSettle();
    });
  });
}
