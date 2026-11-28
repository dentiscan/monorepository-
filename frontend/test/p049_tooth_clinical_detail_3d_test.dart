import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patient_3d_model.dart';
import 'package:frontend/features/patients/presentation/screens/p049_tooth_clinical_detail_screen.dart';
import 'package:frontend/features/patients/presentation/widgets/real_tooth_3d_viewer_widget.dart';
import 'package:frontend/features/patients/presentation/widgets/tooth_3d_card_widget.dart';

void main() {
  group('P-049 · Visor Dental 3D Real para Paciente y Odontólogo', () {
    testWidgets('1. Renderiza RealTooth3DViewerWidget para pieza D0 (sano) y NO el dibujo 2D', (tester) async {
      final healthyTooth = ToothEvolutionItem(
        fdi: 27,
        anatomicalName: 'Segundo molar superior izquierdo',
        maxilla: 'S',
        condition: 'Pieza sana sin hallazgos patológicos activos',
        severity: ToothSeverity3D.none,
        procedureDurationMinutes: 0,
        dentistNotes: 'Control preventivo. Esmalte íntegro.',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: P049ToothClinicalDetailScreen(
            tooth: healthyTooth,
            isDentistView: true,
            isTest: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que se renderiza el visor 3D real
      expect(find.byType(RealTooth3DViewerWidget), findsOneWidget);
      expect(find.byKey(const Key('real_tooth_3d_model_27')), findsOneWidget);
      expect(find.byKey(const Key('real_tooth_3d_badge_27')), findsOneWidget);
      expect(find.text('GLB: D0'), findsOneWidget);

      // Verificar ruta de asset GLB real D0
      final assetTextFinder = find.byKey(const Key('real_tooth_3d_asset_27'));
      expect(assetTextFinder, findsOneWidget);
      final assetText = tester.widget<Text>(assetTextFinder);
      expect(assetText.data, equals('assets/models/d0/segundo_molar_superior.glb'));

      // Verificar que el dibujo 2D ya NO existe
      expect(find.byType(StylizedTooth3DPainter), findsNothing);

      // Verificar nombre anatómico y FDI
      expect(find.text('Segundo molar superior izquierdo'), findsOneWidget);
      expect(find.text('Nomenclatura FDI: Pieza 27'), findsOneWidget);
      expect(find.text('Arcada Superior'), findsOneWidget);
      expect(find.text('Sin hallazgos activos'), findsOneWidget);
    });

    testWidgets('2. Renderiza RealTooth3DViewerWidget para pieza D1 (leve) con lesión y severidad D1', (tester) async {
      final d1Tooth = ToothEvolutionItem(
        fdi: 38,
        anatomicalName: 'Tercer molar inferior izquierdo',
        maxilla: 'I',
        condition: 'Caries adamantina oclusal incipiente (ICDAS 1-2)',
        severity: ToothSeverity3D.d1,
        hasFindings: true,
        priority: 'MEDIA',
        treatmentName: 'Remineralización con barniz de flúor y sellante terapéutico',
        procedureDurationMinutes: 25,
        dentistNotes: 'Lesión superficial en fosa distal. Aplicar ionómero protector.',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: P049ToothClinicalDetailScreen(
            tooth: d1Tooth,
            isDentistView: false,
            isTest: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que se renderiza el visor 3D con severidad D1
      expect(find.byType(RealTooth3DViewerWidget), findsOneWidget);
      expect(find.byKey(const Key('real_tooth_3d_model_38')), findsOneWidget);
      expect(find.byKey(const Key('real_tooth_3d_badge_38')), findsOneWidget);
      expect(find.text('GLB: D1'), findsOneWidget);

      // Verificar ruta de asset GLB real D1
      final assetTextFinder = find.byKey(const Key('real_tooth_3d_asset_38'));
      expect(assetTextFinder, findsOneWidget);
      final assetText = tester.widget<Text>(assetTextFinder);
      expect(assetText.data, equals('assets/models/d1/tercer_molar_inferior.glb'));

      // Verificar arcada inferior y etiquetas
      expect(find.text('Arcada Inferior'), findsOneWidget);
      expect(find.text('D1 · Leve'), findsOneWidget);
      expect(find.text('Nomenclatura FDI: Pieza 38'), findsOneWidget);
      expect(find.text('Tercer molar inferior izquierdo'), findsOneWidget);
      expect(find.text('Caries adamantina oclusal incipiente (ICDAS 1-2)'), findsOneWidget);
      expect(find.text('Remineralización con barniz de flúor y sellante terapéutico'), findsOneWidget);
      expect(find.text('25 minutos aprox.'), findsOneWidget);
    });

    testWidgets('3. Control interactivo de rotación 360° (Pausar/Rotar 3D)', (tester) async {
      final tooth = ToothEvolutionItem(
        fdi: 11,
        anatomicalName: 'Incisivo central superior derecho',
        maxilla: 'S',
        condition: 'Pieza íntegra',
        severity: ToothSeverity3D.none,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: P049ToothClinicalDetailScreen(
            tooth: tooth,
            isDentistView: true,
            isTest: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final toggleKey = find.byKey(const Key('real_tooth_3d_toggle_rotation_11'));
      final stateKey = find.byKey(const Key('real_tooth_3d_rotation_state_11'));

      expect(toggleKey, findsOneWidget);
      expect(stateKey, findsOneWidget);

      // Estado inicial: rotando (botón indica "Pausar 3D")
      expect(tester.widget<Text>(stateKey).data, equals('Pausar 3D'));

      // Tocar botón para pausar
      await tester.tap(toggleKey);
      await tester.pumpAndSettle();

      // Estado pausado: botón indica "Rotar 3D"
      expect(tester.widget<Text>(stateKey).data, equals('Rotar 3D'));

      // Tocar nuevamente para reanudar rotación
      await tester.tap(toggleKey);
      await tester.pumpAndSettle();

      // Vuelve a "Pausar 3D"
      expect(tester.widget<Text>(stateKey).data, equals('Pausar 3D'));
    });

    testWidgets('4. Soporte para múltiples planes de tratamiento en la misma pieza', (tester) async {
      final multiPlanTooth = ToothEvolutionItem(
        fdi: 36,
        anatomicalName: 'Primer molar inferior izquierdo',
        maxilla: 'I',
        condition: 'Lesión multivariante',
        severity: ToothSeverity3D.d2,
        planEntries: [
          ToothPlanEntry(
            planId: 'plan-uuid-001',
            planShortId: 'P101',
            budgetId: 'budget-uuid-001',
            planTitle: 'Plan de Prevención',
            planVersion: 1,
            condition: 'Caries en esmalte fosa oclusal',
            severity: ToothSeverity3D.d1,
            priority: 'MEDIA',
            treatmentName: 'Sellante de fosas y fisuras',
            procedureDurationMinutes: 20,
            dentistNotes: 'Fase preventiva aprobada.',
          ),
          ToothPlanEntry(
            planId: 'plan-uuid-002',
            planShortId: 'P102',
            budgetId: 'budget-uuid-002',
            planTitle: 'Plan Restaurador',
            planVersion: 2,
            condition: 'Afectación dentinaria mesial',
            severity: ToothSeverity3D.d2,
            priority: 'ALTA',
            treatmentName: 'Restauración con resina compuesta',
            procedureDurationMinutes: 40,
            dentistNotes: 'Fase restauradora prioritaria.',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: P049ToothClinicalDetailScreen(
            tooth: multiPlanTooth,
            isDentistView: true,
            isTest: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Encabezado de múltiples planes
      expect(find.text('Diagnóstico Clínico (2 planes registrados)'), findsOneWidget);

      // Verificación de Plan 1
      expect(find.text('Plan #P101 · v1'), findsOneWidget);
      expect(find.text('D1 · Prioridad MEDIA'), findsOneWidget);
      expect(find.text('Caries en esmalte fosa oclusal'), findsOneWidget);
      expect(find.text('Sellante de fosas y fisuras'), findsOneWidget);
      expect(find.text('Fase preventiva aprobada.'), findsOneWidget);

      // Verificación de Plan 2
      expect(find.text('Plan #P102 · v2'), findsOneWidget);
      expect(find.text('D2 · Prioridad ALTA'), findsOneWidget);
      expect(find.text('Afectación dentinaria mesial'), findsOneWidget);
      expect(find.text('Restauración con resina compuesta'), findsOneWidget);
      expect(find.text('Fase restauradora prioritaria.'), findsOneWidget);
    });

    testWidgets('5. Botones de acción y navegación según rol', (tester) async {
      final tooth = ToothEvolutionItem(
        fdi: 21,
        anatomicalName: 'Incisivo central superior izquierdo',
        maxilla: 'S',
        condition: 'Sano',
        severity: ToothSeverity3D.none,
      );

      // Verificación en modo odontólogo
      await tester.pumpWidget(
        MaterialApp(
          home: P049ToothClinicalDetailScreen(
            tooth: tooth,
            planId: 'test-plan',
            budgetId: 'test-budget',
            patientId: 'test-patient',
            isDentistView: true,
            isTest: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ver Plan de Tratamiento Completo'), findsOneWidget);
      expect(find.text('Volver al Modelo 3D'), findsOneWidget);

      // Verificación en modo paciente
      await tester.pumpWidget(
        MaterialApp(
          home: P049ToothClinicalDetailScreen(
            tooth: tooth,
            planId: 'test-plan',
            budgetId: 'test-budget',
            patientId: 'test-patient',
            isDentistView: false,
            isTest: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ver Plan de Tratamiento Completo'), findsOneWidget);
      expect(find.text('Volver al Modelo 3D'), findsOneWidget);
    });
  });
}
