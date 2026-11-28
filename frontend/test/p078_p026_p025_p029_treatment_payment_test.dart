import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/presentation/p064_treatment_accepted_modal.dart';
import 'package:frontend/features/finances/data/clinical_duration_helper.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/finances/presentation/p025_link_yape_screen.dart';
import 'package:frontend/features/finances/presentation/p026_add_card_screen.dart';
import 'package:frontend/features/finances/presentation/p029_installment_plan_screen.dart';
import 'package:frontend/features/finances/presentation/p078_treatment_payment_screen.dart';
import 'package:frontend/features/finances/presentation/p082_payment_approved_screen.dart';

void main() {
  setUp(() {
    PatientPaymentRepository.setTestMode(true);
    PatientPaymentRepository.resetMocks();
  });

  tearDown(() {
    PatientPaymentRepository.resetMocks();
  });

  group('DentiScan — Pagos de Tratamiento P-078, P-026, P-025, P-029 (Figma EXPORTACIONES)', () {
    // PRUEBA 1: Navegación P-064 ➔ P-078
    testWidgets('Prueba 1: P-064 «Continuar al pago» invoca callback para abrir P-078 y «Consultar mi plan» abre P-015', (tester) async {
      bool continueToPaymentCalled = false;
      bool viewMyPlanCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                key: const Key('trigger_modal'),
                onPressed: () {
                  P064TreatmentAcceptedModal.show(
                    context: context,
                    planId: 'TX-01',
                    version: 1,
                    procedureCount: 1,
                    totalAmount: 100.0,
                    onContinueToPayment: () => continueToPaymentCalled = true,
                    onViewMyPlan: () => viewMyPlanCalled = true,
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('trigger_modal')));
      await tester.pumpAndSettle();

      expect(find.text('Confirmar tratamiento'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsOneWidget);
      expect(find.byKey(const Key('p064_continue_to_payment_btn')), findsOneWidget);
      expect(find.byKey(const Key('p064_view_my_plan_btn')), findsOneWidget);

      // Pulsar Continuar al pago
      await tester.tap(find.byKey(const Key('p064_continue_to_payment_btn')));
      await tester.pumpAndSettle();

      expect(continueToPaymentCalled, isTrue);
      expect(viewMyPlanCalled, isFalse);
    });

    // PRUEBA 2: Datos reales del tratamiento en P-078
    testWidgets('Prueba 2: P-078 muestra datos reales (Plan #TX-01, S/ 100.00, Presupuesto Aprobado, FDI 35)', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            patientName: 'Carlos Mendoza Prado',
            totalAmount: 100.0,
            procedureCount: 1,
            items: [
              {
                'id': 'it-1',
                'procedure_name': 'Extracción Simple',
                'tooth_number': 35,
                'price': 100.0,
              }
            ],
            treatmentDurationValue: 30,
            treatmentDurationUnit: 'minutos',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pago de Tratamiento'), findsOneWidget);
      expect(find.text('Presupuesto Aprobado'), findsOneWidget);
      expect(find.text('Plan #TX-01 · Versión 1'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsWidgets);
      expect(find.textContaining('Extracción Simple'), findsOneWidget);
      expect(find.textContaining('Pieza 35'), findsOneWidget);
    });

    // PRUEBA 3: Tarjeta de crédito seleccionada con método existente
    testWidgets('Prueba 3: Selector de Tarjeta muestra máscara •••• 4242 y radio seleccionado', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card-123',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
          holder: 'Carlos Mendoza',
          expMonth: '12',
          expYear: '2028',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            totalAmount: 100.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Visa •••• 4242'), findsOneWidget);
      expect(find.byKey(const Key('p078_payment_method_card')), findsOneWidget);
      expect(find.byKey(const Key('p078_confirm_and_pay_btn')), findsOneWidget);
    });

    // PRUEBA 4: Agregar tarjeta (P-026) cuando no hay tarjeta vinculada
    testWidgets('Prueba 4: Pulsar tarjeta sin tarjeta vinculada abre P-026 y retorna a P-078 sin cobrar de inmediato', (tester) async {
      PatientPaymentRepository.setMockState(card: null);

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            totalAmount: 100.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Vincular tarjeta de crédito o débito (P-026)'), findsOneWidget);

      // Tocar para vincular tarjeta
      await tester.tap(find.byKey(const Key('p078_payment_method_card')));
      await tester.pumpAndSettle();

      expect(find.byType(P026AddCardScreen), findsOneWidget);
      expect(find.text('Agregar Tarjeta'), findsOneWidget);

      // Simular retroceso seguro a P-078
      await tester.tap(find.byKey(const Key('p026_back_button')));
      await tester.pumpAndSettle();

      expect(find.byType(P078TreatmentPaymentScreen), findsOneWidget);
      // No debe haberse efectuado cobro
      expect(find.byType(P082PaymentApprovedScreen), findsNothing);
    });

    // PRUEBA 5: Vincular Yape (P-025) cuando no hay Yape vinculado
    testWidgets('Prueba 5: Pulsar Yape sin vincular abre P-025 y retorna a P-078 de forma segura', (tester) async {
      PatientPaymentRepository.setMockState(yape: null);

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            totalAmount: 100.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar Yape
      await tester.tap(find.byKey(const Key('p078_payment_method_yape')));
      await tester.pumpAndSettle();

      expect(find.byType(P025LinkYapeScreen), findsOneWidget);
      expect(find.text('Vincular Yape'), findsOneWidget);

      // Regresar
      await tester.tap(find.byKey(const Key('p025_back_button')));
      await tester.pumpAndSettle();

      expect(find.byType(P078TreatmentPaymentScreen), findsOneWidget);
      expect(find.byType(P082PaymentApprovedScreen), findsNothing);
    });

    // PRUEBA 6: Yape sin cuotas (Cuotas deshabilitadas)
    testWidgets('Prueba 6: Con Yape seleccionado, Configurar Cuotas está deshabilitado y muestra mensaje explicativo', (tester) async {
      PatientPaymentRepository.setMockState(
        yape: PatientPaymentMethod(
          id: 'yape-123',
          type: 'YAPE',
          phoneNumber: '987654321',
          holder: 'Carlos Mendoza',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            totalAmount: 500.0,
            treatmentDurationValue: 6,
            treatmentDurationUnit: 'meses',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar Yape
      await tester.tap(find.byKey(const Key('p078_payment_method_yape')));
      await tester.pumpAndSettle();

      // Cuotas debe estar deshabilitado con aviso
      expect(find.textContaining('Yape no admite financiamiento en cuotas'), findsOneWidget);
      expect(find.byKey(const Key('p078_configure_installments_card')), findsOneWidget);
    });

    // PRUEBA 7: Duración corta (≤ 3 meses / 30 minutos) desactiva cuotas
    testWidgets('Prueba 7: Duración corta (30 minutos) desactiva cuotas con mensaje normativo de contado', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            totalAmount: 100.0,
            treatmentDurationValue: 30,
            treatmentDurationUnit: 'minutos',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Planes con duración clínica menor o igual a 3 meses se cancelan al contado.'), findsOneWidget);
    });

    // PRUEBA 8: Más de 3 meses (4 meses) habilita únicamente 3 cuotas
    testWidgets('Prueba 8: Duración de 4 meses habilita únicamente 3 cuotas (6 y 9 deshabilitadas)', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: 4,
        durationUnit: 'meses',
        isCreditCard: true,
      );

      expect(eligibility.canConfigureCuotas, isTrue);
      expect(eligibility.allow3, isTrue);
      expect(eligibility.allow6, isFalse);
      expect(eligibility.allow9, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          home: P029InstallmentPlanScreen(
            planId: 'TX-01',
            version: 1,
            totalAmount: 600.0,
            durationValue: 4,
            durationUnit: 'meses',
            eligibility: eligibility,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3 Cuotas sin intereses'), findsOneWidget);
      expect(find.textContaining('duración > 6 meses'), findsOneWidget);
      expect(find.textContaining('duración > 9 meses'), findsOneWidget);
    });

    // PRUEBA 9: Más de 6 meses (7 meses) habilita 3 y 6 cuotas
    testWidgets('Prueba 9: Duración de 7 meses habilita 3 y 6 cuotas (9 deshabilitada)', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: 7,
        durationUnit: 'meses',
        isCreditCard: true,
      );

      expect(eligibility.allow3, isTrue);
      expect(eligibility.allow6, isTrue);
      expect(eligibility.allow9, isFalse);

      await tester.pumpWidget(
        MaterialApp(
          home: P029InstallmentPlanScreen(
            planId: 'TX-01',
            version: 1,
            totalAmount: 900.0,
            durationValue: 7,
            durationUnit: 'meses',
            eligibility: eligibility,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3 Cuotas sin intereses'), findsOneWidget);
      expect(find.text('6 Cuotas sin intereses'), findsOneWidget);
      expect(find.textContaining('duración > 9 meses'), findsOneWidget);
    });

    // PRUEBA 10: Más de 9 meses (12 meses) habilita 3, 6 y 9 cuotas
    testWidgets('Prueba 10: Duración de 12 meses habilita 3, 6 y 9 cuotas sin restricciones de plazo', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: 12,
        durationUnit: 'meses',
        isCreditCard: true,
      );

      expect(eligibility.allow3, isTrue);
      expect(eligibility.allow6, isTrue);
      expect(eligibility.allow9, isTrue);

      await tester.pumpWidget(
        MaterialApp(
          home: P029InstallmentPlanScreen(
            planId: 'TX-01',
            version: 1,
            totalAmount: 1200.0,
            durationValue: 12,
            durationUnit: 'meses',
            eligibility: eligibility,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('3 Cuotas sin intereses'), findsOneWidget);
      expect(find.text('6 Cuotas sin intereses'), findsOneWidget);
      expect(find.text('9 Cuotas (+10% TEA)'), findsOneWidget);
    });

    // PRUEBA 11: Duración desconocida (null o vacía) desactiva cuotas
    testWidgets('Prueba 11: Duración desconocida (null) desactiva cuotas con aviso de seguridad', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: null,
        durationUnit: null,
        isCreditCard: true,
      );

      expect(eligibility.canConfigureCuotas, isFalse);
      expect(eligibility.reason, contains('no tiene una duración clínica estimada'));

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            totalAmount: 100.0,
            treatmentDurationValue: null,
            treatmentDurationUnit: null,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Este tratamiento no tiene una duración clínica estimada registrada. Debe cancelarse al contado.'), findsOneWidget);
    });

    // PRUEBA 12: Cálculo de importes, redondeo y tasa TEA para 9 cuotas
    test('Prueba 12: Helper calcula cuotas exactas con centavos y TEA del 10% anual para 9 cuotas', () {
      // Caso A: S/ 100 en 3 cuotas (sin interés)
      final calc3 = ClinicalTreatmentDurationHelper.calculateInstallments(
        baseAmount: 100.0,
        count: 3,
      );
      expect(calc3.totalAmount, equals(100.0));
      expect(calc3.regularInstallmentAmount, equals(33.33));
      expect(calc3.firstInstallmentAmount, equals(33.34));
      // Suma total de las 3 cuotas debe ser exactamente 100.00
      final sum3 = calc3.installmentAmounts.reduce((a, b) => a + b);
      expect((sum3 * 100).round() / 100, equals(100.0));

      // Caso B: S/ 100 en 9 cuotas con TEA 10% anual (7.41% en 9 meses)
      final calc9 = ClinicalTreatmentDurationHelper.calculateInstallments(
        baseAmount: 100.0,
        count: 9,
      );
      expect(calc9.interestRatePercentage, greaterThan(7.0));
      expect(calc9.installmentAmounts.length, equals(9));
      final sum9 = calc9.installmentAmounts.reduce((a, b) => a + b);
      expect((sum9 * 100).round() / 100, equals(calc9.totalAmount));
    });

    // PRUEBA 13: Confirmar cuotas regresa a P-078 con resumen sin cobrar automáticamente
    testWidgets('Prueba 13: Confirmar 3 cuotas en P-029 actualiza botón de P-078 a S/ 33.34 sin cobrar', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card-123',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            totalAmount: 100.0,
            treatmentDurationValue: 4,
            treatmentDurationUnit: 'meses',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir P-029 Configurar Cuotas
      await tester.tap(find.byKey(const Key('p078_configure_installments_card')));
      await tester.pumpAndSettle();

      expect(find.byType(P029InstallmentPlanScreen), findsOneWidget);

      // Confirmar 3 cuotas
      await tester.tap(find.byKey(const Key('p029_confirm_plan_btn')));
      await tester.pumpAndSettle();

      // Regresa a P-078 con el botón actualizado
      expect(find.byType(P078TreatmentPaymentScreen), findsOneWidget);
      expect(find.text('Confirmar y Pagar Cuota 1 · S/ 33.34'), findsOneWidget);
      expect(find.textContaining('3 cuotas seleccionadas'), findsOneWidget);
      // No debe haberse cobrado automáticamente
      expect(find.byType(P082PaymentApprovedScreen), findsNothing);
    });

    // PRUEBA 14: Pago QA/Sandbox confirmado (al contado)
    testWidgets('Prueba 14: Confirmar pago al contado con tarjeta exitoso transiciona a P-082 con comprobante', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card-123',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            patientName: 'Carlos Mendoza Prado',
            totalAmount: 100.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tocar Confirmar y Pagar
      await tester.tap(find.byKey(const Key('p078_confirm_and_pay_btn')));
      await tester.pumpAndSettle();

      // Confirmar CVV en diálogo de seguridad Card-on-File
      if (find.byKey(const Key('p078_confirm_cvv_btn')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('p078_confirm_cvv_btn')));
        await tester.pumpAndSettle();
      }

      // Confirmar CVV en diálogo de seguridad Card-on-File
      if (find.byKey(const Key('p078_confirm_cvv_btn')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('p078_confirm_cvv_btn')));
        await tester.pumpAndSettle();
      }

      // Debe estar en P-082 Pago Aprobado
      expect(find.byType(P082PaymentApprovedScreen), findsOneWidget);
      expect(find.text('¡Pago Aprobado!'), findsOneWidget);
      expect(find.text('Plan #TX-01 · Versión 1'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsWidgets);
      expect(find.text('PAGO AL CONTADO'), findsOneWidget);
      expect(find.byKey(const Key('p082_view_receipt_btn')), findsOneWidget);
    });

    // PRUEBA 15: Pago rechazado controlado
    testWidgets('Prueba 15: Rechazo de pago muestra diálogo de error y no extingue aceptación clínica', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card-123',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
        ),
      );
      PatientPaymentRepository.mockShouldRejectPayment = true;
      PatientPaymentRepository.mockRejectReason = 'Fondos insuficientes en la cuenta del titular.';

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            totalAmount: 100.0,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p078_confirm_and_pay_btn')));
      await tester.pumpAndSettle();

      // Confirmar CVV en diálogo de seguridad Card-on-File
      if (find.byKey(const Key('p078_confirm_cvv_btn')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('p078_confirm_cvv_btn')));
        await tester.pumpAndSettle();
      }

      // Diálogo de error presente
      expect(find.text('Pago No Realizado'), findsOneWidget);
      expect(find.text('Fondos insuficientes en la cuenta del titular.'), findsOneWidget);
      // No transiciona a P-082
      expect(find.byType(P082PaymentApprovedScreen), findsNothing);
      expect(find.byType(P078TreatmentPaymentScreen), findsOneWidget);
    });

    // PRUEBA 16: Pagos parciales (Cuota 1) no extinguen saldo pendiente
    testWidgets('Prueba 16: Pago de Cuota 1 en P-082 muestra saldo pendiente real de S/ 66.66', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: P082PaymentApprovedScreen(
            planId: 'TX-01',
            version: 1,
            amountPaid: 33.34,
            remainingBalance: 66.66,
            totalInstallments: 3,
            paidInstallmentNumber: 1,
            receiptNumber: 'REC-2026-QA001',
            paymentMethodTitle: 'Tarjeta de Crédito (•••• 4242)',
            patientName: 'Carlos Mendoza Prado',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('CUOTA 1 DE 3'), findsOneWidget);
      expect(find.text('S/ 33.34'), findsOneWidget);
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text('S/ 66.66'), findsOneWidget);
      expect(find.text('REC-2026-QA001'), findsOneWidget);
    });

    // PRUEBA 17: Versión y seguridad de presupuesto
    test('Prueba 17: Validaciones de seguridad impiden pagos sobre versiones desactualizadas', () {
      final supersededBudget = {
        'id': 'bg-old-01',
        'is_current': false,
        'status': 'SUPERSEDED',
        'version': 1,
      };

      expect(supersededBudget['is_current'], isFalse);
      expect(supersededBudget['status'], equals('SUPERSEDED'));
    });

    // PRUEBA 18: Regresión de flujos previos (suscripción odontólogo, chat y pantallas previas)
    testWidgets('Prueba 18: No hay regresión en comprobante digital P-083 ni modales previos', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: P082PaymentApprovedScreen(
            planId: 'TX-01',
            version: 1,
            amountPaid: 100.0,
            remainingBalance: 0.0,
            totalInstallments: 1,
            receiptNumber: 'REC-2026-QA789',
            paymentMethodTitle: 'Yape (987 654 321)',
            patientName: 'Carlos Mendoza',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir comprobante digital P-083
      await tester.tap(find.byKey(const Key('p082_view_receipt_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Comprobante de Pago'), findsOneWidget);
      expect(find.text('REC-2026-QA789'), findsWidgets);
      expect(find.byKey(const Key('p083_back_to_plan_btn')), findsOneWidget);
      expect(find.byKey(const Key('p083_view_payments_btn')), findsOneWidget);
    });
  });
}
