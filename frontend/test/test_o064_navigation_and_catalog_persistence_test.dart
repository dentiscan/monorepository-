import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o009_add_treatment_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o064_add_treatment_condition_screen.dart';

void main() {
  group('DentiScan — Pruebas de Navegación O-064 y Persistencia de Catálogo', () {
    final mockAvailableFindings = [
      {
        'id': 'f_14',
        'caries_id': 'f_14',
        'tooth_fdi': 14,
        'procedure': 'Resina Oclusal',
        'description': 'Caries oclusal en premolar',
        'severity': 'D2',
        'priority': 'Media',
        'price': 350.0,
      },
      {
        'id': 'f_43',
        'caries_id': 'f_43',
        'tooth_fdi': 43,
        'procedure': 'Incrustación Cerámica',
        'description': 'Lesión cervical profunda',
        'severity': 'D3',
        'priority': 'Alta',
        'price': 350.0,
      },
      {
        'id': 'f_41',
        'caries_id': 'f_41',
        'tooth_fdi': 41,
        'procedure': 'Sellante Dental',
        'description': 'Fosa profunda susceptible',
        'severity': 'D1',
        'priority': 'Baja',
        'price': 350.0,
      },
    ];

    // -------------------------------------------------------------------------
    // CORRECCIÓN 1: Encabezado «TRATAMIENTO POR HALLAZGO CLÍNICO» clicable
    // -------------------------------------------------------------------------
    testWidgets('Corrección 1: Encabezado TRATAMIENTO POR HALLAZGO CLÍNICO abre flujo O-009 directamente', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O064AddTreatmentConditionScreen(
            patientId: 'patient-test-corr1',
            patientName: 'Carlos Mendoza Prado',
            availableFindings: mockAvailableFindings,
            treatmentRepository: TreatmentRepository(),
            budgetRepository: BudgetRepository(isTest: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TRATAMIENTO POR HALLAZGO CLÍNICO'), findsOneWidget);
      expect(find.text('3 hallazgo(s) activo(s) en odontograma'), findsOneWidget);

      // Clic directo sobre el encabezado
      await tester.tap(find.byKey(const Key('treatment_by_finding_btn')));
      await tester.pumpAndSettle();

      // Debe abrir O009AddTreatmentScreen con el título configurado
      expect(find.byType(O009AddTreatmentScreen), findsOneWidget);
      expect(find.text('Añadir por Hallazgo Clínico'), findsOneWidget);
      expect(find.textContaining('Pieza 14'), findsWidgets);
    });

    // -------------------------------------------------------------------------
    // CORRECCIÓN 2: Tarjetas de hallazgos son solo informativas (solo lectura)
    // -------------------------------------------------------------------------
    testWidgets('Corrección 2: Tarjetas de hallazgos en O-064 son de solo lectura y no muestran botón añadir', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O064AddTreatmentConditionScreen(
            patientId: 'patient-test-corr2',
            patientName: 'Carlos Mendoza Prado',
            availableFindings: mockAvailableFindings,
            treatmentRepository: TreatmentRepository(),
            budgetRepository: BudgetRepository(isTest: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que NO existe ningún icono add_circle_outline en las tarjetas
      expect(find.byIcon(Icons.add_circle_outline), findsNothing);

      // Verificar existencia de badges de validación informativa
      expect(find.text('Validado'), findsNWidgets(3));
      expect(find.byIcon(Icons.check_circle_outline), findsNWidgets(3));

      // Verificar que se visualizan las piezas dentales
      expect(find.text('Pieza 14'), findsOneWidget);
      expect(find.text('Pieza 43'), findsOneWidget);
      expect(find.text('Pieza 41'), findsOneWidget);

      // Al tocar la tarjeta de hallazgo no navega ni altera el estado (solo lectura)
      await tester.tap(find.byKey(const Key('finding_card_f_14')));
      await tester.pumpAndSettle();
      expect(find.byType(O009AddTreatmentScreen), findsNothing);
      expect(find.byType(O064AddTreatmentConditionScreen), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // CORRECCIÓN 3: Visualización de tratamientos de catálogo en O-064
    // -------------------------------------------------------------------------
    testWidgets('Corrección 3: O-064 visualiza resumen de catálogo o mensaje discreto cuando está vacío', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // Caso A: Sin tratamientos de catálogo
      await tester.pumpWidget(
        MaterialApp(
          home: O064AddTreatmentConditionScreen(
            patientId: 'patient-test-corr3a',
            patientName: 'Carlos Mendoza Prado',
            currentPlanItems: const [],
            treatmentRepository: TreatmentRepository(),
            budgetRepository: BudgetRepository(isTest: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No hay procedimientos de catálogo añadidos aún en este plan.'), findsOneWidget);

      // Caso B: Con 1 tratamiento de catálogo en el borrador
      final catalogPlanItem = BudgetItemModel(
        id: 'cat_bleaching_01',
        procedureName: 'Blanqueamiento Dental',
        toothNumber: null,
        unitPrice: 350.0,
        quantity: 1,
        subtotal: 350.0,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O064AddTreatmentConditionScreen(
            patientId: 'patient-test-corr3b',
            patientName: 'Carlos Mendoza Prado',
            currentPlanItems: [catalogPlanItem],
            itemMetadata: const {
              'cat_bleaching_01': {
                'duration': '30 minutos',
                'is_general_service': true,
              },
            },
            treatmentRepository: TreatmentRepository(),
            budgetRepository: BudgetRepository(isTest: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 procedimiento(s) de catálogo en el plan'), findsOneWidget);
      expect(find.text('Blanqueamiento Dental'), findsOneWidget);
      expect(find.text('S/ 350.00'), findsOneWidget);
      expect(find.text('Sin pieza FDI asociada'), findsOneWidget);

      // Clic en encabezado de catálogo abre O-009 en modo catálogo
      await tester.tap(find.byKey(const Key('treatment_by_catalog_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O009AddTreatmentScreen), findsOneWidget);
      expect(find.text('Añadir desde Catálogo'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // CORRECCIÓN 4: Persistencia y recuperación total de 4 ítems en O-011
    // -------------------------------------------------------------------------
    testWidgets('Corrección 4: O-011 recupera 4 tratamientos (3 FDI + 1 Catálogo) por S/ 1,400.00 al editar plan publicado', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final budgetRepo = BudgetRepository(isTest: true);

      // Crear un presupuesto publicado (status == 'SENT') con 4 tratamientos:
      // 3 con pieza FDI a S/ 350.00 + 1 catálogo sin pieza a S/ 350.00 = Total S/ 1,400.00
      final publishedBudget = await budgetRepo.createBudget(
        patientId: 'patient-corr4',
        title: 'Plan Integral con Catálogo',
        treatmentDurationValue: 6,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'item_fdi_14',
            procedureName: 'Resina Oclusal',
            toothNumber: 14,
            unitPrice: 350.0,
            quantity: 1,
            subtotal: 350.0,
          ),
          BudgetItemModel(
            id: 'item_fdi_43',
            procedureName: 'Incrustación Cerámica',
            toothNumber: 43,
            unitPrice: 350.0,
            quantity: 1,
            subtotal: 350.0,
          ),
          BudgetItemModel(
            id: 'item_fdi_41',
            procedureName: 'Sellante Dental',
            toothNumber: 41,
            unitPrice: 350.0,
            quantity: 1,
            subtotal: 350.0,
          ),
          BudgetItemModel(
            id: 'item_catalog_blanqueamiento',
            procedureName: 'Blanqueamiento Dental',
            toothNumber: null,
            unitPrice: 350.0,
            quantity: 1,
            subtotal: 350.0,
            notes: 'Sin pieza FDI asociada. Procedimiento general de catálogo.',
          ),
        ],
      );

      // Marcar como SENT (publicado al chat)
      await budgetRepo.sendBudget(publishedBudget.id);

      // Abrir O011TreatmentPlanScreen simulando el clic en «Editar plan»
      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-corr4',
            patientName: 'Carlos Mendoza Prado',
            initialBudgetId: publishedBudget.id,
            budgetRepository: budgetRepo,
            treatmentRepository: TreatmentRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que los 4 tratamientos están presentes en pantalla
      expect(find.text('Resina Oclusal'), findsOneWidget);
      expect(find.text('Incrustación Cerámica'), findsOneWidget);
      expect(find.text('Sellante Dental'), findsOneWidget);
      expect(find.text('Blanqueamiento Dental'), findsOneWidget);

      // Verificar las piezas FDI y el servicio general
      expect(find.text('Pieza 14'), findsOneWidget);
      expect(find.text('Pieza 43'), findsOneWidget);
      expect(find.text('Pieza 41'), findsOneWidget);
      expect(find.text('Servicio General'), findsOneWidget);

      // Verificar conteo de 4 tratamientos activos
      expect(find.textContaining('4 tratamientos activos'), findsOneWidget);

      // Verificar el total exacto S/ 1,400.00
      expect(find.text('S/ 1400.00'), findsOneWidget);
    });
  });
}

