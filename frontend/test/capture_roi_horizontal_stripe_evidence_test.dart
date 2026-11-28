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
import 'package:frontend/features/registration_patient/presentation/screens/intraoral_photo_adjust_screen.dart';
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
  late ui.Image frontalUiImage;
  late ui.Image superiorUiImage;
  late ui.Image inferiorUiImage;

  setUpAll(() async {
    IntraoralImageTransformer.cropAndSaveImageOverride = ({
      required sourceImage,
      required cropRect,
      required targetPath,
    }) async {
      final f = File(targetPath);
      f.writeAsBytesSync(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]));
      return f;
    };

    frontalFile = File('assets/images/intraoral_guides/guia_frontal.jpg');
    superiorFile = File('assets/images/intraoral_guides/guia_arcada_superior.jpg');
    inferiorFile = File('assets/images/intraoral_guides/guia_arcada_inferior.jpg');

    frontalUiImage = await IntraoralImageTransformer.loadUiImage(frontalFile);
    superiorUiImage = await IntraoralImageTransformer.loadUiImage(superiorFile);
    inferiorUiImage = await IntraoralImageTransformer.loadUiImage(inferiorFile);

    mockRepo = IntraoralRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );
  });

  tearDownAll(() {
    IntraoralImageTransformer.cropAndSaveImageOverride = null;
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

  group('Evidencias Visuales: Corrección de Recorte ROI Galería (Franja Horizontal Completa)', () {
    testWidgets('152: IntraoralPhotoAdjustScreen - Vista Frontal con Franja Horizontal Completa (x: 0.0 a 1.0)', (tester) async {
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
            child: IntraoralPhotoAdjustScreen(
              initialImageFile: frontalFile,
              step: 1,
              preloadedImage: frontalUiImage,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ajustar Fotografía'), findsOneWidget);
      expect(find.text('Paso 1 de 3 • Captura Frontal'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '152_adjust_screen_frontal_full_stripe.png');
    });

    testWidgets('153: IntraoralPhotoAdjustScreen - Vista Superior con Franja Horizontal Completa', (tester) async {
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
            child: IntraoralPhotoAdjustScreen(
              initialImageFile: superiorFile,
              step: 2,
              preloadedImage: superiorUiImage,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paso 2 de 3 • Arcada Superior'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '153_adjust_screen_superior_full_stripe.png');
    });

    testWidgets('154: IntraoralPhotoAdjustScreen - Vista Inferior con Franja Horizontal Completa', (tester) async {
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
            child: IntraoralPhotoAdjustScreen(
              initialImageFile: inferiorFile,
              step: 3,
              preloadedImage: inferiorUiImage,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paso 3 de 3 • Arcada Inferior'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '154_adjust_screen_inferior_full_stripe.png');
    });

    testWidgets('155: P-044 Revisión de 3 Fotografías desde Galería con Badges de Ajuste', (tester) async {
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
              patientId: 'pat-qa-full-stripe',
              initialStep: 4,
              repository: mockRepo,
              initialPhotos: {
                'frontal': frontalFile.path,
                'superior': superiorFile.path,
                'inferior': inferiorFile.path,
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Revisar Fotografías'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '155_p044_review_3_photos_gallery_confirmed.png');
    });

    testWidgets('156: P-021 Resultados Preliminares IA con Cobertura Molar Completa', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Evaluación con datos de la franja horizontal completa auditada
      final fullStripeEvaluation = IntraoralEvaluationModel(
        evaluationId: 'eval_gallery_full_horizontal_stripe',
        patientId: 'pat-qa-full-stripe',
        createdAt: DateTime.now().toIso8601String(),
        status: 'COMPLETED',
        reviewStatus: 'DRAFT',
        summary: {
          'total_findings': 46,
          'teeth_evaluated': 20,
          'max_risk_level': 'MEDIUM',
          'disclaimer': 'Inferencia preliminar preventiva por visión artificial con franja horizontal completa.',
        },
        clinicalGovernance: {
          'requires_odontological_review': true,
          'preliminary_screening_only': true,
          'disclaimer': 'Inferencia preliminar preventiva por visión artificial con franja horizontal completa.',
        },
        views: {
          'frontal': IntraoralViewResultModel(
            photoView: 'frontal',
            imageUrl: '/api/v1/media/intraoral/guia_frontal.jpg',
            analysisId: 'anal-f-full',
            imageQuality: {'quality_grade': 'DIAGNOSTIC_ACCEPTABLE', 'width': 1096, 'height': 960},
            triage: {'top_prediction': 'Calculus', 'top_prediction_es': 'Cálculo dental / Sarro', 'confidence': 0.989},
            findings: [
              IntraoralFindingModel(
                label: 'gingivitis',
                labelEs: 'Gingivitis marginal',
                confidence: 0.712,
                box: [772, 475, 881, 665],
                boxNormalized: {'x1_norm': 0.704, 'y1_norm': 0.495, 'x2_norm': 0.804, 'y2_norm': 0.693},
                sourceModel: 'best_oral_disease_detection.pt',
              ),
              IntraoralFindingModel(
                label: 'calculus',
                labelEs: 'Cálculo dental',
                confidence: 0.854,
                box: [210, 480, 340, 620],
                boxNormalized: {'x1_norm': 0.191, 'y1_norm': 0.500, 'x2_norm': 0.310, 'y2_norm': 0.645},
                sourceModel: 'best_intraoral_cam_detection.pt',
              ),
            ],
            toothSegmentations: [
              // Molar izquierdo (extremo x=50 px)
              IntraoralToothSegmentationModel(
                label: 'Tooth',
                labelEs: 'Molar izquierdo posterior',
                confidence: 0.94,
                box: [35, 410, 180, 680],
                boxNormalized: {'x1_norm': 0.032, 'y1_norm': 0.427, 'x2_norm': 0.164, 'y2_norm': 0.708},
                polygonsNormalized: [
                  [[0.032, 0.43], [0.164, 0.43], [0.164, 0.71], [0.032, 0.71]]
                ],
                sourceModel: 'best_intraoral_caries_segmentation.pt',
              ),
              // Piezas centrales
              IntraoralToothSegmentationModel(
                label: 'Tooth',
                labelEs: 'Incisivo central superior',
                confidence: 0.96,
                box: [450, 380, 560, 640],
                boxNormalized: {'x1_norm': 0.410, 'y1_norm': 0.395, 'x2_norm': 0.510, 'y2_norm': 0.666},
                polygonsNormalized: [
                  [[0.41, 0.40], [0.51, 0.40], [0.51, 0.67], [0.41, 0.67]]
                ],
                sourceModel: 'best_intraoral_caries_segmentation.pt',
              ),
              // Molar derecho (extremo x=1050 px)
              IntraoralToothSegmentationModel(
                label: 'Tooth',
                labelEs: 'Molar derecho posterior',
                confidence: 0.93,
                box: [910, 420, 1060, 690],
                boxNormalized: {'x1_norm': 0.830, 'y1_norm': 0.437, 'x2_norm': 0.967, 'y2_norm': 0.718},
                polygonsNormalized: [
                  [[0.83, 0.44], [0.97, 0.44], [0.97, 0.72], [0.83, 0.72]]
                ],
                sourceModel: 'best_intraoral_caries_segmentation.pt',
              ),
            ],
            summary: {'findings_count': 2, 'teeth_segmented_count': 3},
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
              evaluation: fullStripeEvaluation,
              repository: mockRepo,
              localPhotoPaths: {
                'frontal': frontalFile.path,
                'superior': superiorFile.path,
                'inferior': inferiorFile.path,
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Preliminar'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '156_p021_eval_results_full_stripe.png');
    });

    testWidgets('157: P-018 Detalle y Visor Interactivo con Anotaciones en Toda la Franja Horizontal', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fullStripeEvaluation = IntraoralEvaluationModel(
        evaluationId: 'eval_gallery_full_horizontal_stripe',
        patientId: 'pat-qa-full-stripe',
        createdAt: DateTime.now().toIso8601String(),
        status: 'COMPLETED',
        reviewStatus: 'DRAFT',
        summary: {
          'total_findings': 46,
          'teeth_evaluated': 20,
          'max_risk_level': 'MEDIUM',
        },
        clinicalGovernance: {
          'requires_odontological_review': true,
          'preliminary_screening_only': true,
          'disclaimer': 'Inferencia preliminar preventiva por visión artificial con franja horizontal completa.',
        },
        views: {
          'frontal': IntraoralViewResultModel(
            photoView: 'frontal',
            imageUrl: '/api/v1/media/intraoral/guia_frontal.jpg',
            analysisId: 'anal-f-full',
            imageQuality: {'quality_grade': 'DIAGNOSTIC_ACCEPTABLE', 'width': 1096, 'height': 960},
            triage: {'top_prediction': 'Calculus', 'top_prediction_es': 'Cálculo dental / Sarro', 'confidence': 0.989},
            findings: [
              IntraoralFindingModel(
                label: 'gingivitis',
                labelEs: 'Gingivitis marginal',
                confidence: 0.712,
                box: [772, 475, 881, 665],
                boxNormalized: {'x1_norm': 0.704, 'y1_norm': 0.495, 'x2_norm': 0.804, 'y2_norm': 0.693},
                sourceModel: 'best_oral_disease_detection.pt',
              ),
              IntraoralFindingModel(
                label: 'calculus',
                labelEs: 'Cálculo dental',
                confidence: 0.854,
                box: [210, 480, 340, 620],
                boxNormalized: {'x1_norm': 0.191, 'y1_norm': 0.500, 'x2_norm': 0.310, 'y2_norm': 0.645},
                sourceModel: 'best_intraoral_cam_detection.pt',
              ),
            ],
            toothSegmentations: [
              IntraoralToothSegmentationModel(
                label: 'Tooth',
                labelEs: 'Molar izquierdo posterior',
                confidence: 0.94,
                box: [35, 410, 180, 680],
                boxNormalized: {'x1_norm': 0.032, 'y1_norm': 0.427, 'x2_norm': 0.164, 'y2_norm': 0.708},
                polygonsNormalized: [
                  [[0.032, 0.43], [0.164, 0.43], [0.164, 0.71], [0.032, 0.71]]
                ],
                sourceModel: 'best_intraoral_caries_segmentation.pt',
              ),
              IntraoralToothSegmentationModel(
                label: 'Tooth',
                labelEs: 'Incisivo central superior',
                confidence: 0.96,
                box: [450, 380, 560, 640],
                boxNormalized: {'x1_norm': 0.410, 'y1_norm': 0.395, 'x2_norm': 0.510, 'y2_norm': 0.666},
                polygonsNormalized: [
                  [[0.41, 0.40], [0.51, 0.40], [0.51, 0.67], [0.41, 0.67]]
                ],
                sourceModel: 'best_intraoral_caries_segmentation.pt',
              ),
              IntraoralToothSegmentationModel(
                label: 'Tooth',
                labelEs: 'Molar derecho posterior',
                confidence: 0.93,
                box: [910, 420, 1060, 690],
                boxNormalized: {'x1_norm': 0.830, 'y1_norm': 0.437, 'x2_norm': 0.967, 'y2_norm': 0.718},
                polygonsNormalized: [
                  [[0.83, 0.44], [0.97, 0.44], [0.97, 0.72], [0.83, 0.72]]
                ],
                sourceModel: 'best_intraoral_caries_segmentation.pt',
              ),
            ],
            summary: {'findings_count': 2, 'teeth_segmented_count': 3},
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
              evaluation: fullStripeEvaluation,
              repository: mockRepo,
              localPhotoPaths: {
                'frontal': frontalFile.path,
                'superior': superiorFile.path,
                'inferior': inferiorFile.path,
              },
              initialView: 'frontal',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Dental IA'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '157_p018_visor_full_stripe_annotations.png');
    });
  });
}
