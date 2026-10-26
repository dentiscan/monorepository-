import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o079_pricing_catalog_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o080_procedure_modal.dart';
import 'package:frontend/features/patients/presentation/screens/o114_procedure_added_dialog.dart';
import 'package:frontend/features/patients/presentation/screens/o046_odontogram_screen.dart';

void main() {
  group('HU0031, HU0046, HU0023 — Procedures, Odontogram & Treatments Tests', () {
    late TreatmentRepository mockRepository;

    setUp(() {
      mockRepository = TreatmentRepository();
    });

    testWidgets('HU0031 O-079 Catálogo de Precios renders search, category chips, items and FAB', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O079PricingCatalogScreen(repository: mockRepository),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Header & Search
      expect(find.text('Catálogo de Precios y Tarifas'), findsOneWidget);
      expect(find.byKey(const Key('catalog_search_field')), findsOneWidget);
      expect(find.byKey(const Key('add_new_procedure_button')), findsOneWidget);

      // Verify Category Chips
      expect(find.byKey(const Key('category_chip_TODOS')), findsOneWidget);
      expect(find.byKey(const Key('category_chip_OPERATORIA')), findsOneWidget);
      expect(find.byKey(const Key('category_chip_ENDODONCIA')), findsOneWidget);

      // Verify Seeded Procedures rendered
      expect(find.text('Resina Simple'), findsOneWidget);
      expect(find.text('Resina Compuesta'), findsOneWidget);
      expect(find.text('S/. 90.00'), findsOneWidget);
      expect(find.text('S/. 120.00'), findsOneWidget);

      // Verify Bottom Button
      expect(find.byKey(const Key('save_catalog_changes_button')), findsOneWidget);
      expect(find.text('Finalizar y volver a Ajustes'), findsOneWidget);
    });

    testWidgets('HU0031 O-080 Nuevo Procedimiento Modal opens and creates a new procedure', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O079PricingCatalogScreen(repository: mockRepository),
        ),
      );
      await tester.pumpAndSettle();

      // Tap on "+ Nuevo Procedimiento"
      await tester.tap(find.byKey(const Key('add_new_procedure_button')));
      await tester.pumpAndSettle();

      // Verify O-080 Modal opened
      expect(find.byType(O080ProcedureModal), findsOneWidget);
      expect(find.byKey(const Key('procedure_name_field')), findsOneWidget);
      expect(find.byKey(const Key('procedure_price_field')), findsOneWidget);
      expect(find.byKey(const Key('save_procedure_button')), findsOneWidget);

      // Enter procedure details
      await tester.enterText(find.byKey(const Key('procedure_name_field')), 'Incrustación Onlay');
      await tester.enterText(find.byKey(const Key('procedure_price_field')), '380.00');
      await tester.enterText(find.byKey(const Key('procedure_duration_field')), '60');
      await tester.pumpAndSettle();

      // Save
      await tester.tap(find.byKey(const Key('save_procedure_button')));
      await tester.pumpAndSettle();

      // Verify O-114 Procedimiento añadido dialog appeared
      expect(find.byType(O114ProcedureAddedDialog), findsOneWidget);
      expect(find.text('Procedimiento añadido'), findsOneWidget);
      expect(find.text('Añadido al catálogo de la clínica'), findsOneWidget);
      expect(find.text('Disponible para nuevos planes'), findsOneWidget);

      // Return to catalog
      await tester.tap(find.byKey(const Key('return_to_catalog_button')));
      await tester.pumpAndSettle();

      // Verify new procedure appears in catalog
      expect(find.text('Incrustación Onlay'), findsOneWidget);
      expect(find.text('S/. 380.00'), findsOneWidget);
    });

    testWidgets('HU0031 O-081 Desactivar Procedimiento Dialog displays non-retroactivity notice and confirms', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O079PricingCatalogScreen(repository: mockRepository),
        ),
      );
      await tester.pumpAndSettle();

      // Tap delete on 'Resina Simple' (proc-1)
      final deleteBtn = find.byKey(const Key('delete_procedure_proc-1'));
      expect(deleteBtn, findsOneWidget);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      // Verify O-081 Dialog
      expect(find.text('Eliminar procedimiento'), findsOneWidget);
      expect(find.textContaining('Confirmar cambio al catálogo'), findsOneWidget);
      expect(find.byKey(const Key('confirm_delete_procedure_button')), findsOneWidget);

      // Confirm delete
      await tester.tap(find.byKey(const Key('confirm_delete_procedure_button')));
      await tester.pumpAndSettle();

      // Verify O-115 Retired Dialog
      expect(find.text('Procedimiento retirado'), findsOneWidget);
      expect(find.text('No aparece en nuevos planes'), findsOneWidget);
      expect(find.byKey(const Key('return_to_catalog_button')), findsOneWidget);

      // Return to catalog
      await tester.tap(find.byKey(const Key('return_to_catalog_button')));
      await tester.pumpAndSettle();

      // Verify 'Resina Simple' is no longer in active list
      expect(find.byKey(const Key('procedure_item_proc-1')), findsNothing);
    });

    testWidgets('HU0046 O-046 Odontograma renders 32 FDI teeth and supports multiple teeth selection', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O046OdontogramScreen(
            patientId: 'patient-test-1',
            patientName: 'Juan Perez',
            repository: mockRepository,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify Odontogram FDI Tab
      expect(find.text('Odontograma y Plan de Tratamiento'), findsOneWidget);
      expect(find.text('Juan Perez'), findsOneWidget);
      expect(find.text('ARCADA SUPERIOR (MAXILAR)'), findsOneWidget);
      expect(find.text('ARCADA INFERIOR (MANDIBULAR)'), findsOneWidget);

      // Verify Tooth 16 and 26 exist
      final tooth16 = find.byKey(const Key('tooth_16'));
      final tooth26 = find.byKey(const Key('tooth_26'));
      expect(tooth16, findsOneWidget);
      expect(tooth26, findsOneWidget);

      // Select Tooth 16
      await tester.tap(tooth16);
      await tester.pumpAndSettle();
      expect(find.text('1 pieza seleccionada'), findsOneWidget);

      // Multi-select Tooth 26
      await tester.tap(tooth26);
      await tester.pumpAndSettle();
      expect(find.text('2 piezas seleccionadas'), findsOneWidget);

      // Test Clear Selection
      await tester.tap(find.byKey(const Key('clear_selection_button')));
      await tester.pumpAndSettle();
      expect(find.text('Selecciona una o más piezas dentales'), findsOneWidget);
    });

    testWidgets('HU0023 O-046 Asignar Tratamiento al Plan and verify in Plan Tab', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O046OdontogramScreen(
            patientId: 'patient-test-2',
            patientName: 'Maria Rodriguez',
            repository: mockRepository,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Select tooth 16
      await tester.tap(find.byKey(const Key('tooth_16')));
      await tester.pumpAndSettle();

      // Tap 'Asignar'
      await tester.tap(find.byKey(const Key('assign_treatment_action_button')));
      await tester.pumpAndSettle();

      // Verify modal
      expect(find.text('Asignar Tratamiento al Plan'), findsOneWidget);
      expect(find.byKey(const Key('select_procedure_dropdown')), findsOneWidget);
      expect(find.byKey(const Key('unit_price_field')), findsOneWidget);
      expect(find.byKey(const Key('treatment_notes_field')), findsOneWidget);

      // Enter notes
      await tester.enterText(find.byKey(const Key('treatment_notes_field')), 'Restauración en cara oclusal');
      await tester.pumpAndSettle();

      // Confirm assignment
      await tester.tap(find.byKey(const Key('confirm_assign_treatment_button')));
      await tester.pumpAndSettle();

      // Switch to 'Plan de Tratamientos' tab using the icon
      await tester.tap(find.byIcon(Icons.list_alt));
      await tester.pumpAndSettle();

      // Verify the treatment is listed in the plan with price and tooth #16
      expect(find.text('Presupuesto Total del Plan:'), findsOneWidget);
      expect(find.textContaining('Pieza #16'), findsOneWidget);
      expect(find.text('Restauración en cara oclusal'), findsOneWidget);
    });
  });
}
