import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patient_3d_model.dart';
import 'package:frontend/features/patients/data/patient_3d_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart';
import 'package:frontend/features/patients/presentation/widgets/real_tooth_3d_viewer_widget.dart';
import 'package:frontend/features/patients/presentation/widgets/tooth_3d_card_widget.dart';

void main() {
  group('1. Mapeo de Modelos 3D GLB y Severidad Clínica D0 a D4', () {
    test('1.1. getToothGlbAssetPath mapea correctamente las 32 piezas FDI a sus archivos GLB', () {
      const superiorTeeth = [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28];
      const inferiorTeeth = [48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38];

      // Verificar que los dientes superiores generen rutas '_superior.glb'
      for (final fdi in superiorTeeth) {
        final pathD0 = getToothGlbAssetPath(fdi, ToothSeverity3D.none);
        expect(pathD0, startsWith('assets/models/d0/'));
        expect(pathD0, endsWith('_superior.glb'));

        final pathD4 = getToothGlbAssetPath(fdi, ToothSeverity3D.d4);
        expect(pathD4, startsWith('assets/models/d4/'));
        expect(pathD4, endsWith('_superior.glb'));
      }

      // Verificar que los dientes inferiores generen rutas '_inferior.glb'
      for (final fdi in inferiorTeeth) {
        final pathD0 = getToothGlbAssetPath(fdi, ToothSeverity3D.none);
        expect(pathD0, startsWith('assets/models/d0/'));
        expect(pathD0, endsWith('_inferior.glb'));

        final pathD3 = getToothGlbAssetPath(fdi, ToothSeverity3D.d3);
        expect(pathD3, startsWith('assets/models/d3/'));
        expect(pathD3, endsWith('_inferior.glb'));
      }
    });

    test('1.2. Mapeo de severidades D0, D1, D2, D3 y D4 a sus carpetas y etiquetas clínicas', () {
      expect(ToothSeverity3D.none.folderName, equals('d0'));
      expect(ToothSeverity3D.d1.folderName, equals('d1'));
      expect(ToothSeverity3D.d2.folderName, equals('d2'));
      expect(ToothSeverity3D.d3.folderName, equals('d3'));
      expect(ToothSeverity3D.d4.folderName, equals('d4'));

      expect(ToothSeverity3D.none.clinicalFullLabel, equals('D0 · Sin hallazgo activo'));
      expect(ToothSeverity3D.d1.clinicalFullLabel, equals('D1 · Leve'));
      expect(ToothSeverity3D.d2.clinicalFullLabel, equals('D2 · Moderado'));
      expect(ToothSeverity3D.d3.clinicalFullLabel, equals('D3 · Severo'));
      expect(ToothSeverity3D.d4.clinicalFullLabel, equals('D4 · Crítico'));
    });

    test('1.3. Anatomías anatómicas específicas por posición FDI', () {
      expect(getToothGlbAssetPath(11, ToothSeverity3D.none), equals('assets/models/d0/incisivo_central_superior.glb'));
      expect(getToothGlbAssetPath(12, ToothSeverity3D.d1), equals('assets/models/d1/incisivo_lateral_superior.glb'));
      expect(getToothGlbAssetPath(13, ToothSeverity3D.d2), equals('assets/models/d2/canino_superior.glb'));
      expect(getToothGlbAssetPath(14, ToothSeverity3D.d3), equals('assets/models/d3/primer_premolar_superior.glb'));
      expect(getToothGlbAssetPath(15, ToothSeverity3D.d4), equals('assets/models/d4/segundo_premolar_superior.glb'));
      expect(getToothGlbAssetPath(16, ToothSeverity3D.none), equals('assets/models/d0/primer_molar_superior.glb'));
      expect(getToothGlbAssetPath(17, ToothSeverity3D.d1), equals('assets/models/d1/segundo_molar_superior.glb'));
      expect(getToothGlbAssetPath(18, ToothSeverity3D.d2), equals('assets/models/d2/tercer_molar_superior.glb'));

      expect(getToothGlbAssetPath(41, ToothSeverity3D.none), equals('assets/models/d0/incisivo_central_inferior.glb'));
      expect(getToothGlbAssetPath(43, ToothSeverity3D.d3), equals('assets/models/d3/canino_inferior.glb'));
      expect(getToothGlbAssetPath(46, ToothSeverity3D.d4), equals('assets/models/d4/primer_molar_inferior.glb'));
      expect(getToothGlbAssetPath(48, ToothSeverity3D.d2), equals('assets/models/d2/tercer_molar_inferior.glb'));
    });
  });

  group('2. Componente Tooth3DCardWidget y Visor 3D', () {
    testWidgets('2.1. Renderiza modelo 3D en tarjeta seleccionada con FDI y severidad D0', (tester) async {
      final tooth = ToothEvolutionItem(
        fdi: 11,
        anatomicalName: 'Incisivo central superior derecho',
        maxilla: 'S',
        hasFindings: false,
        severity: ToothSeverity3D.none,
        priority: 'BAJA',
        condition: 'Pieza sana',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 170,
                height: 220,
                child: Tooth3DCardWidget(
                  tooth: tooth,
                  isSelected: true,
                  isTest: true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Pieza 11'), findsOneWidget);
      expect(find.text('D0 · Sano'), findsOneWidget);
      expect(find.byKey(const Key('real_tooth_3d_model_11')), findsOneWidget);
      expect(find.byKey(const Key('real_tooth_3d_badge_11')), findsOneWidget);
      expect(find.text('GLB: D0'), findsOneWidget);
    });

    testWidgets('2.2. Renderiza modelo 3D con severidad D3 y prioridad alta', (tester) async {
      final tooth = ToothEvolutionItem(
        fdi: 46,
        anatomicalName: 'Primer molar inferior derecho',
        maxilla: 'I',
        hasFindings: true,
        severity: ToothSeverity3D.d3,
        priority: 'ALTA',
        condition: 'Caries Oclusal Severa',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 170,
                height: 220,
                child: Tooth3DCardWidget(
                  tooth: tooth,
                  isSelected: true,
                  isTest: true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Pieza 46'), findsOneWidget);
      expect(find.text('D3 · Severo'), findsOneWidget);
      expect(find.byKey(const Key('real_tooth_3d_model_46')), findsOneWidget);
      expect(find.text('GLB: D3'), findsOneWidget);
    });

    testWidgets('2.3. Soporta múltiples planes y permite override de severidad para 3D', (tester) async {
      final tooth = ToothEvolutionItem(
        fdi: 14,
        anatomicalName: 'Primer premolar superior derecho',
        maxilla: 'S',
        hasFindings: true,
        severity: ToothSeverity3D.d2,
        priority: 'MEDIA',
        condition: 'Caries D2',
        planEntries: [
          ToothPlanEntry(
            planId: 'plan-1',
            planShortId: 'P1',
            budgetId: 'b1',
            planVersion: 1,
            planTitle: 'Plan A',
            severity: ToothSeverity3D.d1,
            priority: 'BAJA',
            condition: 'Caries D1',
          ),
          ToothPlanEntry(
            planId: 'plan-2',
            planShortId: 'P2',
            budgetId: 'b2',
            planVersion: 1,
            planTitle: 'Plan B',
            severity: ToothSeverity3D.d3,
            priority: 'ALTA',
            condition: 'Caries D3',
          ),
        ],
      );

      // Con overrideSeverity = D3
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 170,
                height: 220,
                child: Tooth3DCardWidget(
                  tooth: tooth,
                  isSelected: true,
                  overrideSeverity: ToothSeverity3D.d3,
                  isTest: true,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Pieza 14'), findsOneWidget);
      expect(find.text('D3 (2 planes)'), findsOneWidget);
      expect(find.text('GLB: D3'), findsOneWidget);
    });
  });

  group('3. Integración en Pantalla P-020 (Modelo Dental 3D Evolutivo)', () {
    testWidgets('3.1. Carga la pantalla P-020, muestra el carrusel y las arcadas Superior e Inferior', (tester) async {
      final testRepo = Patient3DRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(
            repository: testRepo,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verificar elementos principales de la pantalla P-020
      expect(find.text('Modelo Dental 3D Evolutivo'), findsOneWidget);
      expect(find.text('Arcada Superior (16)'), findsOneWidget);
      expect(find.text('Arcada Inferior (16)'), findsOneWidget);
      expect(find.text('Evolución Longitudinal'), findsOneWidget);
      expect(find.text('Progreso de Alineación'), findsOneWidget);
      expect(find.text('Ver Plan de Tratamiento'), findsOneWidget);

      // Verificar que los botones laterales existan
      expect(find.byTooltip('Pieza anterior'), findsOneWidget);
      expect(find.byTooltip('Pieza siguiente'), findsOneWidget);
    });

    testWidgets('3.2. Cambio de arcada Superior a Inferior actualiza las piezas FDI', (tester) async {
      final testRepo = Patient3DRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(
            repository: testRepo,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Inicialmente en Arcada Superior
      expect(find.text('Maxilar Superior'), findsOneWidget);

      // Tocar botón Arcada Inferior (16)
      await tester.tap(find.text('Arcada Inferior (16)'));
      await tester.pumpAndSettle();

      // Ahora muestra Mandíbula Inferior
      expect(find.text('Mandíbula Inferior'), findsOneWidget);
    });
  });
}

