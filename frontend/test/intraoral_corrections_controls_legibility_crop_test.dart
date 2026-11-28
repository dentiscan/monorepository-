import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';
import 'package:frontend/features/registration_patient/presentation/utils/intraoral_image_transformer.dart';
import 'package:frontend/features/registration_patient/domain/models/intraoral_photo_adjustment_model.dart';

class CapturingMockIntraoralRepo extends IntraoralRepository {
  CapturingMockIntraoralRepo()
      : super(
          dio: Dio(),
          secureStorage: const FlutterSecureStorage(),
          isTest: true,
        );

  bool lastRoiApplied = false;
  String? lastCoordinateSpace;
  Map<String, dynamic>? lastCustomRois;
  Map<String, String>? lastPhotoOrigins;
  dynamic lastFrontalFile;

  @override
  Future<IntraoralEvaluationModel> submitEvaluation({
    required String patientId,
    required dynamic frontalFile,
    required dynamic superiorFile,
    required dynamic inferiorFile,
    String? notes,
    bool allowResearchMode = false,
    bool roiApplied = true,
    String imageCoordinateSpace = 'CLINICAL_CROP',
    Map<String, String>? photoOrigins,
    Map<String, dynamic>? customRois,
    Map<String, dynamic>? photoTransformations,
  }) async {
    lastRoiApplied = roiApplied;
    lastCoordinateSpace = imageCoordinateSpace;
    lastCustomRois = customRois;
    lastPhotoOrigins = photoOrigins;
    lastFrontalFile = frontalFile;

    return super.submitEvaluation(
      patientId: patientId,
      frontalFile: frontalFile,
      superiorFile: superiorFile,
      inferiorFile: inferiorFile,
      notes: notes,
      allowResearchMode: allowResearchMode,
      roiApplied: roiApplied,
      imageCoordinateSpace: imageCoordinateSpace,
      photoOrigins: photoOrigins,
      customRois: customRois,
      photoTransformations: photoTransformations,
    );
  }
}

