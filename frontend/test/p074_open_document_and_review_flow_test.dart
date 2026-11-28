import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/presentation/p064_treatment_accepted_modal.dart';
import 'package:frontend/features/communications/presentation/p065_outdated_plan_modal.dart';
import 'package:frontend/features/communications/presentation/p074_treatment_plan_document_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';

void main() {
  final dio = Dio();
  const storage = FlutterSecureStorage();

  late BudgetRepository mockBudgetRepo;
  late CommunicationRepository mockCommRepo;

  setUp(() {
    CommunicationRepository.resetMocks();
    mockBudgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
    mockCommRepo = CommunicationRepository(isTest: true);
  });

  group('DentiScan — Flujo P-075 (Revisión) con «Abrir documento» y Pantalla P-074 (Figma EXPORTACIONES)', () {
    testWidgets('Prueba 1, 2 y 3: Modal Revisión presenta tres botones y «Abrir documento» despliega P-074 con datos reales', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // 1. Crear presupuesto en mock repo con 2 tratamientos (uno general y uno dental)
      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-p074-01',
        title: 'Plan Integral de Restauración',
        treatmentDurationValue: 45,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'it-1',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 80.0,
            subtotal: 80.0,
          ),
          BudgetItemModel(
            id: 'it-2',
            procedureName: 'Extracción Simple',
            toothNumber: 35,
            unitPrice: 100.0,
            subtotal: 100.0,
          ),
        ],
      );
      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      final sentMsg = await mockCommRepo.sendMessage(
        'patient-p074-01',
        content: 'Presupuesto Final (v1) · S/ 180.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'plan_id': sentBudget.planId,
          'title': sentBudget.title,
          'version': sentBudget.version,
          'patient_id': 'patient-p074-01',
          'status': 'SENT',
          'currency': 'PEN',
          'total_amount': 180.0,
          'subtotal': 180.0,
          'created_at': '2026-11-07T05:30:00Z',
          'sent_at': '2026-11-07T05:30:00Z',
          'is_current': true,
          'items': [
            {
              'id': 'it-1',
              'procedure_name': 'Profilaxis Profunda',
              'unit_price': 80.0,
              'duration': '15 minutos',
              'is_general_service': true,
            },
            {
              'id': 'it-2',
              'procedure_name': 'Extracción Simple',
              'tooth_fdi': 35,
              'severity': 'D1',
              'unit_price': 100.0,
              'duration': '30 minutos',
              'notes': 'Pieza con movilidad leve',
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-p074-01',
              patientName: 'Ana Lucía Morales',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Abrir modal de revisión
      final acceptBtn = find.byKey(Key('p081_accept_and_pay_btn_${sentMsg.id}'));
      expect(acceptBtn, findsOneWidget);
      await tester.tap(acceptBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // PRUEBA 1: Verificar que el modal presenta exactamente tres acciones
      expect(find.text('Revisión del Plan Vigente'), findsOneWidget);
      expect(find.byKey(const Key('p081_confirm_acceptance_btn')), findsOneWidget);
      expect(find.byKey(const Key('p075_open_document_btn')), findsOneWidget);
      expect(find.byKey(const Key('p081_cancel_review_btn')), findsOneWidget);
      expect(find.text('Confirmar Aceptación'), findsOneWidget);
      expect(find.text('Abrir documento'), findsOneWidget);
      expect(find.text('Cancelar'), findsOneWidget);

      // PRUEBA 2: Pulsar «Abrir documento» debe abrir la pantalla P-074
      await tester.tap(find.byKey(const Key('p075_open_document_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(P074TreatmentPlanScreen), findsOneWidget);
      expect(find.text('Plan de tratamiento'), findsOneWidget);
      expect(find.textContaining('Versión 1'), findsWidgets);

      // PRUEBA 3: Comprobar procedimientos, piezas, severidades, duraciones, fecha real y total
      expect(
        find.descendant(of: find.byType(P074TreatmentPlanScreen), matching: find.text('Profilaxis Profunda')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(P074TreatmentPlanScreen), matching: find.text('Extracción Simple')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(P074TreatmentPlanScreen), matching: find.text('Pieza FDI 35')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(P074TreatmentPlanScreen), matching: find.text('Severidad D1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(P074TreatmentPlanScreen), matching: find.text('Duración: 30 minutos')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(P074TreatmentPlanScreen), matching: find.text('Pieza con movilidad leve')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(P074TreatmentPlanScreen), matching: find.text('Fecha de emisión:')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(P074TreatmentPlanScreen), matching: find.text('07/11/2026')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: find.byType(P074TreatmentPlanScreen), matching: find.text('S/ 180.00')),
        findsOneWidget,
      );

      // Botones de P-074
      expect(find.byKey(const Key('p074_back_to_chat_btn')), findsOneWidget);
      expect(find.byKey(const Key('p074_review_and_accept_btn')), findsOneWidget);
    });

    testWidgets('Prueba 4: Desde P-074, pulsar «Volver al chat» regresa al chat sin registrar aceptación', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-p074-02',
        title: 'Plan Ortodoncia',
        treatmentDurationValue: 30,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'it-1',
            procedureName: 'Brackets Metálicos',
            unitPrice: 900.0,
            subtotal: 900.0,
          ),
        ],
      );
      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      final sentMsg = await mockCommRepo.sendMessage(
        'patient-p074-02',
        content: 'Presupuesto Final (v1) · S/ 900.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'version': sentBudget.version,
          'status': 'SENT',
          'total_amount': 900.0,
          'is_current': true,
          'items': [
            {'id': 'it-1', 'procedure_name': 'Brackets Metálicos', 'unit_price': 900.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-p074-02',
              patientName: 'Roberto Gómez',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Abrir modal y luego P-074
      await tester.tap(find.byKey(Key('p081_accept_and_pay_btn_${sentMsg.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(const Key('p075_open_document_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(P074TreatmentPlanScreen), findsOneWidget);

      // Pulsar «Volver al chat»
      await tester.tap(find.byKey(const Key('p074_back_to_chat_btn')));
      await tester.pumpAndSettle();

      // Debe haber vuelto al chat sin modal abierto y sin registrar aceptación
      expect(find.byType(P074TreatmentPlanScreen), findsNothing);
      expect(find.byType(P064TreatmentAcceptedModal), findsNothing);
      expect(find.text('Revisión del Plan Vigente'), findsNothing);

      // El presupuesto en BD / mock debe seguir en SENT
      final bCheck = await mockBudgetRepo.getBudgetById(sentBudget.id);
      expect(bCheck.status, 'SENT');
    });

    testWidgets('Prueba 5 y 6: Desde P-074, pulsar «Revisar y aceptar» devuelve al modal de revisión y la confirmación muestra P-064', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-p074-03',
        title: 'Plan Integral Cirugía',
        treatmentDurationValue: 40,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(
            id: 'it-1',
            procedureName: 'Exodoncia Molar',
            toothNumber: 48,
            unitPrice: 150.0,
            subtotal: 150.0,
          ),
        ],
      );
      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      final sentMsg = await mockCommRepo.sendMessage(
        'patient-p074-03',
        content: 'Presupuesto Final (v1) · S/ 150.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'version': sentBudget.version,
          'status': 'SENT',
          'total_amount': 150.0,
          'is_current': true,
          'items': [
            {'id': 'it-1', 'procedure_name': 'Exodoncia Molar', 'tooth_fdi': 48, 'unit_price': 150.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-p074-03',
              patientName: 'Valeria Castro',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 1. Abrir modal y navegar a P-074
      await tester.tap(find.byKey(Key('p081_accept_and_pay_btn_${sentMsg.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(const Key('p075_open_document_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(P074TreatmentPlanScreen), findsOneWidget);

      // PRUEBA 5: Pulsar «Revisar y aceptar» desde P-074 devuelve al modal
      await tester.tap(find.byKey(const Key('p074_review_and_accept_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(P074TreatmentPlanScreen), findsNothing);
      expect(find.text('Revisión del Plan Vigente'), findsOneWidget);

      // PRUEBA 6: Confirmar aceptación persiste en backend y muestra P-064
      await tester.tap(find.byKey(const Key('p081_confirm_acceptance_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(P064TreatmentAcceptedModal), findsOneWidget);
      expect(find.text('Confirmar tratamiento'), findsOneWidget);
      expect(find.text('¡Plan de tratamiento aceptado!'), findsOneWidget);
      expect(find.text('Continuar al pago'), findsOneWidget);
      expect(find.text('Consultar mi plan'), findsOneWidget);

      final bApproved = await mockBudgetRepo.getBudgetById(sentBudget.id);
      expect(bApproved.status, 'APPROVED');
    });

    testWidgets('Prueba 7: Si el odontólogo emite una nueva versión mientras el paciente revisa V1, backend rechaza con 409 y muestra P-065', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear V1
      final v1 = await mockBudgetRepo.createBudget(
        patientId: 'patient-p074-04',
        title: 'Plan Integral V1',
        treatmentDurationValue: 30,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(id: 'it-1', procedureName: 'Fluorización', unitPrice: 50.0, subtotal: 50.0),
        ],
      );
      final sentV1 = await mockBudgetRepo.sendBudget(v1.id);

      final msgV1 = await mockCommRepo.sendMessage(
        'patient-p074-04',
        content: 'Presupuesto Final (v1) · S/ 50.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentV1.id,
          'plan_id': sentV1.planId,
          'version': 1,
          'status': 'SENT',
          'total_amount': 50.0,
          'is_current': true,
          'items': [
            {'id': 'it-1', 'procedure_name': 'Fluorización', 'unit_price': 50.0}
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-p074-04',
              patientName: 'Enrique Torres',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // El paciente abre revisión de V1
      await tester.tap(find.byKey(Key('p081_accept_and_pay_btn_${msgV1.id}')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Mientras el paciente revisa, el odontólogo emite V2
      final v2 = await mockBudgetRepo.createBudget(
        patientId: 'patient-p074-04',
        planId: sentV1.planId,
        parentBudgetId: sentV1.id,
        title: 'Plan Integral V2',
        treatmentDurationValue: 40,
        treatmentDurationUnit: 'minutos',
        items: [
          BudgetItemModel(id: 'it-2', procedureName: 'Fluorización + Profilaxis', unitPrice: 110.0, subtotal: 110.0),
        ],
      );
      await mockBudgetRepo.sendBudget(v2.id);

      // Paciente intenta confirmar aceptación de V1
      await tester.tap(find.byKey(const Key('p081_confirm_acceptance_btn')));
      await tester.pumpAndSettle();

      // Debe aparecer P-065 advirtiendo que hay una nueva versión
      expect(find.byType(P065OutdatedPlanModal), findsOneWidget);
      expect(find.text('Hay una nueva versión del presupuesto'), findsOneWidget);
      expect(find.text('Plan actualizado'), findsOneWidget);
      expect(find.text('Versión anterior'), findsOneWidget);
      expect(find.text('V1 · No aceptable'), findsOneWidget);
      expect(find.text('Revisar versión 2'), findsOneWidget);
    });
  });
}
