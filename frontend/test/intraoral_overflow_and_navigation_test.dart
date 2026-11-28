import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p006_intraoral_evaluation_results_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p018_intraoral_detail_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p059_share_evaluation_screen.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IntraoralRepository mockRepo;

  setUp(() {
    mockRepo = IntraoralRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );
  });

  IntraoralEvaluationModel createTestEvaluation({
    String topTriage = 'Cálculo / Sarro dental severo con acumulación interproximal',
    double confidence = 0.948,
  }) {
    return IntraoralEvaluationModel(
      evaluationId: 'eval-test-overflow-001',
      patientId: 'pat-test-01',
      clinicId: 'cli-test-01',
      createdAt: DateTime.now().toIso8601String(),
      status: 'COMPLETED',
      reviewStatus: 'PENDING_REVIEW',
      dentistNotes: 'Revisión prioritaria recomendada por acumulación de cálculo y posible lesión carioso interproximal.',
      summary: const {},
      clinicalGovernance: const {},
      views: {
        'frontal': IntraoralViewResultModel(
          photoView: 'frontal',
          imageUrl: '',
          analysisId: 'ana-001',
          imageQuality: const {},
          toothSegmentations: const [],
          summary: const {},
          triage: {
            'top_prediction': topTriage,
            'confidence': confidence,
            'probabilities': {
              topTriage: confidence,
              'Sano': 0.052,
            },
          },
          findings: [
            IntraoralFindingModel(
              label: 'calculus',
              labelEs: 'Cálculo dental con acumulación subgingival moderada',
              confidence: 0.923,
              box: [100, 200, 300, 400],
              boxNormalized: const {},
              sourceModel: 'dentiscan_calculus_yolo',
            ),
            IntraoralFindingModel(
              label: 'caries',
              labelEs: 'Posible lesión de caries oclusal activa',
              confidence: 0.887,
              box: [400, 500, 600, 700],
              boxNormalized: const {},
              sourceModel: 'dentiscan_caries_yolo',
            ),
          ],
        ),
        'superior': IntraoralViewResultModel(
          photoView: 'superior',
          imageUrl: '',
          analysisId: 'ana-002',
          imageQuality: const {},
          toothSegmentations: const [],
          summary: const {},
          triage: {
            'top_prediction': 'Sano',
            'confidence': 0.98,
            'probabilities': {'Sano': 0.98},
          },
          findings: const [],
        ),
        'inferior': IntraoralViewResultModel(
          photoView: 'inferior',
          imageUrl: '',
          analysisId: 'ana-003',
          imageQuality: const {},
          toothSegmentations: const [],
          summary: const {},
          triage: {
            'top_prediction': 'Cálculo / Sarro dental',
            'confidence': 0.87,
            'probabilities': {'Cálculo / Sarro dental': 0.87},
          },
          findings: const [],
        ),
      },
    );
  }

  group('DentiScan — Pruebas de RenderFlex Overflow y Navegación P-060', () {
    testWidgets('1. P-018 / P-006: No genera RenderFlex overflow en pantalla estrecha (320dp)', (tester) async {
      // Configuramos pantalla estrecha (320px de ancho) donde ocurría el overflow
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final eval = createTestEvaluation(
        topTriage: 'Cálculo / Sarro dental y Gingivitis moderada',
        confidence: 0.965,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: P018IntraoralDetailScreen(
            evaluation: eval,
            repository: mockRepo,
            initialView: 'frontal',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que el widget renderizó sin excepciones de overflow
      expect(tester.takeException(), isNull);

      // Comprobar presencia de la tarjeta de Cribado de Imagen
      expect(find.text('Cribado de Imagen'), findsOneWidget);
      expect(find.textContaining('Resultado orientativo:'), findsOneWidget);
      expect(find.textContaining('Cálculo / Sarro dental'), findsOneWidget);

      // Comprobar que los porcentajes están debidamente formateados
      expect(find.text('92%'), findsOneWidget);
      expect(find.text('89%'), findsOneWidget);

      // Comprobar que las notas del odontólogo renderizan con Expanded
      expect(find.text('Observaciones de tu Odontólogo'), findsOneWidget);
      expect(find.textContaining('Revisión prioritaria recomendada'), findsOneWidget);

      // Verificar nuevamente cero excepciones
      expect(tester.takeException(), isNull);
    });

    testWidgets('2. P-021: No genera RenderFlex overflow en pantalla estrecha (320dp)', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final eval = createTestEvaluation();

      await tester.pumpWidget(
        MaterialApp(
          home: P021IntraoralPreliminaryScreen(
            evaluation: eval,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      expect(find.text('Evaluación Preliminar'), findsOneWidget);
      expect(find.text('Atención Recomendada'), findsOneWidget);
      expect(find.text('VISTAS CAPTURADAS (3)'), findsOneWidget);

      // Comprobar tarjetas de vistas
      expect(find.text('Vista Frontal'), findsOneWidget);
      expect(find.text('Arcada Superior'), findsOneWidget);
      expect(find.text('Arcada Inferior'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });

    testWidgets('3. P-059 / P-060: Diálogo flotante presenta ambos botones funcionales', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final eval = createTestEvaluation();

      await tester.pumpWidget(
        MaterialApp(
          home: P059ShareEvaluationScreen(
            evaluation: eval,
            repository: mockRepo,
            origin: 'scans',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pantalla P-059 cargada
      expect(find.text('Compartir Evaluación'), findsOneWidget);
      final shareBtn = find.byKey(const Key('p059_submit_evaluation_btn'));
      expect(shareBtn, findsOneWidget);

      // Pulsar Enviar a la Clínica
      await tester.tap(shareBtn);
      await tester.pumpAndSettle();

      // P-060: Modal Flotante de Confirmación
      expect(find.text('Evaluación Enviada'), findsOneWidget);
      expect(find.textContaining('han sido transmitidos a tu clínica'), findsOneWidget);

      // Botón A: «Ir a Mis escaneos»
      final scansBtn = find.byKey(const Key('p060_go_scans_btn'));
      expect(scansBtn, findsOneWidget);
      expect(find.text('Ir a Mis escaneos'), findsOneWidget);

      // Botón B: «Volver al inicio»
      final homeBtn = find.byKey(const Key('p060_back_home_btn'));
      expect(homeBtn, findsOneWidget);
      expect(find.text('Volver al inicio'), findsOneWidget);

      // Verificar que no hay overflow en el diálogo
      expect(tester.takeException(), isNull);

      // Pulsar Ir a Mis escaneos cierra el modal
      await tester.tap(scansBtn);
      await tester.pumpAndSettle();

      // El diálogo fue descartado
      expect(find.text('Evaluación Enviada'), findsNothing);
    });

    testWidgets('4. P-007: Tab de Escaneos (index 1) y PopScope hacia Inicio', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: P007PatientDashboardScreen(
              initialIndex: 1, // Escaneos
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe estar en Mis Escaneos (P-011)
      expect(find.text('Mis Escaneos'), findsOneWidget);
      expect(find.text('Nuevo Escaneo'), findsOneWidget);

      // Simular botón Volver del sistema / AppBar PopScope
      final dynamic widgetsAppState = tester.state(find.byType(WidgetsApp));
      await widgetsAppState.didPopRoute();
      await tester.pumpAndSettle();

      // Debe haber vuelto al Inicio (tab 0)
      expect(find.text('Inicio'), findsWidgets);
    });
  });
}
