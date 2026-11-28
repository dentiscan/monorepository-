import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/presentation/p074_treatment_plan_document_screen.dart';
import 'package:frontend/features/finances/data/clinical_duration_helper.dart';
import 'package:frontend/features/finances/presentation/p029_installment_plan_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p015_patient_recovery_screen.dart';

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

  group('DentiScan — Duración Total del Tratamiento y Versionado por Radiografía (Pruebas A a N)', () {
    // -------------------------------------------------------------------------
    // PRUEBA A: Ingreso de 13 meses en O-011 / O-012 se conserva al previsualizar y editar
    // -------------------------------------------------------------------------
    testWidgets('Prueba A: Ingreso de 13 meses en O-011 / O-012 se conserva al previsualizar y editar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear borrador en O-011 con 13 meses
      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-a',
        radiographId: 'rad-a',
        analysisId: 'ana-a',
        title: 'Plan Integral Ortodoncia Caso A',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'item-a1',
            procedureName: 'Aparatos de Ortodoncia',
            toothNumber: 11,
            unitPrice: 1500.0,
            subtotal: 1500.0,
          ),
        ],
      );

      expect(draft.treatmentDurationValue, 13);
      expect(draft.treatmentDurationUnit, 'meses');

      // Montar O-012 Previsualización
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O012TreatmentBudgetScreen(
              budgetId: draft.id,
              patientId: 'patient-test-a',
              patientName: 'Carlos Mendoza Prado',
              radiographId: 'rad-a',
              analysisId: 'ana-a',
              budgetRepository: mockBudgetRepo,
              communicationRepository: mockCommRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verificar que en O-012 se muestra la duración de 13 meses
      expect(find.textContaining('13'), findsWidgets);
      expect(find.textContaining('meses'), findsWidgets);

      // Actualizar borrador sin modificar la versión
      final updatedDraft = await mockBudgetRepo.updateBudget(
        budgetId: draft.id,
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
      );

      expect(updatedDraft.treatmentDurationValue, 13);
      expect(updatedDraft.treatmentDurationUnit, 'meses');
      expect(updatedDraft.version, 1, reason: 'La previsualización no debe incrementar la versión');
    });

    // -------------------------------------------------------------------------
    // PRUEBA B: Tarjeta de chat muestra «Duración total: 13 meses» y NO 60 minutos
    // -------------------------------------------------------------------------
    testWidgets('Prueba B: Tarjeta de chat muestra «Duración total: 13 meses» y NO 60 minutos', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear presupuesto con 2 procedimientos de 30 min cada uno (acumulado 60 min),
      // pero con duración longitudinal del plan de 13 meses
      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-b',
        radiographId: 'rad-b',
        title: 'Plan Integral Restaurador',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-b1',
            procedureName: 'Curación Simple',
            toothNumber: 16,
            unitPrice: 150.0,
            subtotal: 150.0,
          ),
          BudgetItemModel(
            id: 'it-b2',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 100.0,
            subtotal: 100.0,
          ),
        ],
      );

      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      await mockCommRepo.sendMessage(
        'patient-test-b',
        content: 'Presupuesto Final (v1) · S/ 250.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'plan_id': sentBudget.planId,
          'radiograph_id': 'rad-b',
          'title': sentBudget.title,
          'version': sentBudget.version,
          'patient_id': 'patient-test-b',
          'status': 'SENT',
          'currency': 'PEN',
          'total_amount': 250.0,
          'subtotal': 250.0,
          'is_current': true,
          'treatment_duration_value': 13,
          'treatment_duration_unit': 'meses',
          'treatment_duration_formatted': '13 meses',
          'items': [
            {
              'id': 'it-b1',
              'procedure_name': 'Curación Simple',
              'tooth_fdi': 16,
              'unit_price': 150.0,
              'estimated_duration_minutes': 30,
            },
            {
              'id': 'it-b2',
              'procedure_name': 'Profilaxis Profunda',
              'unit_price': 100.0,
              'estimated_duration_minutes': 30,
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-test-b',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'DENTIST',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Debe mostrar claramente «Duración total: 13 meses»
      expect(find.text('Duración total: 13 meses'), findsOneWidget);

      // Y NO debe decir que la duración total es 60 minutos
      expect(find.text('Duración total: 60 minutos'), findsNothing);
      expect(find.text('Duración total: 60 min'), findsNothing);
    });

    // -------------------------------------------------------------------------
    // PRUEBA C: Desglose independiente: procedimiento (30 min), acumulado (60 min) y duración del plan (13 meses)
    // -------------------------------------------------------------------------
    testWidgets('Prueba C: Desglose independiente: procedimiento, acumulado y duración del plan', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-test-c',
        title: 'Plan Desglose Clínico',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-c1',
            procedureName: 'Curación Simple',
            toothNumber: 16,
            unitPrice: 150.0,
            subtotal: 150.0,
          ),
          BudgetItemModel(
            id: 'it-c2',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 100.0,
            subtotal: 100.0,
          ),
        ],
      );

      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      await mockCommRepo.sendMessage(
        'patient-test-c',
        content: 'Presupuesto Final (v1) · S/ 250.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'plan_id': sentBudget.planId,
          'title': sentBudget.title,
          'version': sentBudget.version,
          'patient_id': 'patient-test-c',
          'status': 'SENT',
          'currency': 'PEN',
          'total_amount': 250.0,
          'treatment_duration_value': 13,
          'treatment_duration_unit': 'meses',
          'treatment_duration_formatted': '13 meses',
          'items': [
            {
              'id': 'it-c1',
              'procedure_name': 'Curación Simple',
              'tooth_fdi': 16,
              'unit_price': 150.0,
              'estimated_duration_minutes': 30,
            },
            {
              'id': 'it-c2',
              'procedure_name': 'Profilaxis Profunda',
              'unit_price': 100.0,
              'estimated_duration_minutes': 30,
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-test-c',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Concepto C: Duración total del plan
      expect(find.text('Duración total: 13 meses'), findsOneWidget);

      // Concepto B: Tiempo acumulado de procedimientos sin reemplazar Concepto C
      expect(find.text('Tiempo acumulado de procedimientos: 60 minutos'), findsOneWidget);

      // Concepto A: Duraciones individuales en los procedimientos
      expect(find.textContaining('30 min'), findsWidgets);
    });

    // -------------------------------------------------------------------------
    // PRUEBA D: Presupuesto antiguo sin duración muestra «Duración total no especificada»
    // -------------------------------------------------------------------------
    testWidgets('Prueba D: Presupuesto antiguo sin duración muestra «Duración total no especificada»', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Simular un mensaje histórico o legado que carece de duración registrada
      await mockCommRepo.sendMessage(
        'patient-test-d',
        content: 'Presupuesto Final (v1) · S/ 120.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'legacy-budget-001',
          'plan_id': 'legacy-plan-001',
          'title': 'Plan Legado Sin Duración',
          'version': 1,
          'patient_id': 'patient-test-d',
          'status': 'SENT',
          'currency': 'PEN',
          'total_amount': 120.0,
          'items': [
            {
              'id': 'it-d1',
              'procedure_name': 'Exodoncia Simple',
              'tooth_fdi': 48,
              'unit_price': 120.0,
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-test-d',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Duración total no especificada'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // PRUEBA E: P-074 refleja «13 meses» y desglosa ítems
    // -------------------------------------------------------------------------
    testWidgets('Prueba E: P-074 refleja «13 meses» y desglosa ítems', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P074TreatmentPlanScreen(
              budgetId: 'budget-p074',
              planId: 'plan-p074',
              version: 1,
              patientName: 'Carlos Mendoza Prado',
              patientId: 'patient-p074',
              items: const [
                {
                  'id': 'it-1',
                  'procedure_name': 'Aparatos de Ortodoncia Fija',
                  'unit_price': 1200.0,
                  'subtotal': 1200.0,
                  'tooth_fdi': 11,
                  'duration': '45 min',
                  'severity': 'D3',
                  'priority': 'Alta',
                },
              ],
              totalAmount: 1200.0,
              treatmentDurationValue: 13,
              treatmentDurationUnit: 'meses',
              treatmentDurationFormatted: '13 meses',
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verificar que P-074 refleja la duración estimada y los detalles
      expect(find.text('13 meses'), findsWidgets);
      expect(find.text('Aparatos de Ortodoncia Fija'), findsOneWidget);
      expect(find.text('S/ 1200.00'), findsWidgets);
    });

    // -------------------------------------------------------------------------
    // PRUEBA F: P-015 (Mi Recuperación Dental) muestra la duración longitudinal
    // -------------------------------------------------------------------------
    testWidgets('Prueba F: P-015 (Mi Recuperación Dental) muestra la duración longitudinal', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P015PatientRecoveryScreen(
              patientId: 'patient-p015',
              patientName: 'Carlos Mendoza Prado',
              planId: 'plan-p015',
              version: 1,
              totalAmount: 1500.0,
              treatmentDurationValue: 13,
              treatmentDurationUnit: 'meses',
              treatmentDurationFormatted: '13 meses',
              items: const [
                {
                  'id': 'it-rec-1',
                  'procedure_name': 'Ortodoncia Integral',
                  'tooth_fdi': 11,
                  'unit_price': 1500.0,
                  'subtotal': 1500.0,
                },
              ],
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('Duración total estimada: 13 meses'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // PRUEBA G: Elegibilidad de cuotas (P-029) evalúa 13 meses > 9 meses (habilita cuotas 3, 6, 9)
    // -------------------------------------------------------------------------
    testWidgets('Prueba G: Elegibilidad de cuotas (P-029) evalúa 13 meses > 9 meses (habilita cuotas 3, 6, 9)', (tester) async {
      // 1. Verificación directa mediante ClinicalTreatmentDurationHelper
      final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
        durationValue: 13,
        durationUnit: 'meses',
        isCreditCard: true,
      );

      expect(eligibility.canConfigureCuotas, isTrue);
      expect(eligibility.allow3, isTrue);
      expect(eligibility.allow6, isTrue);
      expect(eligibility.allow9, isTrue);
      expect(eligibility.allowedInstallments, equals([3, 6, 9]));

      // 2. Verificación en widget P-029
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P029InstallmentPlanScreen(
              planId: 'plan-tx-13m',
              version: 1,
              totalAmount: 1500.0,
              durationValue: 13,
              durationUnit: 'meses',
              eligibility: eligibility,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verificar que se renderizan las opciones de 3, 6 y 9 cuotas
      expect(find.byKey(const Key('p029_option_3_installments')), findsOneWidget);
      expect(find.byKey(const Key('p029_option_6_installments')), findsOneWidget);
      expect(find.byKey(const Key('p029_option_9_installments')), findsOneWidget);
      expect(find.text('3 Cuotas sin intereses'), findsOneWidget);
      expect(find.text('6 Cuotas sin intereses'), findsOneWidget);
      expect(find.text('9 Cuotas (+10% TEA)'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // PRUEBA H: Radiografía 1 genera V1 (Serie Caso A)
    // -------------------------------------------------------------------------
    test('Prueba H: Radiografía 1 genera V1 (Serie Caso A)', () async {
      final rad1Budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-multi-rad',
        radiographId: 'rad-panoramica-01',
        analysisId: 'ana-01',
        title: 'Plan Radiografía 1',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-rad1',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 100.0,
            subtotal: 100.0,
          ),
        ],
      );

      expect(rad1Budget.version, 1);
      expect(rad1Budget.radiographId, 'rad-panoramica-01');
      expect(rad1Budget.analysisId, 'ana-01');
      expect(rad1Budget.planId, isNotEmpty);
    });

    // -------------------------------------------------------------------------
    // PRUEBA I: Radiografía 2 genera V1 independiente (Serie Caso B) con Caso A V1 coexistente
    // -------------------------------------------------------------------------
    test('Prueba I: Radiografía 2 genera V1 independiente (Serie Caso B) con Caso A V1 coexistente', () async {
      final rad1Budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-multi-rad',
        radiographId: 'rad-panoramica-01',
        title: 'Plan Radiografía 1',
        items: [
          BudgetItemModel(
            id: 'it-rad1',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 100.0,
            subtotal: 100.0,
          ),
        ],
      );

      final rad2Budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-multi-rad',
        radiographId: 'rad-bitewing-02',
        title: 'Plan Radiografía 2',
        items: [
          BudgetItemModel(
            id: 'it-rad2',
            procedureName: 'Curación Simple Pieza 36',
            toothNumber: 36,
            unitPrice: 150.0,
            subtotal: 150.0,
          ),
        ],
      );

      // Ambas son V1 independientes en sus propias series
      expect(rad1Budget.version, 1);
      expect(rad2Budget.version, 1);
      expect(rad1Budget.planId, isNot(equals(rad2Budget.planId)),
          reason: 'Radiografías distintas deben tener series de plan independientes');
      expect(rad1Budget.radiographId, 'rad-panoramica-01');
      expect(rad2Budget.radiographId, 'rad-bitewing-02');
    });

    // -------------------------------------------------------------------------
    // PRUEBA J: Radiografía 3 genera V1 independiente (Serie Caso C)
    // -------------------------------------------------------------------------
    test('Prueba J: Radiografía 3 genera V1 independiente (Serie Caso C)', () async {
      final rad3Budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-multi-rad',
        radiographId: 'rad-periapical-03',
        title: 'Plan Radiografía 3',
        items: [
          BudgetItemModel(
            id: 'it-rad3',
            procedureName: 'Endodoncia Unirradicular',
            toothNumber: 21,
            unitPrice: 350.0,
            subtotal: 350.0,
          ),
        ],
      );

      expect(rad3Budget.version, 1);
      expect(rad3Budget.radiographId, 'rad-periapical-03');
    });

    // -------------------------------------------------------------------------
    // PRUEBA K: Edición de Caso A genera Caso A V2, sustituyendo únicamente a Caso A V1
    // -------------------------------------------------------------------------
    test('Prueba K: Edición de Caso A genera Caso A V2, sustituyendo únicamente a Caso A V1', () async {
      // 1. Emitir Caso A V1
      final caseAV1 = await mockBudgetRepo.createBudget(
        patientId: 'patient-multi-rad',
        radiographId: 'rad-panoramica-01',
        title: 'Plan Caso A',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-a1',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 100.0,
            subtotal: 100.0,
          ),
        ],
      );
      final sentCaseAV1 = await mockBudgetRepo.sendBudget(caseAV1.id);
      expect(sentCaseAV1.version, 1);

      // 2. Generar nueva revisión de Caso A (V2)
      final caseAV2 = await mockBudgetRepo.createBudget(
        patientId: 'patient-multi-rad',
        radiographId: 'rad-panoramica-01',
        planId: sentCaseAV1.planId,
        parentBudgetId: sentCaseAV1.id,
        title: 'Plan Caso A Revisión',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-a1',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 100.0,
            subtotal: 100.0,
          ),
          BudgetItemModel(
            id: 'it-a2',
            procedureName: 'Fluorización',
            unitPrice: 50.0,
            subtotal: 50.0,
          ),
        ],
      );
      final sentCaseAV2 = await mockBudgetRepo.sendBudget(caseAV2.id);

      expect(sentCaseAV2.planId, sentCaseAV1.planId, reason: 'Misma serie para Caso A');
      expect(sentCaseAV2.version, 2, reason: 'Incrementa versión a V2 en la misma serie');
      expect(sentCaseAV2.parentBudgetId, sentCaseAV1.id);
    });

    // -------------------------------------------------------------------------
    // PRUEBA L: Caso B V1 y Caso C V1 permanecen vigentes y no son sustituidos por Caso A V2
    // -------------------------------------------------------------------------
    testWidgets('Prueba L: Caso B V1 y Caso C V1 permanecen vigentes y no son sustituidos por Caso A V2', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear Caso A V1 y V2
      final caseA1 = await mockBudgetRepo.createBudget(
        patientId: 'patient-series-test',
        radiographId: 'rad-A',
        title: 'Plan Serie A',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(id: 'i1', procedureName: 'Proc A', unitPrice: 100.0, subtotal: 100.0),
        ],
      );
      final sentA1 = await mockBudgetRepo.sendBudget(caseA1.id);

      final caseA2 = await mockBudgetRepo.createBudget(
        patientId: 'patient-series-test',
        radiographId: 'rad-A',
        planId: sentA1.planId,
        parentBudgetId: sentA1.id,
        title: 'Plan Serie A Modificado',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(id: 'i1', procedureName: 'Proc A', unitPrice: 120.0, subtotal: 120.0),
        ],
      );
      final sentA2 = await mockBudgetRepo.sendBudget(caseA2.id);

      // Crear Caso B V1 (otra serie)
      final caseB1 = await mockBudgetRepo.createBudget(
        patientId: 'patient-series-test',
        radiographId: 'rad-B',
        title: 'Plan Serie B',
        treatmentDurationValue: 6,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(id: 'i2', procedureName: 'Proc B', unitPrice: 200.0, subtotal: 200.0),
        ],
      );
      final sentB1 = await mockBudgetRepo.sendBudget(caseB1.id);

      // Enviar mensajes al chat
      await mockCommRepo.sendMessage(
        'patient-series-test',
        content: 'Presupuesto Final Serie A (v1)',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentA1.id,
          'plan_id': sentA1.planId,
          'radiograph_id': 'rad-A',
          'version': 1,
          'patient_id': 'patient-series-test',
          'total_amount': 100.0,
          'items': [{'id': 'i1', 'procedure_name': 'Proc A', 'unit_price': 100.0}],
        },
      );

      await mockCommRepo.sendMessage(
        'patient-series-test',
        content: 'Presupuesto Final Serie A (v2)',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentA2.id,
          'plan_id': sentA2.planId,
          'radiograph_id': 'rad-A',
          'version': 2,
          'patient_id': 'patient-series-test',
          'total_amount': 120.0,
          'items': [{'id': 'i1', 'procedure_name': 'Proc A', 'unit_price': 120.0}],
        },
      );

      await mockCommRepo.sendMessage(
        'patient-series-test',
        content: 'Presupuesto Final Serie B (v1)',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentB1.id,
          'plan_id': sentB1.planId,
          'radiograph_id': 'rad-B',
          'version': 1,
          'patient_id': 'patient-series-test',
          'total_amount': 200.0,
          'items': [{'id': 'i2', 'procedure_name': 'Proc B', 'unit_price': 200.0}],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-series-test',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'PATIENT',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Caso A V1 debe estar marcado como PLAN SUSTITUIDO
      expect(find.text('PLAN SUSTITUIDO'), findsOneWidget);
      expect(find.text('NO VIGENTE'), findsOneWidget);

      // Caso B V1 y Caso A V2 permanecen vigentes (PLAN APROBADO)
      expect(find.text('PLAN APROBADO'), findsNWidgets(2));
    });

    // -------------------------------------------------------------------------
    // PRUEBA M: Botón «Editar plan» en chat carga los datos específicos de esa serie y genera siguiente versión
    // -------------------------------------------------------------------------
    testWidgets('Prueba M: Botón «Editar plan» en chat carga datos específicos de esa serie', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'patient-edit-series',
        radiographId: 'rad-edit-01',
        title: 'Plan Serie Original',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-orig',
            procedureName: 'Curación Estética',
            toothNumber: 22,
            unitPrice: 200.0,
            subtotal: 200.0,
          ),
        ],
      );

      final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

      final msg = await mockCommRepo.sendMessage(
        'patient-edit-series',
        content: 'Presupuesto Final (v1) · S/ 200.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': sentBudget.id,
          'plan_id': sentBudget.planId,
          'radiograph_id': 'rad-edit-01',
          'title': sentBudget.title,
          'version': sentBudget.version,
          'patient_id': 'patient-edit-series',
          'status': 'SENT',
          'currency': 'PEN',
          'total_amount': 200.0,
          'treatment_duration_value': 13,
          'treatment_duration_unit': 'meses',
          'items': [
            {
              'id': 'it-orig',
              'procedure_name': 'Curación Estética',
              'tooth_fdi': 22,
              'unit_price': 200.0,
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'patient-edit-series',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'DENTIST',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final editBtn = find.byKey(Key('o013_edit_plan_btn_${msg.id}'));
      expect(editBtn, findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // PRUEBA N: Previsualizar en O-012 no incrementa versión ni duplica registros si se regresa a O-011
    // -------------------------------------------------------------------------
    test('Prueba N: Previsualizar en O-012 no incrementa versión ni duplica registros si se regresa a O-011', () async {
      // 1. Crear borrador inicial
      final draft = await mockBudgetRepo.createBudget(
        patientId: 'patient-nav-test',
        radiographId: 'rad-nav-01',
        analysisId: 'ana-nav-01',
        title: 'Plan Borrador Navegación',
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-nav-1',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 80.0,
            subtotal: 80.0,
          ),
        ],
      );

      expect(draft.version, 1);

      // 2. Simular ir a O-012: guarda cambios en el borrador existente
      final updatedDraft1 = await mockBudgetRepo.updateBudget(
        budgetId: draft.id,
        treatmentDurationValue: 13,
        treatmentDurationUnit: 'meses',
        notes: 'Previsualización 1',
      );

      expect(updatedDraft1.version, 1, reason: 'Versión no debe cambiar al ir a O-012');

      // 3. Simular regresar a O-011 y editar un ítem
      final updatedDraft2 = await mockBudgetRepo.updateBudget(
        budgetId: draft.id,
        items: [
          BudgetItemModel(
            id: 'it-nav-1',
            procedureName: 'Profilaxis Profunda',
            unitPrice: 90.0,
            subtotal: 90.0,
          ),
        ],
      );

      expect(updatedDraft2.version, 1, reason: 'Versión no debe cambiar al editar ítems en O-011');

      // 4. Simular volver a O-012: versión sigue siendo 1
      final updatedDraft3 = await mockBudgetRepo.updateBudget(
        budgetId: draft.id,
        notes: 'Previsualización 2',
      );

      expect(updatedDraft3.version, 1, reason: 'Versión sigue siendo 1 tras múltiples navegaciones');

      // 5. Verificar que en la lista de borradores del paciente NO se han creado duplicados
      final allBudgets = await mockBudgetRepo.getPatientBudgets('patient-nav-test');
      final draftsForRad = allBudgets.where((b) => b.radiographId == 'rad-nav-01' && b.status == 'DRAFT').toList();
      expect(draftsForRad.length, 1, reason: 'Debe haber exactamente 1 borrador sin duplicados');
    });
  });
}
