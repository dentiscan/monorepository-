import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/presentation/p074_treatment_plan_document_screen.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/finances/presentation/p078_treatment_payment_screen.dart';
import 'package:frontend/features/finances/presentation/p083_payment_receipt_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    PatientPaymentRepository.setTestMode(true);
    PatientPaymentRepository.resetMocks();
  });

  group('DentiScan — Reutilización de Métodos, Múltiples Planes y Comprobante P-083', () {
    testWidgets('1. Tarjeta vinculada se reutiliza directamente sin solicitar re-registro y pide CVV puntual', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card-saved-1',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
          holder: 'CARLOS MENDOZA',
          expMonth: '12',
          expYear: '2028',
          status: 'ACTIVE',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'budget-pending-1',
            planId: 'tx-plan-001',
            version: 1,
            patientId: 'patient-qa-1',
            patientName: 'Carlos Mendoza',
            totalAmount: 150.00,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica tarjeta seleccionada con máscara
      expect(find.text('Visa •••• 4242'), findsOneWidget);

      // Al pulsar confirmar y pagar, solicita autorización puntual con CVV
      await tester.tap(find.byKey(const Key('p078_confirm_and_pay_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Autorizar Pago Seguro'), findsOneWidget);
      expect(find.byKey(const Key('p078_cvv_input')), findsOneWidget);
      expect(find.byKey(const Key('p078_confirm_cvv_btn')), findsOneWidget);

      // Confirmar CVV procede al cobro y abre pantalla aprobada
      await tester.tap(find.byKey(const Key('p078_confirm_cvv_btn')));
      await tester.pumpAndSettle();

      expect(find.text('¡Pago Aprobado!'), findsOneWidget);
    });

    testWidgets('2. Yape vinculado se reutiliza directamente sin solicitar re-registro y pide OTP puntual de 6 dígitos', (tester) async {
      PatientPaymentRepository.setMockState(
        yape: PatientPaymentMethod(
          id: 'yape-saved-1',
          type: 'YAPE',
          phoneNumber: '949 794 006',
          subtype: 'Autopago',
          status: 'ACTIVE',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'budget-pending-2',
            planId: 'tx-plan-002',
            version: 2,
            patientId: 'patient-qa-1',
            patientName: 'Carlos Mendoza',
            totalAmount: 80.00,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar Yape (sin forzar apertura de pantalla de vinculación)
      await tester.tap(find.byKey(const Key('p078_payment_method_yape')));
      await tester.pumpAndSettle();

      expect(find.text('Yape (949 794 006)'), findsOneWidget);

      // Al pulsar confirmar y pagar, solicita código dinámico OTP de 6 dígitos
      await tester.tap(find.byKey(const Key('p078_confirm_and_pay_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Autorizar Pago Yape'), findsOneWidget);
      expect(find.byKey(const Key('p078_yape_otp_input')), findsOneWidget);
      expect(find.byKey(const Key('p078_confirm_yape_otp_btn')), findsOneWidget);

      // Confirmar OTP procede al cobro y abre pantalla aprobada
      await tester.tap(find.byKey(const Key('p078_confirm_yape_otp_btn')));
      await tester.pumpAndSettle();

      expect(find.text('¡Pago Aprobado!'), findsOneWidget);
    });

    testWidgets('3. Presupuesto ya liquidado abre P-078 en modo consulta (saldo S/ 0.00, sin duplicación de pago)', (tester) async {
      // Mock de plan ya completado
      final repo = PatientPaymentRepository(isTest: true);

      // Crear plan liquidado
      final planRes = await repo.createInstallmentPlan(
        clinicId: 'clinic-1',
        budgetId: 'budget-liquidated-1',
        totalAmount: 200.00,
        numberOfInstallments: 1,
        budgetVersion: 3,
      );
      final plan = planRes['plan'] as PatientInstallmentPlan;

      // Pagar cuota completa
      await repo.payInstallment(
        installmentId: plan.installments.first.id,
        amount: 200.00,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'budget-liquidated-1',
            planId: 'tx-plan-003',
            version: 3,
            patientId: 'patient-qa-1',
            patientName: 'Carlos Mendoza',
            totalAmount: 200.00,
            paymentRepository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Modo consulta activo
      expect(find.byKey(const Key('p078_already_paid_title')), findsOneWidget);
      expect(find.text('¡Tratamiento Pagado!'), findsOneWidget);
      expect(find.text('S/ 0.00'), findsOneWidget);
      expect(find.text('PAGADO'), findsWidgets);

      // Botón inferior de pago NO existe (evita pagos duplicados)
      expect(find.byKey(const Key('p078_confirm_and_pay_btn')), findsNothing);

      // Botones de consulta presentes
      expect(find.byKey(const Key('p078_view_receipt_btn')), findsOneWidget);
      expect(find.byKey(const Key('p078_view_plan_btn')), findsOneWidget);
      expect(find.byKey(const Key('p078_back_to_chat_btn')), findsOneWidget);
    });

    testWidgets('4. Comprobante digital P-083 contiene «Volver al plan» y «Ver pagos» sin desbordes de texto', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: P083PaymentReceiptModal(
              planId: 'tx-plan-004',
              budgetId: 'budget-004',
              version: 1,
              amountPaid: 350.00,
              remainingBalance: 0.0,
              receiptNumber: 'REC-2026-QA123',
              paymentMethodTitle: 'Tarjeta Visa •••• 4242',
              patientName: 'Carlos Mendoza',
              clinicName: 'Clínica Dental DentiScan',
              items: const [
                {'name': 'Endodoncia Unirradicular Pieza 14'},
                {'name': 'Restauración con Resina Compuesta Pieza 15'},
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Elementos del comprobante digital
      expect(find.text('Comprobante de Pago'), findsOneWidget);
      expect(find.text('REC-2026-QA123'), findsWidgets);
      expect(find.text('S/ 350.00'), findsWidgets);
      expect(find.text('PAGO AL CONTADO'), findsOneWidget);
      expect(find.text('Pago Aprobado (Simulación QA)'), findsOneWidget);

      // Botones de acción Figma
      expect(find.byKey(const Key('p083_back_to_plan_btn')), findsOneWidget);
      expect(find.byKey(const Key('p083_view_payments_btn')), findsOneWidget);

      // Verificar que «Volver al plan» abre P-074 en modo consulta
      await tester.tap(find.byKey(const Key('p083_back_to_plan_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(P074TreatmentPlanScreen), findsOneWidget);
      // En modo consulta no existe botón "Revisar y aceptar"
      expect(find.text('Revisar y aceptar'), findsNothing);
      expect(find.text('Volver al chat'), findsOneWidget);
    });
  });
}
