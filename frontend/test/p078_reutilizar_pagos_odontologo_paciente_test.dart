import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/subscriptions/presentation/o042_add_card_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o041_link_yape_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o086_payment_unauthorized_screen.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/finances/presentation/p078_treatment_payment_screen.dart';
import 'package:frontend/features/finances/presentation/p029_installment_plan_screen.dart';
import 'package:frontend/features/finances/presentation/p082_payment_approved_screen.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/finances/data/clinical_duration_helper.dart';

void _setMobileViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() => tester.view.resetPhysicalSize());
}

void main() {
  setUp(() {
    PatientPaymentRepository.setTestMode(true);
    PatientPaymentRepository.resetMocks();
  });

  tearDown(() {
    PatientPaymentRepository.resetMocks();
  });

  group('DentiScan — Reutilización Integral de Pagos Odontólogo a Paciente y Cuotas P-029', () {
    // =========================================================================
    // PARTE 1: FLUJO DEL PACIENTE (PRUEBAS 1 A 16)
    // =========================================================================

    // PRUEBA 1: Vincular tarjeta con escenarios QA del odontólogo (4111...4242)
    testWidgets('Prueba 1: Vincular tarjeta con escenarios QA del odontólogo (4111...4242) para paciente', (tester) async {
      _setMobileViewport(tester);
      Map<String, dynamic>? linkedCardData;

      await tester.pumpWidget(
        MaterialApp(
          home: O042AddCardScreen(
            isPatient: true,
            patientName: 'Carlos Mendoza Prado',
            treatmentAmount: 100.0,
            planTitle: 'Plan #TX-01 · Versión 1',
            onCardLinked: (card) => linkedCardData = card,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que NO muestra valores estáticos del odontólogo
      expect(find.text('Dr. Agustin Paredes'), findsNothing);
      expect(find.text('Vincular Tarjeta y Pagar S/ 89.00'), findsNothing);
      expect(find.text('Guardar tarjeta para futuras renovaciones mensuales'), findsNothing);

      // Verificar datos dinámicos del paciente
      expect(find.text('Agregar Tarjeta'), findsOneWidget);
      expect(find.text('Guardar tarjeta para pagos del tratamiento'), findsOneWidget);
      expect(find.text('CARLOS MENDOZA PRADO'), findsWidgets);
      expect(find.byKey(const Key('link_card_button')), findsOneWidget);

      // Enviar formulario (por defecto tiene 4111 1111 1111 4242)
      await tester.tap(find.byKey(const Key('link_card_button')));
      await tester.pumpAndSettle();

      expect(linkedCardData, isNotNull);
      expect(linkedCardData!['last_four'], '4242');
      expect(linkedCardData!['brand'], 'Visa');
    });

    // PRUEBA 2: Simular tarjeta rechazada (terminación 0002 o titular declined)
    testWidgets('Prueba 2: Simular tarjeta rechazada (terminación 0002 o titular declined) mostrando O-086 adaptado', (tester) async {
      _setMobileViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: O042AddCardScreen(
            isPatient: true,
            patientName: 'Carlos Mendoza Prado',
            treatmentAmount: 150.0,
            planTitle: 'Plan #TX-02 · Versión 1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ingresar tarjeta terminada en 0002
      await tester.enterText(find.byKey(const Key('card_number_input')), '4111 1111 1111 0002');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('link_card_button')));
      await tester.pumpAndSettle();

      // Debe haber transicionado a O-086 adaptado para el paciente
      expect(find.byType(O086PaymentUnauthorizedScreen), findsOneWidget);
      expect(find.text('Pago no autorizado'), findsWidgets);
      expect(find.text('Tratamiento'), findsOneWidget);
      expect(find.text('Plan #TX-02 · Versión 1'), findsOneWidget);
      expect(find.text('S/ 150.00'), findsOneWidget);
      expect(find.byKey(const Key('retry_payment_button')), findsOneWidget);
      expect(find.byKey(const Key('change_method_button')), findsOneWidget);
    });

    // PRUEBA 3: Vincular Yape con reglas QA (número de 9 dígitos + código de 6 dígitos)
    testWidgets('Prueba 3: Vincular Yape con reglas QA (número + código de 6 dígitos) para paciente', (tester) async {
      _setMobileViewport(tester);
      Map<String, dynamic>? linkedYapeData;

      await tester.pumpWidget(
        MaterialApp(
          home: O041LinkYapeScreen(
            isPatient: true,
            patientName: 'Carlos Mendoza Prado',
            treatmentAmount: 100.0,
            planTitle: 'Plan #TX-01 · Versión 1',
            onYapeLinked: (yape) => linkedYapeData = yape,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Vincular Yape'), findsOneWidget);
      expect(find.text('Autopago con Yape'), findsOneWidget);
      expect(find.text('¿Cómo obtengo mi Código de Aprobación?'), findsOneWidget);

      // Ingresar código de aprobación válido de 6 dígitos
      await tester.enterText(find.byKey(const Key('yape_approval_code_input')), '654321');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('validate_and_link_yape_button')));
      await tester.pumpAndSettle();

      expect(linkedYapeData, isNotNull);
      expect(linkedYapeData!['approval_code'], '654321');
      expect(linkedYapeData!['type'], 'Autopago');
    });

    // PRUEBA 4: Simular código Yape incorrecto (000000) mostrando O-086 adaptado
    testWidgets('Prueba 4: Simular código Yape incorrecto (000000) mostrando O-086 adaptado', (tester) async {
      _setMobileViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: O041LinkYapeScreen(
            isPatient: true,
            patientName: 'Carlos Mendoza Prado',
            treatmentAmount: 200.0,
            planTitle: 'Plan #TX-01 · Versión 1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ingresar código 000000 de rechazo controlado
      await tester.enterText(find.byKey(const Key('yape_approval_code_input')), '000000');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('validate_and_link_yape_button')));
      await tester.pumpAndSettle();

      // Debe abrir O-086 adaptado
      expect(find.byType(O086PaymentUnauthorizedScreen), findsOneWidget);
      expect(find.text('Pago no autorizado'), findsWidgets);
      expect(find.text('Tratamiento'), findsOneWidget);
      expect(find.text('S/ 200.00'), findsOneWidget);
      expect(find.textContaining('Yape'), findsWidgets);
    });

    // PRUEBA 5: Confirmar pago de tratamiento con tarjeta
    testWidgets('Prueba 5: Confirmar pago de tratamiento con tarjeta en P-078', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card-qa-1',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
          holder: 'Carlos Mendoza Prado',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-01',
            patientName: 'Carlos Mendoza Prado',
            totalAmount: 100.0,
            procedureCount: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Visa •••• 4242'), findsOneWidget);
      await tester.tap(find.byKey(const Key('p078_confirm_and_pay_btn')));
      await tester.pumpAndSettle();

      // Transiciona a P-082
      expect(find.byType(P082PaymentApprovedScreen), findsOneWidget);
      expect(find.text('¡Pago Aprobado!'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsWidgets);
      expect(find.text('PAGO AL CONTADO'), findsOneWidget);
    });

    // PRUEBA 6: Confirmar pago con Yape (al contado)
    testWidgets('Prueba 6: Confirmar pago con Yape (al contado)', (tester) async {
      PatientPaymentRepository.setMockState(
        yape: PatientPaymentMethod(
          id: 'yape-qa-1',
          type: 'YAPE',
          phoneNumber: '987 654 321',
          subtype: 'Autopago',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: P078TreatmentPaymentScreen(
            budgetId: 'bg-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-01',
            patientName: 'Carlos Mendoza Prado',
            totalAmount: 85.0,
            procedureCount: 1,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar método Yape
      await tester.tap(find.byKey(const Key('p078_payment_method_yape')));
      await tester.pumpAndSettle();

      expect(find.text('Yape (987 654 321)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('p078_confirm_and_pay_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(P082PaymentApprovedScreen), findsOneWidget);
      expect(find.text('¡Pago Aprobado!'), findsOneWidget);
      expect(find.text('S/ 85.00'), findsWidgets);
      expect(find.text('PAGO AL CONTADO'), findsOneWidget);
    });

    // PRUEBA 7: Mostrar resultado aprobado (P-082) con datos del tratamiento
    testWidgets('Prueba 7: Mostrar resultado aprobado en P-082 con desglose exacto', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: P082PaymentApprovedScreen(
            planId: 'TX-01',
            version: 1,
            amountPaid: 100.0,
            remainingBalance: 0.0,
            totalInstallments: 1,
            paidInstallmentNumber: 1,
            receiptNumber: 'B001-00042',
            paymentMethodTitle: 'Tarjeta Visa •••• 4242',
            patientName: 'Carlos Mendoza Prado',
            clinicName: 'Clínica Odontológica DentiScan',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('¡Pago Aprobado!'), findsOneWidget);
      expect(find.text('Plan #TX-01 · Versión 1'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsWidgets);
      expect(find.text('B001-00042'), findsOneWidget);
      expect(find.text('Tarjeta Visa •••• 4242'), findsOneWidget);
      expect(find.text('Clínica Odontológica DentiScan'), findsOneWidget);
      expect(find.text('S/ 0.00 (Totalmente cancelado)'), findsOneWidget);
      expect(find.byKey(const Key('p082_view_receipt_btn')), findsOneWidget);
      expect(find.byKey(const Key('p082_back_to_home_btn')), findsOneWidget);
    });

    // PRUEBA 8: Mostrar resultado rechazado en O-086 con botones «Reintentar pago» y «Cambiar método»
    testWidgets('Prueba 8: Mostrar resultado rechazado en O-086 con Reintentar pago y Cambiar método', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O086PaymentUnauthorizedScreen(
            data: {
              'is_patient': true,
              'concept': 'Plan #TX-01 · Versión 1',
              'amount_soles': '100.00',
              'method': 'Tarjeta (•••• 0002)',
              'error_message': 'La entidad bancaria rechazó la transacción (DECLINED).',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pago no autorizado'), findsWidgets);
      expect(find.text('Plan #TX-01 · Versión 1'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsOneWidget);
      expect(find.text('Tarjeta (•••• 0002)'), findsOneWidget);
      expect(find.byKey(const Key('retry_payment_button')), findsOneWidget);
      expect(find.byKey(const Key('change_method_button')), findsOneWidget);
    });

    // PRUEBA 9: Consultar comprobante digital (P-083 modal en P-082)
    testWidgets('Prueba 9: Consultar comprobante digital desde P-082', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: P082PaymentApprovedScreen(
            planId: 'TX-01',
            version: 1,
            amountPaid: 100.0,
            remainingBalance: 0.0,
            receiptNumber: 'B001-00042',
            paymentMethodTitle: 'Tarjeta Visa •••• 4242',
            patientName: 'Carlos Mendoza Prado',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar Ver Comprobante Digital
      await tester.tap(find.byKey(const Key('p082_view_receipt_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Comprobante Electrónico'), findsOneWidget);
      expect(find.textContaining('B001-00042'), findsWidgets);
      expect(find.textContaining('Carlos Mendoza Prado'), findsWidgets);
    });

    // PRUEBA 10: Consultar historial de pagos del paciente
    testWidgets('Prueba 10: Consultar historial de pagos en el repositorio', (tester) async {
      final repo = PatientPaymentRepository();
      final res = await repo.getPaymentHistory();

      expect(res, isNotNull);
      expect(res.containsKey('payments'), isTrue);
      final payments = res['payments'] as List;
      expect(payments.isNotEmpty, isTrue);
      expect(payments.first['receipt_number'], isNotNull);
    });

    // PRUEBA 11: Mostrar métodos guardados en formato enmascarado
    testWidgets('Prueba 11: Mostrar métodos guardados en formato enmascarado', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card-1',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
          holder: 'Carlos Mendoza',
        ),
        yape: PatientPaymentMethod(
          id: 'yape-1',
          type: 'YAPE',
          phoneNumber: '987 654 321',
        ),
      );

      final methods = await PatientPaymentRepository().fetchPaymentMethods();
      final list = methods['methods'] as List<PatientPaymentMethod>;

      expect(list.length, 2);
      expect(list.any((m) => m.lastFour == '4242'), isTrue);
      expect(list.any((m) => m.phoneNumber == '987 654 321'), isTrue);
    });

    // PRUEBA 12: Eliminar un método de pago cuando no existan pagos ni cuotas activas
    testWidgets('Prueba 12: Eliminar método de pago sin cuotas activas', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(id: 'c-1', type: 'TARJETA', lastFour: '4242'),
        isBlocked: false,
      );

      final repo = PatientPaymentRepository();
      final res = await repo.deletePaymentMethod(methodId: 'c-1', isCard: true);

      expect(res['success'], isTrue);
      final after = await repo.fetchPaymentMethods();
      expect((after['methods'] as List).isEmpty, isTrue);
    });

    // PRUEBA 13: Bloquear eliminación de método cuando existan cuotas pendientes
    testWidgets('Prueba 13: Bloquear eliminación de método con cuotas activas', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(id: 'c-1', type: 'TARJETA', lastFour: '4242'),
        isBlocked: true,
        blockReason: 'Tienes 2 cuotas pendientes de pago en tu tratamiento.',
      );

      final repo = PatientPaymentRepository();
      final res = await repo.deletePaymentMethod(methodId: 'c-1', isCard: true);

      expect(res['success'], isFalse);
      expect(res['message'], contains('cuotas'));
    });

    // PRUEBA 14: Reemplazar método de pago (actualizar tarjeta)
    testWidgets('Prueba 14: Reemplazar método de pago de forma segura', (tester) async {
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(id: 'c-old', type: 'TARJETA', lastFour: '1111'),
      );

      await PatientPaymentRepository.saveLinkedCardLocally({
        'id': 'c-new',
        'last_four': '4242',
        'brand': 'Visa',
        'holder': 'Carlos Mendoza Prado',
      });

      final methods = await PatientPaymentRepository().fetchPaymentMethods();
      final card = (methods['methods'] as List<PatientPaymentMethod>).firstWhere((m) => m.isCard);
      expect(card.lastFour, '4242');
    });

    // PRUEBA 15: Verificar persistencia de métodos guardados
    testWidgets('Prueba 15: Verificar persistencia de métodos guardados', (tester) async {
      await PatientPaymentRepository.saveLinkedCardLocally({
        'brand': 'Mastercard',
        'last_four': '8888',
        'holder': 'Carlos Mendoza Prado',
      });
      await PatientPaymentRepository.saveLinkedYapeLocally({
        'phone_number': '999 888 777',
      });

      final methods = await PatientPaymentRepository().fetchPaymentMethods();
      expect(methods['has_card'], isTrue);
      expect(methods['has_yape'], isTrue);
    });

    // PRUEBA 16: Verificar aislamiento de datos entre paciente y odontólogo
    testWidgets('Prueba 16: Verificar aislamiento de datos entre paciente y odontólogo', (tester) async {
      // Paciente guarda tarjeta
      await PatientPaymentRepository.saveLinkedCardLocally({
        'brand': 'Visa',
        'last_four': '9999',
        'holder': 'Paciente Juan',
      });

      // Odontólogo mantiene su estado de suscripción independiente
      SubscriptionRepository.saveLinkedCard({
        'brand': 'Visa',
        'last_four': '4242',
        'holder': 'Dr. Valentin Paredes',
      });

      final patientMethods = await PatientPaymentRepository().fetchPaymentMethods();
      final patientCard = (patientMethods['methods'] as List<PatientPaymentMethod>).firstWhere((m) => m.isCard);

      expect(patientCard.lastFour, '9999');
      expect(SubscriptionRepository.getLinkedCard()?['last_four'], '4242');
      expect(SubscriptionRepository.getLinkedCard()?['holder'], 'Dr. Valentin Paredes');
    });

    // =========================================================================
    // PARTE 2: PAGO EN CUOTAS P-029 (PRUEBAS 17 A 25)
    // =========================================================================

    // PRUEBA 17: Tratamiento corto (ej. 1 día / 30 min): sin cuotas disponibles
    testWidgets('Prueba 17: Tratamiento corto (30 min) no permite cuotas (solo al contado)', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: 30,
        durationUnit: 'minutos',
        isCreditCard: true,
      );

      expect(eligibility.canConfigureCuotas, isFalse);
      expect(eligibility.allowedInstallments, isEmpty);
      expect(eligibility.reasonMessage, contains('contado'));
    });

    // PRUEBA 18: Tratamiento de 4 meses: solo 3 cuotas disponibles
    testWidgets('Prueba 18: Tratamiento de 4 meses habilita únicamente 3 cuotas', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: 4,
        durationUnit: 'meses',
        isCreditCard: true,
      );

      expect(eligibility.canConfigureCuotas, isTrue);
      expect(eligibility.allowedInstallments, [3]);
    });

    // PRUEBA 19: Tratamiento de 7 meses: 3 o 6 cuotas disponibles
    testWidgets('Prueba 19: Tratamiento de 7 meses habilita 3 y 6 cuotas', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: 7,
        durationUnit: 'meses',
        isCreditCard: true,
      );

      expect(eligibility.canConfigureCuotas, isTrue);
      expect(eligibility.allowedInstallments, [3, 6]);
    });

    // PRUEBA 20: Tratamiento de 10 meses: 3, 6 o 9 cuotas disponibles
    testWidgets('Prueba 20: Tratamiento de 10 meses habilita 3, 6 y 9 cuotas', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: 10,
        durationUnit: 'meses',
        isCreditCard: true,
      );

      expect(eligibility.canConfigureCuotas, isTrue);
      expect(eligibility.allowedInstallments, [3, 6, 9]);
    });

    // PRUEBA 21: Yape seleccionado: cuotas deshabilitadas
    testWidgets('Prueba 21: Yape seleccionado deshabilita cuotas inmediatamente', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: 12,
        durationUnit: 'meses',
        isCreditCard: false, // Yape
      );

      expect(eligibility.canConfigureCuotas, isFalse);
      expect(eligibility.reasonMessage.toLowerCase(), contains('tarjeta de crédito'));
    });

    // PRUEBA 22: Duración desconocida (null): cuotas deshabilitadas
    testWidgets('Prueba 22: Duración desconocida (null) deshabilita cuotas', (tester) async {
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: null,
        durationUnit: null,
        isCreditCard: true,
      );

      expect(eligibility.canConfigureCuotas, isFalse);
      expect(eligibility.reasonMessage.toLowerCase(), contains('duración clínica'));
    });

    // PRUEBA 23: Cálculo de centavos exactos (100 / 3 = 33.34 + 33.33 + 33.33)
    testWidgets('Prueba 23: Cálculo de centavos exactos sin drift (100 / 3 = 33.34 + 33.33 + 33.33)', (tester) async {
      final result = ClinicalTreatmentDurationHelper.calculateInstallments(
        totalAmount: 100.0,
        installmentCount: 3,
      );

      expect(result.firstInstallmentAmount, 33.34);
      expect(result.regularInstallmentAmount, 33.33);

      final totalSum = result.schedule.fold<double>(0.0, (acc, inst) => acc + inst);
      expect(double.parse(totalSum.toStringAsFixed(2)), 100.0);
    });

    // PRUEBA 24: Primera cuota pagada sin liquidar todo el plan (S/ 33.34 pagado, S/ 66.66 saldo)
    testWidgets('Prueba 24: Primera cuota pagada refleja saldo pendiente real de S/ 66.66', (tester) async {
      final calc = ClinicalTreatmentDurationHelper.calculateInstallments(
        totalAmount: 100.0,
        installmentCount: 3,
      );
      final remaining = calc.totalAmount - calc.firstInstallmentAmount;

      expect(calc.firstInstallmentAmount, 33.34);
      expect(double.parse(remaining.toStringAsFixed(2)), 66.66);
    });

    // PRUEBA 25: Saldo restante y cuotas pendientes visibles en P-082
    testWidgets('Prueba 25: Saldo restante y cuotas pendientes visibles en resultado P-082', (tester) async {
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
            paymentMethodTitle: 'Tarjeta Visa •••• 4242',
            patientName: 'Carlos Mendoza Prado',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('CUOTA 1 DE 3'), findsOneWidget);
      expect(find.text('S/ 33.34'), findsOneWidget);
      expect(find.text('S/ 66.66'), findsOneWidget);
      expect(find.text('Cuotas restantes'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('Próximo vencimiento'), findsOneWidget);
    });
  });
}
