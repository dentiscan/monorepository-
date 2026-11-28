import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BudgetRepository budgetRepo;
  late TreatmentRepository treatmentRepo;

  setUp(() {
    budgetRepo = BudgetRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
    );
    treatmentRepo = TreatmentRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
    );
  });

  Widget buildTestWidget({
    List<Map<String, dynamic>>? approvedFindings,
    List<Map<String, dynamic>>? additionalTreatments,
    String? initialBudgetId,
  }) {
    return MaterialApp(
      home: O011TreatmentPlanScreen(
        patientId: 'pat-001',
        patientName: 'Paciente Vinculado QA',
        radiographId: 'rad-001',
        analysisId: 'ana-001',
        initialBudgetId: initialBudgetId,
        budgetRepository: budgetRepo,
        treatmentRepository: treatmentRepo,
        approvedFindings: approvedFindings ?? [
          {
            'caries_id': 'f_caries_35',
            'tooth_fdi': 35,
            'associated_fdi': '35',
            'procedure': 'Curación Simple Resina',
            'price': 120.0,
            'severity': 'D1',
            'priority': 'Media',
            'notes': 'Caries oclusal incipiente',
          },
          {
            'caries_id': 'f_caries_14',
            'tooth_fdi': 14,
            'associated_fdi': '14',
            'procedure': 'Incrustación Estética',
            'price': 350.0,
            'severity': 'D3',
            'priority': 'Alta',
            'notes': 'Lesión moderada',
          },
        ],
        additionalTreatments: additionalTreatments ?? [],
      ),
    );
  }

  group('O-011 Tratamiento Reversible: Eliminar y Restaurar', () {
    testWidgets('1. Renderiza inicialmente 2 procedimientos activos con botones Editar Precio y Eliminar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Cabecera de conteo
      expect(find.textContaining('2 Procedimiento(s) Activo(s)'), findsOneWidget);
      expect(find.text('2 activos (2 total)'), findsOneWidget);

      // Verificación de botones para cada tarjeta
      expect(find.byKey(const Key('p011_delete_item_btn_f_caries_35')), findsOneWidget);
      expect(find.byKey(const Key('edit_price_btn_f_caries_35')), findsOneWidget);
      expect(find.byKey(const Key('p011_delete_item_btn_f_caries_14')), findsOneWidget);
      expect(find.byKey(const Key('edit_price_btn_f_caries_14')), findsOneWidget);

      // Botón restaurar NO debe existir aún
      expect(find.byKey(const Key('p011_restore_item_btn_f_caries_35')), findsNothing);
      expect(find.byKey(const Key('p011_restore_item_btn_f_caries_14')), findsNothing);

      // Total estimado: 120 + 350 = 470.00
      expect(find.text('S/ 470.00'), findsOneWidget);
      expect(find.text('2 tratamientos activos (0 excluidos)'), findsOneWidget);
    });

    testWidgets('2. Al pulsar Eliminar: tarjeta permanece, borde rojo, tachado, badge Excluido y botón Restaurar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Pulsar eliminar en f_caries_35 (S/ 120.00)
      await tester.tap(find.byKey(const Key('p011_delete_item_btn_f_caries_35')));
      await tester.pumpAndSettle();

      // La tarjeta de f_caries_35 sigue existiendo en el árbol
      expect(find.byKey(const Key('treatment_card_f_caries_35')), findsOneWidget);

      // Aparece badge [Excluido del plan]
      expect(find.text('Excluido del plan'), findsOneWidget);

      // Botones sustituidos: aparece Restaurar y desaparecen Editar Precio y Eliminar en esa tarjeta
      expect(find.byKey(const Key('p011_restore_item_btn_f_caries_35')), findsOneWidget);
      expect(find.byKey(const Key('p011_delete_item_btn_f_caries_35')), findsNothing);
      expect(find.byKey(const Key('edit_price_btn_f_caries_35')), findsNothing);

      // El otro procedimiento (f_caries_14) permanece activo intacto
      expect(find.byKey(const Key('p011_delete_item_btn_f_caries_14')), findsOneWidget);
      expect(find.byKey(const Key('edit_price_btn_f_caries_14')), findsOneWidget);

      // Conteo actualizado
      expect(find.textContaining('1 Procedimiento(s) Activo(s)'), findsOneWidget);
      expect(find.textContaining('1 excluido'), findsWidgets);
      expect(find.text('1 activos (2 total)'), findsOneWidget);

      // Total estimado recalcula automáticamente excluyendo los 120.00: queda 350.00
      expect(find.text('S/ 350.00'), findsWidgets);
      expect(find.text('1 tratamientos activos (1 excluidos)'), findsOneWidget);
    });

    testWidgets('3. Al pulsar Restaurar: recupera aspecto normal, botones Editar/Eliminar y se reincorpora al total', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Excluir f_caries_35
      await tester.tap(find.byKey(const Key('p011_delete_item_btn_f_caries_35')));
      await tester.pumpAndSettle();
      expect(find.text('S/ 350.00'), findsWidgets);

      // Ahora restaurar f_caries_35
      await tester.tap(find.byKey(const Key('p011_restore_item_btn_f_caries_35')));
      await tester.pumpAndSettle();

      // Desaparece badge de exclusión
      expect(find.text('Excluido del plan'), findsNothing);

      // Recupera botones originales
      expect(find.byKey(const Key('p011_delete_item_btn_f_caries_35')), findsOneWidget);
      expect(find.byKey(const Key('edit_price_btn_f_caries_35')), findsOneWidget);
      expect(find.byKey(const Key('p011_restore_item_btn_f_caries_35')), findsNothing);

      // Reincorpora precio: total vuelve a 470.00
      expect(find.text('S/ 470.00'), findsOneWidget);
      expect(find.text('2 activos (2 total)'), findsOneWidget);
    });

    testWidgets('4. Si se excluyen todos los procedimientos (0 activos): bloquea generación con SnackBar requerido', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestWidget());
      await tester.pumpAndSettle();

      // Excluir ambos procedimientos
      await tester.tap(find.byKey(const Key('p011_delete_item_btn_f_caries_35')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('p011_delete_item_btn_f_caries_14')));
      await tester.pumpAndSettle();

      // Conteo en 0 activos
      expect(find.text('0 activos (2 total)'), findsOneWidget);
      expect(find.text('S/ 0.00'), findsOneWidget);

      // Intentar presionar «Generar y Previsualizar Plan (O-012)»
      await tester.tap(find.byKey(const Key('generate_and_preview_plan_btn')));
      await tester.pumpAndSettle();

      // Debe mostrar el SnackBar de validación requerido
      expect(find.text('Debes tener al menos un procedimiento activo para generar el plan.'), findsOneWidget);
    });
  });
}
