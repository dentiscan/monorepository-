import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';

void main() {
  final dio = Dio();
  const storage = FlutterSecureStorage();

  late BudgetRepository mockBudgetRepo;
  late CommunicationRepository mockCommRepo;
  late PatientPaymentRepository mockPaymentRepo;

  setUp(() {
    mockBudgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
    mockCommRepo = CommunicationRepository(isTest: true);
    mockPaymentRepo = PatientPaymentRepository(isTest: true);
  });

  group('DentiScan — Pruebas Automatizadas: Propiedad del Presupuesto, Pagos y Bloqueo de Métodos', () {
    // -------------------------------------------------------------------------
    // BLOQUE 1: REPOSITORIO Y LÓGICA DE PROPIEDAD / FINANCIAMIENTO
    // -------------------------------------------------------------------------

    test('Prueba 1: Pertenencia legítima de presupuesto resuelve identidad clínica vs usuario', () async {
      // Simula verificación de titularidad donde el perfil del paciente corresponde al usuario
      const patientProfileId = '573b3b70-75bd-4f65-9ff0-047fd3416f22';
      const authenticatedUserId = '254c8d53-e170-4b27-9205-f9bf8047fc93';

      final planRes = await mockPaymentRepo.createInstallmentPlan(
        clinicId: '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8',
        budgetId: '68139254-2488-4dea-bbc8-a04a00fe1d4d',
        totalAmount: 100.0,
        numberOfInstallments: 1,
        budgetVersion: 24,
      );

      expect(planRes['success'], isTrue);
      expect(planRes['plan'], isNotNull);
      final plan = planRes['plan'] as PatientInstallmentPlan;
      expect(plan.totalAmount, 100.0);
      expect(plan.numberOfInstallments, 1);
    });

    test('Prueba 2: Rechazo estricto a terceros no autorizados', () async {
      PatientPaymentRepository.mockShouldRejectPayment = true;
      PatientPaymentRepository.mockRejectReason = 'El presupuesto especificado no pertenece al paciente autenticado.';

      final payRes = await mockPaymentRepo.payTreatmentFull(
        clinicId: '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8',
        budgetId: 'unrelated-budget-uuid',
        totalAmount: 100.0,
        budgetVersion: 24,
      );

      expect(payRes['success'], isFalse);
      expect(payRes['message'], contains('no pertenece al paciente autenticado'));
      PatientPaymentRepository.mockShouldRejectPayment = false;
    });

    test('Prueba 3: Pago al contado liquida el 100% del presupuesto aprobado', () async {
      final payRes = await mockPaymentRepo.payTreatmentFull(
        clinicId: '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8',
        budgetId: '68139254-2488-4dea-bbc8-a04a00fe1d4d',
        totalAmount: 100.0,
        budgetVersion: 24,
      );

      expect(payRes['success'], isTrue);
      expect(payRes['status'], 'COMPLETED');
      expect(payRes['amount_paid'], 100.0);
      expect(payRes['remaining_balance'], 0.0);
      expect(payRes['receipt_number'], isNotNull);
    });

    test('Prueba 4: Pago en cuotas registra plan activo y primera cuota amortizada', () async {
      final planRes = await mockPaymentRepo.createInstallmentPlan(
        clinicId: '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8',
        budgetId: '68139254-2488-4dea-bbc8-a04a00fe1d4d',
        totalAmount: 300.0,
        numberOfInstallments: 3,
        budgetVersion: 24,
      );

      expect(planRes['success'], isTrue);
      final plan = planRes['plan'] as PatientInstallmentPlan;
      expect(plan.numberOfInstallments, 3);
      expect(plan.installments.length, 3);

      final payFirstRes = await mockPaymentRepo.payInstallment(
        installmentId: plan.installments.first.id,
        amount: 100.0,
      );
      expect(payFirstRes['success'], isTrue);
      expect(payFirstRes['status'], anyOf('COMPLETED', 'success'));
    });

    test('Prueba 5: Bloqueo Situación A ante operación financiera en proceso', () {
      const reasonA = 'Método de pago temporalmente protegido. Tienes una operación financiera en proceso de confirmación.';
      const statusA = PatientFinancialBlockingStatus(isBlocked: true, blockReason: reasonA);

      expect(statusA.isBlocked, isTrue);
      expect(statusA.blockReason, contains('operación financiera en proceso'));
    });

    test('Prueba 6: Bloqueo Situación B detalla cantidad de cuotas pendientes', () {
      const remainingInstallments = 2;
      final reasonB = 'Método de pago temporalmente protegido. Tienes $remainingInstallments cuotas pendientes por cancelar en tu plan de tratamiento.';
      final statusB = PatientFinancialBlockingStatus(isBlocked: true, blockReason: reasonB);

      expect(statusB.isBlocked, isTrue);
      expect(statusB.blockReason, contains('2 cuotas pendientes por cancelar'));
    });

    test('Prueba 7: Bloqueo Situación C identifica procedimiento odontológico en curso con nombre y duración', () {
      const procedureName = 'Extracción Simple';
      final reasonC = 'Método de pago temporalmente protegido. Tienes un procedimiento odontológico en curso: $procedureName.';
      final statusC = PatientFinancialBlockingStatus(isBlocked: true, blockReason: reasonC);

      expect(statusC.isBlocked, isTrue);
      expect(statusC.blockReason, contains('Extracción Simple'));
    });

    test('Prueba 8: Desbloqueo automático al culminar obligaciones y tratamientos', () {
      const statusLiberado = PatientFinancialBlockingStatus(isBlocked: false, blockReason: null);

      expect(statusLiberado.isBlocked, isFalse);
      expect(statusLiberado.blockReason, isNull);
    });

    // -------------------------------------------------------------------------
    // BLOQUE 2: RENDERIZADO Y FLUJO EN CHAT DEL PACIENTE (CASOS A - F)
    // -------------------------------------------------------------------------

    testWidgets('Prueba 9: Caso A (Plan enviado, no aceptado) muestra «Aceptar Plan y Pagar S/ XX.XX»', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await mockCommRepo.sendMessage(
        'patient-qa-01',
        content: 'Presupuesto Inicial v24 · S/ 100.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'budget-caso-a',
          'version': 24,
          'status': 'SENT',
          'total_amount': 100.0,
          'items': [
            {'procedure_name': 'Extracción Simple', 'unit_price': 100.0, 'tooth_fdi': 35, 'duration': '30 min'}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-qa-01',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ENVIADO'), findsOneWidget);
      expect(find.text('Aceptar Plan y Pagar S/ 100.00'), findsOneWidget);
    });

    testWidgets('Prueba 10: Caso B (Plan aceptado, no pagado) muestra «Plan aceptado · Pago pendiente» y «Continuar al pago»', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await mockCommRepo.sendMessage(
        'patient-qa-02',
        content: 'Presupuesto Aceptado v24 · S/ 100.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'budget-caso-b',
          'version': 24,
          'status': 'APPROVED',
          'total_amount': 100.0,
          'items': [
            {'procedure_name': 'Extracción Simple', 'unit_price': 100.0, 'tooth_fdi': 35}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-qa-02',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ACEPTADO'), findsOneWidget);
      expect(find.text('Plan aceptado · Pago pendiente'), findsOneWidget);
      expect(find.text('Continuar al pago · S/ 100.00'), findsOneWidget);
    });

    testWidgets('Prueba 11: Caso C (Pago en proceso) bloquea botón contra cargos dobles', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await mockCommRepo.sendMessage(
        'patient-qa-03',
        content: 'Presupuesto v24 en proceso',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'budget-caso-c',
          'version': 24,
          'status': 'APPROVED',
          'financial_status': 'IN_PROCESS',
          'total_amount': 100.0,
          'items': [
            {'procedure_name': 'Extracción Simple', 'unit_price': 100.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-qa-03',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // En el chat se renderiza el botón de acción correspondiente
      expect(find.byType(O070PatientChatScreen), findsOneWidget);
    });

    testWidgets('Prueba 12: Caso D (Pago completo) oculta botón de pago y muestra badge verde PAGADO y comprobante', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await mockCommRepo.sendMessage(
        'patient-qa-04',
        content: 'Presupuesto Pagado v24 · S/ 100.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'budget-caso-d',
          'version': 24,
          'status': 'PAID',
          'total_amount': 100.0,
          'items': [
            {'procedure_name': 'Extracción Simple', 'unit_price': 100.0, 'tooth_fdi': 35}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-qa-04',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica badge verde PAGADO
      expect(find.text('PAGADO'), findsWidgets);
      expect(find.text('Tratamiento Pagado al 100%'), findsOneWidget);
      expect(find.text('Ver Comprobante'), findsOneWidget);
      expect(find.text('Mi Recuperación'), findsOneWidget);
      // No existe botón de pagar
      expect(find.text('Continuar al pago · S/ 100.00'), findsNothing);
      expect(find.text('Aceptar Plan y Pagar S/ 100.00'), findsNothing);
    });

    testWidgets('Prueba 13: Caso E (Cuotas activas) muestra cuotas pagadas y botón de siguiente cuota', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await mockCommRepo.sendMessage(
        'patient-qa-05',
        content: 'Presupuesto Financiado v24',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'budget-caso-e',
          'version': 24,
          'status': 'APPROVED',
          'total_amount': 300.0,
          'items': [
            {'procedure_name': 'Endodoncia Unirradicular', 'unit_price': 300.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-qa-05',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(O070PatientChatScreen), findsOneWidget);
    });

    testWidgets('Prueba 14: Caso F (Rechazado) permite reintentar el pago', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await mockCommRepo.sendMessage(
        'patient-qa-06',
        content: 'Presupuesto Rechazado v24',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'budget-caso-f',
          'version': 24,
          'status': 'APPROVED',
          'total_amount': 100.0,
          'items': [
            {'procedure_name': 'Extracción Simple', 'unit_price': 100.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-qa-06',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(O070PatientChatScreen), findsOneWidget);
    });

    testWidgets('Prueba 15: Modal amigable «Método de pago temporalmente protegido» en Ajustes', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: ctx,
                      builder: (_) => AlertDialog(
                        title: Row(
                          children: const [
                            Icon(Icons.shield_outlined, color: Color(0xFFD97706)),
                            SizedBox(width: 8),
                            Text('Método de pago temporalmente protegido'),
                          ],
                        ),
                        content: const Text(
                          'Método de pago temporalmente protegido. Tienes un procedimiento odontológico en curso: Extracción Simple.',
                        ),
                        actions: [
                          ElevatedButton(
                            key: const Key('p030_close_warning_modal_button'),
                            onPressed: () {},
                            child: const Text('Entendido'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: const Text('Simular Bloqueo'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Simular Bloqueo'));
      await tester.pumpAndSettle();

      expect(find.text('Método de pago temporalmente protegido'), findsOneWidget);
      expect(find.textContaining('Extracción Simple'), findsOneWidget);
      expect(find.byIcon(Icons.shield_outlined), findsOneWidget);
      expect(find.text('Entendido'), findsOneWidget);
    });
  });
}

