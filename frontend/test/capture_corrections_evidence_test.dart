import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p018_intraoral_detail_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';
import 'package:frontend/features/registration_patient/domain/models/intraoral_photo_adjustment_model.dart';
import 'package:frontend/features/registration_patient/presentation/utils/intraoral_image_transformer.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IntraoralRepository mockRepo;
  late File frontalFile;
  late File superiorFile;
  late File inferiorFile;
  late File croppedFrontalFile;
  late File croppedSuperiorFile;
  late File croppedInferiorFile;

  setUpAll(() async {
    frontalFile = File('assets/images/intraoral_guides/guia_frontal.jpg');
    superiorFile = File('assets/images/intraoral_guides/guia_arcada_superior.jpg');
    inferiorFile = File('assets/images/intraoral_guides/guia_arcada_inferior.jpg');

    // Generar recortes clínicos reales para las miniaturas de P-044
    croppedFrontalFile = await IntraoralImageTransformer.cropCameraCapture(photoFile: frontalFile, step: 1);
    croppedSuperiorFile = await IntraoralImageTransformer.cropCameraCapture(photoFile: superiorFile, step: 2);
    croppedInferiorFile = await IntraoralImageTransformer.cropCameraCapture(photoFile: inferiorFile, step: 3);

    mockRepo = IntraoralRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );
  });

  Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData!.buffer.asUint8List();

      final fileArtifact = File('$artifactDir/$filename');
      await fileArtifact.writeAsBytes(bytes);
    });
  }

  group('Evidencias Visuales: Controles Centrados, Legibilidad P-044 y Recorte Clínico Único', () {
    testWidgets('160: P-005 Captura Frontal - Disparador Centrado sin Flecha de Avance', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P005FrontalCaptureScreen(
              patientId: 'pat-evidence-01',
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paso 1 de 3 • Captura Frontal'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
      expect(find.byIcon(Icons.camera_alt_rounded), findsOneWidget);

      await saveScreenshot(tester, repaintKey, '160_capture_step1_centered_button_no_arrow.png');
    });

    testWidgets('161: P-005 Captura Confirmada - Botón Check Central y Acciones Laterales Balanceadas', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P005FrontalCaptureScreen(
              patientId: 'pat-evidence-01',
              repository: mockRepo,
              initialPhotos: {
                'frontal': croppedFrontalFile.path,
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byKey(const Key('p005_repeat_button')), findsOneWidget);
      expect(find.byKey(const Key('p005_gallery_button')), findsOneWidget);
      expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);

      await saveScreenshot(tester, repaintKey, '161_capture_step1_confirmed_check_button.png');
    });

    testWidgets('162: P-044 Revisión de 3 Recortes Clínicos y Observaciones con Alto Contraste (#0F172A)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P005FrontalCaptureScreen(
              patientId: 'pat-evidence-01',
              initialStep: 4,
              repository: mockRepo,
              initialPhotos: {
                'frontal': croppedFrontalFile.path,
                'superior': croppedSuperiorFile.path,
                'inferior': croppedInferiorFile.path,
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Revisar Fotografías'), findsOneWidget);

      // Escribir observaciones clínicas de prueba para verificar legibilidad real
      final tf = find.byType(TextField);
      await tester.enterText(tf, 'Observación: Siento sensibilidad en la muela inferior derecha al ingerir bebidas frías.');
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '162_p044_review_cropped_thumbnails_and_observations.png');
    });

    testWidgets('163: P-021 Resultados Preliminares IA con Inferencia sobre Recorte Clínico Único', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final eval = IntraoralEvaluationModel(
        evaluationId: 'eval_clinical_crop_single_001',
        patientId: 'pat-evidence-01',
        createdAt: DateTime.now().toIso8601String(),
        status: 'COMPLETED',
        reviewStatus: 'DRAFT',
        summary: {
          'total_findings': 44,
          'teeth_evaluated': 20,
          'max_risk_level': 'MEDIUM',
          'disclaimer': 'Inferencia preliminar preventiva ejecutada directamente sobre el recorte clínico bucal único (sin doble recorte).',
        },
        clinicalGovernance: {
          'requires_odontological_review': true,
          'preliminary_screening_only': true,
          'disclaimer': 'Inferencia preliminar preventiva ejecutada directamente sobre el recorte clínico bucal único (sin doble recorte).',
        },
        views: {
          'frontal': IntraoralViewResultModel(
            photoView: 'frontal',
            imageUrl: '/api/v1/media/intraoral/guia_frontal.jpg',
            analysisId: 'anal-f-crop',
            imageQuality: {'quality_grade': 'DIAGNOSTIC_ACCEPTABLE', 'width': 1096, 'height': 500},
            triage: {'top_prediction': 'Calculus', 'top_prediction_es': 'Cálculo dental / Sarro', 'confidence': 0.989},
            findings: [
              IntraoralFindingModel(
                label: 'gingivitis',
                labelEs: 'Gingivitis marginal',
                confidence: 0.75,
                box: [700, 200, 850, 400],
                boxNormalized: {'x1_norm': 0.638, 'y1_norm': 0.400, 'x2_norm': 0.775, 'y2_norm': 0.800},
                sourceModel: 'best_oral_disease_detection.pt',
              ),
              IntraoralFindingModel(
                label: 'calculus',
                labelEs: 'Cálculo dental',
                confidence: 0.88,
                box: [200, 220, 350, 380],
                boxNormalized: {'x1_norm': 0.182, 'y1_norm': 0.440, 'x2_norm': 0.319, 'y2_norm': 0.760},
                sourceModel: 'best_intraoral_cam_detection.pt',
              ),
            ],
            toothSegmentations: [
              IntraoralToothSegmentationModel(
                label: 'tooth',
                labelEs: 'Pieza dental',
                confidence: 0.94,
                sourceModel: 'best_seg_tooth.pt',
                box: [400, 150, 550, 450],
                boxNormalized: {'x1_norm': 0.364, 'y1_norm': 0.300, 'x2_norm': 0.501, 'y2_norm': 0.900},
                polygonsNormalized: [
                  [
                    [0.37, 0.32], [0.49, 0.32], [0.50, 0.88], [0.37, 0.88], [0.37, 0.32]
                  ]
                ],
              ),
            ],
            summary: {'total_findings': 2, 'risk_level': 'MEDIUM'},
          ),
        },
      );

      final repaintKey = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P021IntraoralPreliminaryScreen(
              evaluation: eval,
              repository: mockRepo,
              localPhotoPaths: {
                'frontal': croppedFrontalFile.path,
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Preliminar'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '163_p021_eval_results_clinical_crop.png');
    });

    testWidgets('164: P-018 Visor Detallado con Anotaciones Alineadas 1:1 sobre Recorte Clínico', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final eval = IntraoralEvaluationModel(
        evaluationId: 'eval_clinical_crop_single_001',
        patientId: 'pat-evidence-01',
        createdAt: DateTime.now().toIso8601String(),
        status: 'COMPLETED',
        reviewStatus: 'DRAFT',
        summary: {
          'total_findings': 2,
          'teeth_evaluated': 20,
          'max_risk_level': 'MEDIUM',
          'disclaimer': 'Inferencia preliminar preventiva.',
        },
        clinicalGovernance: {
          'requires_odontological_review': true,
          'preliminary_screening_only': true,
          'disclaimer': 'Inferencia preliminar preventiva.',
        },
        views: {
          'frontal': IntraoralViewResultModel(
            photoView: 'frontal',
            imageUrl: '/api/v1/media/intraoral/guia_frontal.jpg',
            analysisId: 'anal-f-crop',
            imageQuality: {'quality_grade': 'DIAGNOSTIC_ACCEPTABLE', 'width': 1096, 'height': 500},
            triage: {'top_prediction': 'Calculus', 'top_prediction_es': 'Cálculo dental / Sarro', 'confidence': 0.989},
            findings: [
              IntraoralFindingModel(
                label: 'gingivitis',
                labelEs: 'Gingivitis marginal',
                confidence: 0.75,
                box: [700, 200, 850, 400],
                boxNormalized: {'x1_norm': 0.638, 'y1_norm': 0.400, 'x2_norm': 0.775, 'y2_norm': 0.800},
                sourceModel: 'best_oral_disease_detection.pt',
              ),
              IntraoralFindingModel(
                label: 'calculus',
                labelEs: 'Cálculo dental',
                confidence: 0.88,
                box: [200, 220, 350, 380],
                boxNormalized: {'x1_norm': 0.182, 'y1_norm': 0.440, 'x2_norm': 0.319, 'y2_norm': 0.760},
                sourceModel: 'best_intraoral_cam_detection.pt',
              ),
            ],
            toothSegmentations: [
              IntraoralToothSegmentationModel(
                label: 'tooth',
                labelEs: 'Pieza dental',
                confidence: 0.94,
                sourceModel: 'best_seg_tooth.pt',
                box: [400, 150, 550, 450],
                boxNormalized: {'x1_norm': 0.364, 'y1_norm': 0.300, 'x2_norm': 0.501, 'y2_norm': 0.900},
                polygonsNormalized: [
                  [
                    [0.37, 0.32], [0.49, 0.32], [0.50, 0.88], [0.37, 0.88], [0.37, 0.32]
                  ]
                ],
              ),
            ],
            summary: {'total_findings': 2, 'risk_level': 'MEDIUM'},
          ),
        },
      );

      final repaintKey = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P018IntraoralDetailScreen(
              evaluation: eval,
              repository: mockRepo,
              localPhotoPaths: {
                'frontal': croppedFrontalFile.path,
              },
              initialView: 'frontal',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Dental IA'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '164_p018_interactive_viewer_aligned_annotations.png');
    });
  });
}
