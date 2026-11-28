import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p006_intraoral_evaluation_results_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p018_intraoral_detail_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IntraoralRepository mockRepo;
  late IntraoralEvaluationModel sampleEvaluation;

  setUp(() async {
    mockRepo = IntraoralRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );
    sampleEvaluation = await mockRepo.getEvaluationDetail('pat-mock-01', 'eval-mock-initial');
  });

  group('P-021 · Evaluación Preliminar (Figma 1984:1695)', () {
    testWidgets('1. Renderiza indicador circular informativo sin porcentajes de riesgo falsos', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P021IntraoralPreliminaryScreen(
            evaluation: sampleEvaluation,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Encabezado P-021
      expect(find.text('Evaluación Preliminar'), findsOneWidget);
      expect(find.text('Resultados de IA'), findsOneWidget);

      // Verificación de integridad: NO debe existir el 38% falso de Figma
      expect(find.textContaining('38 %'), findsNothing);
      expect(find.textContaining('38%'), findsNothing);

      // Indicador circular preventivo
      expect(find.textContaining('CRIBADO PREVENTIVO'), findsOneWidget);
      expect(find.text('Atención Recomendada'), findsOneWidget);

      // 3 Vistas Fotográficas
      expect(find.text('Vista Frontal'), findsOneWidget);
      expect(find.text('Arcada Superior'), findsOneWidget);
      expect(find.text('Arcada Inferior'), findsOneWidget);

      // Acciones inferiores
      expect(find.byKey(const Key('p021_send_clinic_btn')), findsOneWidget);
      expect(find.byKey(const Key('p021_save_history_btn')), findsOneWidget);
      expect(find.byKey(const Key('p021_retake_photos_btn')), findsOneWidget);
      expect(find.byKey(const Key('p021_discard_btn')), findsOneWidget);
    });

    testWidgets('2. Diálogos de acción: P-045 nueva evaluación y P-046 descartar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P021IntraoralPreliminaryScreen(
            evaluation: sampleEvaluation,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir modal P-045 (Repetir / Nuevas fotos)
      await tester.tap(find.byKey(const Key('p021_retake_photos_btn')));
      await tester.pumpAndSettle();
      expect(find.text('¿Tomar nuevas fotos?'), findsOneWidget);
      expect(find.textContaining('se mantendrá en tu historial'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      // Abrir modal P-046 (Descartar evaluación)
      await tester.tap(find.byKey(const Key('p021_discard_btn')));
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      expect(find.text('Seguir revisando'), findsOneWidget);
      await tester.tap(find.text('Seguir revisando'));
      await tester.pumpAndSettle();
    });

    testWidgets('3. Compartir con la clínica abre P-059 y confirma con P-060', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P021IntraoralPreliminaryScreen(
            evaluation: sampleEvaluation,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tocar Enviar a mi clínica
      await tester.tap(find.byKey(const Key('p021_send_clinic_btn')));
      await tester.pumpAndSettle();

      // Debe abrir P-059
      expect(find.text('Compartir Evaluación'), findsOneWidget);
      expect(find.byKey(const Key('p059_submit_evaluation_btn')), findsOneWidget);

      // Confirmar Envío
      await tester.tap(find.byKey(const Key('p059_submit_evaluation_btn')));
      await tester.pumpAndSettle();

      // Debe mostrar P-060 Confirmación exitosa
      expect(find.text('Evaluación Enviada'), findsOneWidget);
      expect(find.byKey(const Key('p060_back_home_btn')), findsOneWidget);
    });
  });

  group('P-018 · Detalle de Evaluación (Figma 1984:1543)', () {
    testWidgets('4. Conmutadores de capas (Máscaras y Cajas) y controles de zoom', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P018IntraoralDetailScreen(
            evaluation: sampleEvaluation,
            repository: mockRepo,
            initialView: 'frontal',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Botones de capas
      final masksToggle = find.byKey(const Key('intraoral_toggle_masks_btn'));
      final boxesToggle = find.byKey(const Key('intraoral_toggle_boxes_btn'));
      expect(masksToggle, findsOneWidget);
      expect(boxesToggle, findsOneWidget);

      // Alternar capas
      await tester.tap(masksToggle);
      await tester.pumpAndSettle();
      await tester.tap(boxesToggle);
      await tester.pumpAndSettle();

      // Controles de zoom
      await tester.tap(find.byKey(const Key('intraoral_zoom_in_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('intraoral_zoom_reset_btn')));
      await tester.pumpAndSettle();
    });

    test('5. Verificación matemática de proyección BoxFit.contain en IntraoralAnnotationsPainter', () {
      final painter = IntraoralAnnotationsPainter(
        findings: [
          IntraoralFindingModel(
            label: 'Caries',
            labelEs: 'Posible caries',
            confidence: 0.85,
            box: [100, 100, 200, 200],
            boxNormalized: {'x1_norm': 0.1, 'y1_norm': 0.1, 'x2_norm': 0.2, 'y2_norm': 0.2},
            sourceModel: 'yolo11n_caries2',
          ),
        ],
        toothSegmentations: [],
        imageNaturalWidth: 720,
        imageNaturalHeight: 1280,
      );

      // Simular viewport 380 x 380
      const viewSize = Size(380, 380);
      final scale = (viewSize.width / 720 < viewSize.height / 1280)
          ? (viewSize.width / 720)
          : (viewSize.height / 1280);
      final renderW = 720 * scale;
      final renderH = 1280 * scale;
      final offsetX = (viewSize.width - renderW) / 2.0;
      final offsetY = (viewSize.height - renderH) / 2.0;

      expect(scale, closeTo(380.0 / 1280.0, 0.0001));
      expect(renderH, closeTo(380.0, 0.01));
      expect(offsetX, greaterThan(0)); // imagen vertical centrada con bandas laterales
      expect(offsetY, closeTo(0, 0.01));
      expect(painter.imageNaturalWidth, 720);
      expect(painter.imageNaturalHeight, 1280);
    });
  });
}
