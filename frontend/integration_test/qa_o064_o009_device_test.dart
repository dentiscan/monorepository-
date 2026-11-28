import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o009_add_treatment_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o046_visual_odontogram_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o064_add_treatment_condition_screen.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final dio = Dio();
  const storage = FlutterSecureStorage();

  final mockAnalysis = {
    'analysis_id': 'analysis-device-qa',
    'image_url': '/api/v1/media/radiographs/anon_rad_2026_01.png',
    'image_metadata': {
      'width': 2048,
      'height': 1024,
      'aspect_ratio': 2.0,
    },
    'teeth': [
      {
        'fdi': 22,
        'tooth_fdi': 22,
        'label': '22',
        'confidence': 0.95,
        'box_2d': [450, 800, 600, 890],
      },
      {
        'fdi': 21,
        'tooth_fdi': 21,
        'label': '21',
        'confidence': 0.92,
        'box_2d': [450, 700, 600, 790],
      },
      {
        'fdi': 36,
        'tooth_fdi': 36,
        'label': '36',
        'confidence': 0.90,
        'box_2d': [650, 400, 800, 520],
      },
    ],
    'caries_suspicions': [
      {
        'caries_id': 'c-22',
        'associated_fdi': 22,
        'confidence': 0.88,
        'box_2d': [480, 820, 530, 870],
      },
    ],
  };

  final approvedFindings = [
    {
      'id': 'f_caries_22',
      'caries_id': 'f_caries_22',
      'tooth_fdi': 22,
      'procedure': 'Endodoncia Unirradicular',
      'price': 250.0,
      'severity': 'D1',
      'priority': 'Alta',
      'duration_value': 45,
      'duration_unit': 'minutos',
      'notes': 'Posible lesión cariosa en pieza 22 con endodoncia confirmada por odontólogo.',
    },
  ];

  testWidgets('Dispositivo emulator-5554: Flujo Completo O-064, O-009 Catálogo General, Odontograma Real y O-011', (tester) async {
    final budgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
    final treatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);

    // ===============================================================
    // ETAPA 1: O-064 Agregar Tratamiento por Condición
    // ===============================================================
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: O064AddTreatmentConditionScreen(
          patientId: 'patient-test-01',
          patientName: 'Carlos Mendoza Prado',
          availableFindings: approvedFindings,
          budgetRepository: budgetRepo,
          treatmentRepository: treatmentRepo,
          radiographAnalysis: mockAnalysis,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Paciente: Carlos Mendoza Prado'), findsOneWidget);
    expect(find.byKey(const Key('treatment_by_catalog_btn')), findsOneWidget);
    expect(find.byKey(const Key('treatment_by_finding_btn')), findsOneWidget);

    // Pausa para captura Stage 1
    await Future.delayed(const Duration(seconds: 4));

    // ===============================================================
    // ETAPA 2: O-009 Añadir desde Catálogo (Servicio General sin Pieza)
    // ===============================================================
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: O009AddTreatmentScreen(
          patientId: 'patient-test-01',
          patientName: 'Carlos Mendoza Prado',
          formMode: TreatmentFormMode.generalCatalog,
          isGeneralCatalogOnly: true,
          budgetRepository: budgetRepo,
          treatmentRepository: treatmentRepo,
          initialProcedureName: 'Consulta Preventiva y Profilaxis',
          initialPrice: 85.0,
          initialDurationValue: 30,
          initialDurationUnit: 'minutos',
          initialNotes: 'Servicio general preventivo semestral para todo el paciente.',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Añadir desde Catálogo'), findsOneWidget);
    expect(find.text('PIEZAS DENTALES'), findsNothing);
    expect(find.byKey(const Key('open_full_odontogram_btn')), findsNothing);
    expect(find.text('SEVERIDAD CLÍNICA'), findsNothing);
    expect(find.text('ESTADO PRIORIDAD'), findsNothing);
    expect(find.byKey(const Key('add_to_budget_btn')), findsOneWidget);

    // Pausa para captura Stage 2
    await Future.delayed(const Duration(seconds: 4));

    // ===============================================================
    // ETAPA 3: O-046 Odontograma Visual Real sobre Radiografía y YOLO11
    // ===============================================================
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: O046VisualOdontogramScreen(
          patientId: 'patient-test-01',
          patientName: 'Carlos Mendoza Prado',
          initialToothFdi: 22,
          imageUrl: '/api/v1/media/radiographs/anon_rad_2026_01.png',
          radiographAnalysis: mockAnalysis,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Odontograma'), findsOneWidget);
    expect(find.text('Seleccionar Pieza'), findsOneWidget);
    expect(find.textContaining('Pieza 22'), findsWidgets);
    expect(find.textContaining('No identificada por IA en esta radiografía'), findsNothing);
    expect(find.byKey(const Key('confirm_odontogram_selection_btn')), findsOneWidget);

    // Pausa para captura Stage 3
    await Future.delayed(const Duration(seconds: 4));

    // ===============================================================
    // ETAPA 4: O-011 Plan Consolidado (Pieza 22 D1 Alta + Servicio General)
    // ===============================================================
    final draft = await budgetRepo.createBudget(
      patientId: 'patient-test-01',
      title: 'Presupuesto Integral',
      items: [
        BudgetItemModel(
          id: 'f_caries_22',
          procedureName: 'Endodoncia Unirradicular',
          toothNumber: 22,
          unitPrice: 250.0,
          quantity: 1,
          subtotal: 250.0,
          notes: 'Posible lesión cariosa en pieza 22.',
        ),
        BudgetItemModel(
          id: 'gen_proc_1',
          procedureName: 'Consulta Preventiva y Profilaxis',
          toothNumber: null,
          unitPrice: 85.0,
          quantity: 1,
          subtotal: 85.0,
          notes: 'Servicio general preventivo semestral.',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: O011TreatmentPlanScreen(
          patientId: 'patient-test-01',
          patientName: 'Carlos Mendoza Prado',
          initialBudgetId: draft.id,
          approvedFindings: approvedFindings,
          budgetRepository: budgetRepo,
          treatmentRepository: treatmentRepo,
          radiographAnalysis: mockAnalysis,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Endodoncia Unirradicular'), findsOneWidget);
    expect(find.text('Pieza 22'), findsOneWidget);
    expect(find.text('Severidad: D1'), findsOneWidget);
    expect(find.text('Prioridad: Alta'), findsOneWidget);

    expect(find.text('Consulta Preventiva y Profilaxis'), findsOneWidget);
    expect(find.text('Servicio General'), findsOneWidget);

    // Mantener visible para captura Stage 4
    await Future.delayed(const Duration(seconds: 6));
  });
}

