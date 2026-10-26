import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/presentation/screens/o050_budget_consolidation_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o051_treatment_plan_report_screen.dart';

void main() {
  group('HU0024, HU0048, HU0025, HU0047 — Budgets and Clinical Reports Tests', () {
    testWidgets('HU0024 O-050 Consolidación de Costos renders budget, items and financial summary', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O050BudgetConsolidationScreen(patientId: 'mock-patient-1'),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Header and Title
      expect(find.text('Presupuesto y Costos'), findsOneWidget);
      expect(find.text('Procedimientos Consolidados'), findsOneWidget);
      expect(find.byKey(const Key('btn_add_manual_procedure')), findsOneWidget);

      // Verify Mock Items loaded
      expect(find.text('Profilaxis y Destartraje'), findsOneWidget);
      expect(find.text('Resina Compuesta Fotocurable'), findsOneWidget);
      expect(find.text('Blanqueamiento Dental Clínico'), findsOneWidget);

      // Verify Financial Totals
      expect(find.text('Resumen de Liquidación'), findsOneWidget);
      expect(find.byKey(const Key('text_total_budget_amount')), findsOneWidget);
      expect(find.text('S/. 315.00 PEN'), findsOneWidget);

      // Verify Action Buttons
      expect(find.byKey(const Key('btn_save_budget_version')), findsOneWidget);
      expect(find.byKey(const Key('btn_send_budget_patient')), findsOneWidget);
    });

    testWidgets('HU0024 CA3 Agregar Procedimiento Manual y Recalcular Totales', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O050BudgetConsolidationScreen(patientId: 'mock-patient-1'),
        ),
      );
      await tester.pumpAndSettle();

      // Tap on + Ítem Manual
      await tester.tap(find.byKey(const Key('btn_add_manual_procedure')));
      await tester.pumpAndSettle();

      // Verify Dialog opens
      expect(find.text('Procedimiento Manual'), findsOneWidget);

      // Fill in manual item details
      await tester.enterText(find.byKey(const Key('manual_procedure_name')), 'Cirugía Tercer Molar');
      await tester.enterText(find.byKey(const Key('manual_procedure_price')), '200.0');
      await tester.enterText(find.byKey(const Key('manual_procedure_tooth')), '38');
      await tester.enterText(find.byKey(const Key('manual_procedure_notes')), 'Exodoncia compleja programada');
      await tester.pumpAndSettle();

      // Confirm addition
      await tester.tap(find.byKey(const Key('btn_confirm_manual_procedure')));
      await tester.pumpAndSettle();

      // Verify new procedure appears in the list
      expect(find.text('Cirugía Tercer Molar'), findsOneWidget);
      expect(find.text('Pieza 38'), findsOneWidget);
    });

    testWidgets('HU0024 CA2 Ajuste de Descuento Dinámico', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O050BudgetConsolidationScreen(patientId: 'mock-patient-1'),
        ),
      );
      await tester.pumpAndSettle();

      // Enter new discount value (20%)
      final discountField = find.byKey(const Key('input_discount_value'));
      expect(discountField, findsOneWidget);
      await tester.enterText(discountField, '20');
      await tester.pumpAndSettle();

      // Verify discount applied line exists
      expect(find.text('Descuento aplicado:'), findsOneWidget);
    });

    testWidgets('HU0048 CA1 Enviar Presupuesto al Paciente con Confirmación', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O050BudgetConsolidationScreen(patientId: 'mock-patient-1'),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Send to Patient
      await tester.tap(find.byKey(const Key('btn_send_budget_patient')));
      await tester.pumpAndSettle();

      // Confirm dialog appears
      expect(find.text('Enviar Presupuesto'), findsOneWidget);
      expect(find.byKey(const Key('btn_confirm_send_budget')), findsOneWidget);

      // Confirm Send
      await tester.tap(find.byKey(const Key('btn_confirm_send_budget')));
      await tester.pumpAndSettle();

      // Verify state changed to SENT
      expect(find.text('SENT'), findsOneWidget);
    });

    testWidgets('HU0025 & HU0047 O-051 Reporte Clínico Formal renders institution header, COP, hash and downloads', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O051TreatmentPlanReportScreen(
            patientId: 'mock-patient-1',
            budgetId: 'mock-budget-001',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Header & Institution Details
      expect(find.text('Clínica Dental DentiScan'), findsOneWidget);
      expect(find.text('Jr. San Martín 450, Huánuco'), findsOneWidget);
      expect(find.text('DS-BUD-A9F438B2'), findsOneWidget);
      expect(find.text('Dr. Roberto Mendoza (COP 45892)'), findsOneWidget);

      // Verify Title badge
      expect(find.text('PLAN DE TRATAMIENTO Y PRESUPUESTO FORMAL'), findsOneWidget);

      // Verify Download button & action
      expect(find.byKey(const Key('btn_download_pdf_report')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_download_pdf_report')));
      await tester.pump(const Duration(milliseconds: 700));
      expect(find.byKey(const Key('snack_download_success')), findsOneWidget);
    });
  });
}