Future<ui.Image> createTestImage(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()));
  final paint = Paint()..color = const Color(0xFF3B82F6);
  canvas.drawRect(Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), paint);
  final picture = recorder.endRecording();
  return await picture.toImage(width, height);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late File samplePhotoFile;
  late ui.Image sampleUiImage;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('dentiscan_crop_tests_');
    samplePhotoFile = File('${tempDir.path}/sample_portrait.png');
    sampleUiImage = await createTestImage(1000, 1500);
    final byteData = await sampleUiImage.toByteData(format: ui.ImageByteFormat.png);
    await samplePhotoFile.writeAsBytes(byteData!.buffer.asUint8List(), flush: true);
  });

  tearDownAll(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  group('DentiScan — Correcciones de Controles, Legibilidad y Recorte Clínico Único', () {
    testWidgets('1. CORRECCIÓN 1: Eliminar flecha de avance y centrar disparador/check en captura', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = CapturingMockIntraoralRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-001',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1.1 La flecha de avance Icons.arrow_forward_rounded NO debe existir en el árbol de widgets
      expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
      expect(find.byKey(const Key('p005_next_button')), findsNothing);

      // 1.2 Antes de capturar: disparador central muestra icono de cámara
      final shutterFinder = find.byKey(const Key('p005_shutter_button'));
      expect(shutterFinder, findsOneWidget);
      expect(find.byIcon(Icons.camera_alt_rounded), findsOneWidget);

      // 1.3 Botón de conmutar cámara a la izquierda, galería a la derecha
      expect(find.byKey(const Key('p005_switch_camera_button')), findsOneWidget);
      expect(find.byKey(const Key('p005_gallery_button')), findsOneWidget);

      // 1.4 Tomar foto: estado pasa a capturado y el disparador central cambia a check_rounded
      await tester.tap(shutterFinder);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.text('¡Captura FRONTAL completada!'), findsOneWidget);

      // 1.5 Botón repetir disponible a la izquierda
      expect(find.byKey(const Key('p005_repeat_button')), findsOneWidget);

      // 1.6 Pulsar el disparador central (icono check) avanza limpiamente al Paso 2
      await tester.tap(shutterFinder);
      await tester.pumpAndSettle();

      expect(find.text('Paso 2 de 3 • Arcada Superior'), findsOneWidget);
      // En Paso 2 tampoco existe flecha de avance
      expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
    });

    testWidgets('2. CORRECCIÓN 2: Legibilidad de Observaciones en P-044 (Revisar Fotografías)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = CapturingMockIntraoralRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-001',
            initialStep: 4, // Pantalla P-044 Revisar Fotografías
            initialPhotos: const {
              'frontal': 'simulated_roi_frontal.png',
              'superior': 'simulated_roi_superior.png',
              'inferior': 'simulated_roi_inferior.png',
            },
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Revisar Fotografías'), findsOneWidget);

      // 2.1 Verificar TextField de observaciones para el odontólogo
      final textFieldFinder = find.byType(TextField);
      expect(textFieldFinder, findsOneWidget);

      final textFieldWidget = tester.widget<TextField>(textFieldFinder);

      // Estilo de texto oscuro de alto contraste (#0F172A)
      expect(textFieldWidget.style?.color, const Color(0xFF0F172A));
      expect(textFieldWidget.style?.fontSize, 14);

      // Decoración con fondo blanco y label de alto contraste (#334155)
      final decor = textFieldWidget.decoration!;
      expect(decor.filled, isTrue);
      expect(decor.fillColor, Colors.white);
      expect(decor.labelStyle?.color, const Color(0xFF334155));
      expect(decor.hintStyle?.color, const Color(0xFF64748B));

      // 2.2 Escribir texto de observaciones y validar que no genera desbordamiento
      await tester.enterText(textFieldFinder, 'Molestia leve en premolar superior derecho.');
      await tester.pumpAndSettle();

      expect(find.text('Molestia leve en premolar superior derecho.'), findsOneWidget);
    });

    test('3. CORRECCIÓN 3: Recorte de Cámara EXCLUSIVO a la FRANJA ROJA (IntraoralImageTransformer.cropCameraCapture)', () async {
      // 3.1 Recortar foto de 1000 x 1500 para extraer la FRANJA ROJA bucal (altura limitada por líneas rojas)
      final croppedFrontal = await IntraoralImageTransformer.cropCameraCapture(
        photoFile: samplePhotoFile,
        step: 1,
      );

      expect(croppedFrontal.existsSync(), isTrue);

      final frontalUi = await IntraoralImageTransformer.loadUiImage(croppedFrontal);
      // Ancho horizontal completo (1000 px)
      expect(frontalUi.width, 1000);
      // Altura delimitada únicamente por las líneas rojas (yMin: 0.28 a yMax: 0.74 de 1333.3px visible = ~613px)
      final expectedFrontalHeight = (1333.333 * (0.74 - 0.28)).round();
      expect((frontalUi.height - expectedFrontalHeight).abs() <= 2, isTrue);

      // 3.2 Recortar para paso 2 (Superior: yMin: 0.22 a yMax: 0.78 = ~747px)
      final croppedSuperior = await IntraoralImageTransformer.cropCameraCapture(
        photoFile: samplePhotoFile,
        step: 2,
      );
      final superiorUi = await IntraoralImageTransformer.loadUiImage(croppedSuperior);
      expect(superiorUi.width, 1000);
      final expectedSuperiorHeight = (1333.333 * (0.78 - 0.22)).round();
      expect((superiorUi.height - expectedSuperiorHeight).abs() <= 2, isTrue);

      // 3.3 Recortar para paso 3 (Inferior: yMin: 0.24 a yMax: 0.76 = ~693px)
      final croppedInferior = await IntraoralImageTransformer.cropCameraCapture(
        photoFile: samplePhotoFile,
        step: 3,
      );
      final inferiorUi = await IntraoralImageTransformer.loadUiImage(croppedInferior);
      expect(inferiorUi.width, 1000);
      final expectedInferiorHeight = (1333.333 * (0.76 - 0.24)).round();
      expect((inferiorUi.height - expectedInferiorHeight).abs() <= 2, isTrue);
    });

    testWidgets('4. CORRECCIÓN 3: Envío exclusivo de la FRANJA ROJA con espacio CLINICAL_CROP y roiApplied: true', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = CapturingMockIntraoralRepo();

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-001',
            initialStep: 4,
            initialPhotos: {
              'frontal': samplePhotoFile.path,
              'superior': samplePhotoFile.path,
              'inferior': samplePhotoFile.path,
            },
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar Analizar con IA
      final analyzeBtn = find.byKey(const Key('p005_analyze_button'));
      expect(analyzeBtn, findsOneWidget);
      await tester.tap(analyzeBtn);
      await tester.pumpAndSettle();

      // 4.1 Verificar que submitEvaluation envió FRANJA ROJA con roiApplied: true y espacio CLINICAL_CROP
      expect(repo.lastRoiApplied, isTrue);
      expect(repo.lastCoordinateSpace, 'CLINICAL_CROP');

      // 4.2 Verificar que customRois define la franja completa [0.0, 0.0, 1.0, 1.0] sobre la imagen recortada
      expect(repo.lastCustomRois, isNotNull);
      final frontalRoi = repo.lastCustomRois!['frontal'];
      expect(frontalRoi['x_min'], 0.0);
      expect(frontalRoi['y_min'], 0.0);
      expect(frontalRoi['x_max'], 1.0);
      expect(frontalRoi['y_max'], 1.0);
      expect(frontalRoi['roi_applied'], isTrue);
      expect(frontalRoi['image_coordinate_space'], 'CLINICAL_CROP');
    });
  });
}
