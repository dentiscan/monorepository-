import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o009_add_treatment_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o046_visual_odontogram_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o064_add_treatment_condition_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dio = Dio();
  const storage = FlutterSecureStorage();

  final mockAnalysis = {
    'analysis_id': 'analysis-test-101',
    'image_url': '/api/v1/media/radiographs/sample.png',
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
        'confidence': 0.94,
        'box_2d': [450, 800, 600, 890],
      },
      {
        'fdi': 21,
        'tooth_fdi': 21,
        'label': '21',
        'confidence': 0.92,
        'box_2d': [450, 700, 600, 790],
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
      'id': 'c-22',
      'caries_id': 'c-22',
      'tooth_fdi': 22,
      'associated_fdi': 22,
      'procedure': 'Endodoncia Unirradicular',
      'price': 250.0,
      'severity': 'D1',
      'priority': 'Alta',
      'notes': 'Caries penetrante en pieza 22.',
      'duration_value': 45,
      'duration_unit': 'minutos',
    },
  ];

  group('Grupo A: Catálogo General (Servicios Generales sin Pieza)', () {
    testWidgets('O-009 en modo generalCatalog no muestra FDI, severidad, prioridad ni odontograma', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final budgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
      final treatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);

      await tester.pumpWidget(
        MaterialApp(
          home: O009AddTreatmentScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            formMode: TreatmentFormMode.generalCatalog,
            isGeneralCatalogOnly: true,
            budgetRepository: budgetRepo,
            treatmentRepository: treatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que el título es "Añadir desde Catálogo"
      expect(find.text('Añadir desde Catálogo'), findsOneWidget);

      // Verificar que NO existe selector de pieza dental
      expect(find.text('PIEZAS DENTALES'), findsNothing);
      expect(find.byKey(const Key('open_full_odontogram_btn')), findsNothing);
      expect(find.byKey(const Key('general_service_chip')), findsNothing);
      expect(find.byKey(const Key('specific_fdi_chip')), findsNothing);

      // Verificar que NO existe severidad clínica ni prioridad
      expect(find.text('SEVERIDAD CLÍNICA'), findsNothing);
      expect(find.text('ESTADO PRIORIDAD'), findsNothing);
      expect(find.byKey(const Key('o009_sev_D1')), findsNothing);
      expect(find.byKey(const Key('o009_prio_Alta')), findsNothing);

      // Verificar que SÍ existen campos permitidos
      expect(find.text('BUSCAR EN CATÁLOGO'), findsOneWidget);
      expect(find.text('PRECIO ASIGNADO (S/)'), findsOneWidget);
      expect(find.textContaining('DURACIÓN'), findsOneWidget);
      expect(find.text('ANOTACIÓN CLÍNICA'), findsOneWidget);
      expect(find.byKey(const Key('add_to_budget_btn')), findsOneWidget);
      expect(find.byKey(const Key('cancel_treatment_btn')), findsOneWidget);
    });

    testWidgets('O-011 muestra servicio general sin badges inventados de pieza, severidad ni prioridad', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final budgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
      final treatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);

      // Crear presupuesto con 1 item de servicio general (toothNumber == null)
      await budgetRepo.createBudget(
        patientId: 'patient-test-01',
        title: 'Presupuesto Integral',
        items: [
          BudgetItemModel(
            id: 'general_consult_1',
            procedureName: 'Consulta Odontológica General',
            toothNumber: null,
            unitPrice: 80.0,
            quantity: 1,
            subtotal: 80.0,
            notes: 'Evaluación periódica y profilaxis básica.',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            budgetRepository: budgetRepo,
            treatmentRepository: treatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que muestra "Servicio General" y NO "Pieza null" ni "Pieza 22"
      expect(find.text('Consulta Odontológica General'), findsOneWidget);
      expect(find.text('Servicio General'), findsOneWidget);
      expect(find.textContaining('Pieza'), findsNothing);

      // Verificar que NO muestra badges de Severidad ni Prioridad
      expect(find.textContaining('Severidad:'), findsNothing);
      expect(find.textContaining('Prioridad:'), findsNothing);
      expect(find.text('D1'), findsNothing);
      expect(find.text('Media'), findsNothing);
      expect(find.text('Alta'), findsNothing);
    });
  });

  group('Grupo B: Tratamiento por Hallazgo Clínico', () {
    testWidgets('O-064 muestra opciones y navega a O-009 con hallazgo precargado', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final budgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
      final treatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);

      await tester.pumpWidget(
        MaterialApp(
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

      // Verificar banner del paciente con nombre real
      expect(find.text('Paciente: Carlos Mendoza Prado'), findsOneWidget);

      // Verificar ambas rutas
      expect(find.byKey(const Key('treatment_by_catalog_btn')), findsOneWidget);
      expect(find.byKey(const Key('treatment_by_finding_btn')), findsOneWidget);

      // Al pulsar en tratamiento por hallazgo con 1 hallazgo activo, navega a O-009
      await tester.tap(find.byKey(const Key('treatment_by_finding_btn')));
      await tester.pumpAndSettle();

      // En O-009, verificar que la pieza 22 está precargada
      expect(find.textContaining('Pieza 22'), findsWidgets);
      expect(find.byKey(const Key('open_full_odontogram_btn')), findsOneWidget);
    });
  });

  group('Grupo C: Odontograma Real y YOLO11-Tooth', () {
    testWidgets('O-046 Odontograma Visual muestra la pieza 22 detectada y NO muestra plate painter', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O046VisualOdontogramScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            initialToothFdi: 22,
            imageUrl: '/api/v1/media/radiographs/sample.png',
            radiographAnalysis: mockAnalysis,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar título
      expect(find.text('Odontograma'), findsOneWidget);
      expect(find.text('Seleccionar Pieza'), findsOneWidget);

      // Verificar que la pieza 22 está seleccionada
      expect(find.textContaining('Pieza 22'), findsWidgets);

      // Verificar que NO dice "No identificada por IA en esta radiografía" para la pieza 22
      expect(find.textContaining('No identificada por IA en esta radiografía'), findsNothing);

      // Verificar botón Confirmar Selección
      expect(find.byKey(const Key('confirm_odontogram_selection_btn')), findsOneWidget);
    });
  });

  group('Grupo D: Integridad de Datos en O-012', () {
    testWidgets('O-012 Presupuesto no muestra badges clínicos en servicios generales', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final budgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
      final budget = await budgetRepo.createBudget(
        patientId: 'patient-test-01',
        title: 'Presupuesto Integral',
        items: [
          BudgetItemModel(
            id: 'item_1',
            procedureName: 'Limpieza Dental Ultrasonido',
            toothNumber: null,
            unitPrice: 120.0,
            quantity: 1,
            subtotal: 120.0,
            notes: 'Servicio general preventivo.',
          ),
          BudgetItemModel(
            id: 'item_2',
            procedureName: 'Endodoncia Unirradicular',
            toothNumber: 22,
            unitPrice: 250.0,
            quantity: 1,
            subtotal: 250.0,
            notes: 'Pieza 22 con caries.',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            budgetId: budget.id,
            budgetRepository: budgetRepo,
            itemMetadata: {
              'item_2': {
                'severity': 'D1',
                'priority': 'Alta',
                'duration': '45 minutos',
              },
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Item 1: Servicio General
      expect(find.text('Limpieza Dental Ultrasonido'), findsOneWidget);
      expect(find.text('Servicio General'), findsOneWidget);

      // Item 2: Pieza 22
      expect(find.text('Endodoncia Unirradicular'), findsOneWidget);
      expect(find.text('Pieza FDI 22'), findsOneWidget);
      expect(find.text('Severidad D1'), findsOneWidget);
      expect(find.text('Prioridad Alta'), findsOneWidget);
    });
  });
}
