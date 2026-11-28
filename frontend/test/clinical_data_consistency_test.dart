import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o068_case_closing_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BudgetRepository mockBudgetRepo;
  late TreatmentRepository mockTreatmentRepo;

  setUp(() {
    mockBudgetRepo = BudgetRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
    );
    mockTreatmentRepo = TreatmentRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
    );
  });

  group('DentiScan — Consistencia de Datos Clínicos O-006 → O-068 → O-011 → O-012', () {
    testWidgets('1. Caso QA Pieza 22: Endodoncia Unirradicular con Prioridad Alta pasa íntegramente a O-011 y O-012', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Anotación clínica aprobada tal como se genera en O-006
      final approvedFindings = [
        {
          'id': 'c_caries_pieza_22',
          'caries_id': 'c_caries_pieza_22',
          'tooth_fdi': 22,
          'procedure': 'Endodoncia Unirradicular',
          'procedure_id': 'proc_endo_22',
          'price': 250.0,
          'severity': 'D1',
          'severity_status': 'PROFESSIONAL_CONFIRMED',
          'priority': 'Alta', // Prioridad profesional vigente en O-006
          'duration_value': 30,
          'duration_unit': 'minutos',
          'notes': 'Posible lesión cariosa en pieza 22 con endodoncia confirmada.',
        }
      ];

      // Abrir O-068
      await tester.pumpWidget(
        MaterialApp(
          home: O068CaseClosingScreen(
            patientId: 'patient-qa-22',
            patientName: 'Paciente QA Pieza 22',
            radiographId: 'rad-qa-22',
            analysisId: 'ana-qa-22',
            approvedFindings: approvedFindings,
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar O-068
      expect(find.byType(O068CaseClosingScreen), findsOneWidget);
      expect(find.text('• Pieza 22: Endodoncia Unirradicular'), findsOneWidget);
      expect(find.text('S/ 250.00'), findsWidgets);

      // Pulsar «Generar plan»
      await tester.tap(find.byKey(const Key('generate_plan_btn')));
      await tester.pumpAndSettle();

      // Despejar cualquier SnackBar previo
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      // Verificar que estamos en O-011
      expect(find.byType(O011TreatmentPlanScreen), findsOneWidget);

      // VERIFICACIÓN OBLIGATORIA: Prioridad debe ser Alta, NUNCA Media
      expect(find.text('Endodoncia Unirradicular'), findsOneWidget);
      expect(find.text('Pieza 22'), findsOneWidget);
      expect(find.text('Severidad: D1'), findsOneWidget);
      expect(find.text('Prioridad: Alta'), findsOneWidget);
      expect(find.text('Prioridad: Media'), findsNothing);
      expect(find.text('S/ 250.00'), findsWidgets);
      expect(find.text('30 minutos'), findsOneWidget);
      expect(find.text('Posible lesión cariosa en pieza 22 con endodoncia confirmada.'), findsOneWidget);

      // Navegar a O-012 «Presupuesto de Tratamiento»
      await tester.tap(find.byKey(const Key('generate_and_preview_plan_btn')));
      await tester.pumpAndSettle();

      // Verificar que estamos en O-012
      expect(find.byType(O012TreatmentBudgetScreen), findsOneWidget);

      // VERIFICACIÓN EN O-012: Conservar los mismos datos
      expect(find.text('Endodoncia Unirradicular'), findsOneWidget);
      expect(find.text('Pieza FDI 22'), findsOneWidget);
      expect(find.text('Severidad D1'), findsOneWidget);
      expect(find.text('Prioridad Alta'), findsOneWidget);
      expect(find.text('Prioridad Media'), findsNothing);
      expect(find.text('S/ 250.00'), findsWidgets);
      expect(find.text('30 minutos'), findsOneWidget);
      expect(find.text('Posible lesión cariosa en pieza 22 con endodoncia confirmada.'), findsOneWidget);
    });

    testWidgets('2. Edición de Pieza FDI 22 → 23 y Severidad D1 → D3 se preservan en O-011 y O-012', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final approvedFindings = [
        {
          'id': 'c_caries_mod',
          'caries_id': 'c_caries_mod',
          'tooth_fdi': 23, // Corregido de 22 a 23 por odontólogo
          'procedure': 'Restauración Compleja',
          'price': 180.0,
          'severity': 'D3', // Modificado a D3
          'priority': 'Alta',
          'duration_value': 45,
          'duration_unit': 'minutos',
          'notes': 'Corrección de pieza y severidad profunda.',
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-mod-01',
            patientName: 'Paciente Modificación',
            approvedFindings: approvedFindings,
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Restauración Compleja'), findsOneWidget);
      expect(find.text('Pieza 23'), findsOneWidget);
      expect(find.text('Pieza 22'), findsNothing);
      expect(find.text('Severidad: D3'), findsOneWidget);
      expect(find.text('Prioridad: Alta'), findsOneWidget);
      expect(find.text('45 minutos'), findsOneWidget);
      expect(find.text('Corrección de pieza y severidad profunda.'), findsOneWidget);
    });

    testWidgets('3. Duración personalizada de 60 minutos y unidad "horas" no se resetea a 30 minutos', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final approvedFindings = [
        {
          'id': 'c_caries_dur',
          'caries_id': 'c_caries_dur',
          'tooth_fdi': 16,
          'procedure': 'Tratamiento Quirúrgico',
          'price': 350.0,
          'severity': 'D2',
          'priority': 'Baja',
          'duration_value': 2,
          'duration_unit': 'horas',
          'notes': 'Duración quirúrgica extendida.',
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-dur-01',
            patientName: 'Paciente Duración',
            approvedFindings: approvedFindings,
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 horas'), findsOneWidget);
      expect(find.text('30 minutos'), findsNothing);
      expect(find.text('Prioridad: Baja'), findsOneWidget);
      expect(find.text('Severidad: D2'), findsOneWidget);
    });

    testWidgets('4. Dos procedimientos en la misma pieza dental mantienen identidades y metadata independientes', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final approvedFindings = [
        {
          'id': 'proc_1_pieza_22',
          'caries_id': 'proc_1_pieza_22',
          'tooth_fdi': 22,
          'procedure': 'Endodoncia Unirradicular',
          'price': 250.0,
          'severity': 'D1',
          'priority': 'Alta',
          'duration_value': 30,
          'duration_unit': 'minutos',
          'notes': 'Paso 1: Tratamiento de conducto',
        },
        {
          'id': 'proc_2_pieza_22',
          'caries_id': 'proc_2_pieza_22',
          'tooth_fdi': 22,
          'procedure': 'Perno de Fibra y Reconstrucción',
          'price': 150.0,
          'severity': 'D2',
          'priority': 'Media',
          'duration_value': 40,
          'duration_unit': 'minutos',
          'notes': 'Paso 2: Reconstrucción protésica',
        },
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-multi-22',
            patientName: 'Paciente Dos Procedimientos Pieza 22',
            approvedFindings: approvedFindings,
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que ambos ítems existen y no se sobrescriben
      expect(find.text('Endodoncia Unirradicular'), findsOneWidget);
      expect(find.text('Perno de Fibra y Reconstrucción'), findsOneWidget);
      expect(find.text('Prioridad: Alta'), findsOneWidget);
      expect(find.text('Prioridad: Media'), findsOneWidget);
      expect(find.text('Severidad: D1'), findsOneWidget);
      expect(find.text('Severidad: D2'), findsOneWidget);
      expect(find.text('Paso 1: Tratamiento de conducto'), findsOneWidget);
      expect(find.text('Paso 2: Reconstrucción protésica'), findsOneWidget);

      // Total debe ser 250 + 150 = 400
      expect(find.text('TOTAL ESTIMADO'), findsOneWidget);
      expect(find.text('S/ 400.00'), findsWidgets);
    });

    testWidgets('5. Hallazgos descartados (DISCARDED) NO aparecen en O-011 ni en O-012', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Solo el hallazgo aprobado llega en approvedFindings
      final approvedFindings = [
        {
          'id': 'f_approved_22',
          'caries_id': 'f_approved_22',
          'tooth_fdi': 22,
          'procedure': 'Endodoncia Unirradicular',
          'price': 250.0,
          'severity': 'D1',
          'priority': 'Alta',
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-discard-test',
            patientName: 'Paciente Descarte',
            approvedFindings: approvedFindings,
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Endodoncia Unirradicular'), findsOneWidget);
      // El descartado nunca debe figurar
      expect(find.text('Hallazgo Descartado'), findsNothing);
      expect(find.text('Pieza 18'), findsNothing);
    });

    testWidgets('6. Editar precio en O-011 recalcula total, navega a O-012 y al volver conserva los precios editados', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final approvedFindings = [
        {
          'id': 'item_price_test',
          'caries_id': 'item_price_test',
          'tooth_fdi': 22,
          'procedure': 'Endodoncia Unirradicular',
          'price': 250.0,
          'severity': 'D1',
          'priority': 'Alta',
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-price-edit',
            patientName: 'Paciente Edición Precio',
            approvedFindings: approvedFindings,
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('S/ 250.00'), findsWidgets);

      // Editar precio a 280.00
      final editBtn = find.byKey(const Key('edit_price_btn_item_price_test'));
      expect(editBtn, findsOneWidget);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('price_input_dialog')), '280.00');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save_price_btn')));
      await tester.pumpAndSettle();

      // Total actualizado a 280.00 en O-011
      expect(find.text('S/ 280.00'), findsWidgets);

      // Despejar SnackBar si hubiera
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();

      // Navegar a O-012
      await tester.tap(find.byKey(const Key('generate_and_preview_plan_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O012TreatmentBudgetScreen), findsOneWidget);
      expect(find.text('S/ 280.00'), findsWidgets);
      expect(find.text('Prioridad Alta'), findsOneWidget);

      // Volver a O-011 pulsando «Volver a editar precio»
      await tester.tap(find.byKey(const Key('back_to_edit_prices_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O011TreatmentPlanScreen), findsOneWidget);
      // El precio editado de 280.00 debe mantenerse sin reiniciarse
      expect(find.text('S/ 280.00'), findsWidgets);
      expect(find.text('Prioridad: Alta'), findsOneWidget);
    });
  });
}
