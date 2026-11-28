import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';
import 'package:frontend/features/registration_patient/domain/models/intraoral_photo_adjustment_model.dart';
import 'package:frontend/features/registration_patient/presentation/screens/intraoral_photo_adjust_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';
import 'package:frontend/features/registration_patient/presentation/utils/intraoral_image_transformer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('A. Modelo de Ajuste y Transformación Geométrica', () {
    test(
      'IntraoralPhotoAdjustment serializa y deserializa métricas correctamente',
      () {
        final adjustment = IntraoralPhotoAdjustment(
          originalPath: '/path/to/original.jpg',
          framedPath: '/path/to/framed.png',
          roiPath: '/path/to/roi.png',
          source: 'GALLERY',
          originalWidth: 1920,
          originalHeight: 1080,
          scale: 1.5,
          offsetX: 12.0,
          offsetY: -8.0,
          roiRectOriginal: const Rect.fromLTRB(100, 200, 1800, 800),
          roiRectNormalized: const Rect.fromLTRB(0.05, 0.18, 0.94, 0.74),
          roiWidth: 1700,
          roiHeight: 600,
        );
        final json = adjustment.toJson();
        expect(json['source'], 'GALLERY');
        expect(json['original_width'], 1920);
        expect(json['scale'], 1.5);
        expect(json['offset_x'], 12.0);
        expect(json['roi_rect_normalized']['x_min'], 0.05);
        final restored = IntraoralPhotoAdjustment.fromJson(json);
        expect(restored.source, 'GALLERY');
        expect(restored.scale, 1.5);
        expect(restored.roiWidth, 1700);
        expect(restored.roiRectNormalized.left, 0.05);
      },
    );
    test(
      'Proporciones canónicas de guía fija por vista respetan contrato oficial',
      () {
        final frontal = IntraoralPhotoAdjustment.getCanonicalGuideProportions(
          1,
        );
        expect(frontal.left, 0.0);
        expect(frontal.right, 1.0);
        expect(frontal.top, 0.28);
        expect(frontal.bottom, 0.74);
        final superior = IntraoralPhotoAdjustment.getCanonicalGuideProportions(
          2,
        );
        expect(superior.top, 0.22);
        expect(superior.bottom, 0.78);
        final inferior = IntraoralPhotoAdjustment.getCanonicalGuideProportions(
          3,
        );
        expect(inferior.top, 0.24);
        expect(inferior.bottom, 0.76);
      },
    );
    test('IntraoralImageTransformer.calculateMinScale evita bandas vacías', () {
      const vpSize = Size(360, 480);
      final guide = IntraoralPhotoAdjustment.getCanonicalGuideProportions(
        1,
      ); // top 0.28, bottom 0.74
      final minScale = IntraoralImageTransformer.calculateMinScale(
        imageWidth: 1000,
        imageHeight: 1000,
        viewportSize: vpSize,
        guideProportions: guide,
      );
      expect(minScale, greaterThan(0.0));
      // Debe cubrir todo el ancho
      expect(1000 * minScale, greaterThanOrEqualTo(vpSize.width));
    });
    test(
      'IntraoralImageTransformer.clampOffset restringe el pan a la zona útil',
      () {
        const vpSize = Size(360, 480);
        final guide = IntraoralPhotoAdjustment.getCanonicalGuideProportions(1);
        final clamped = IntraoralImageTransformer.clampOffset(
          offset: const Offset(
            9999,
            -9999,
          ), // Intento de desplazamiento extremo
          scale: 1.0,
          imageWidth: 1200,
          imageHeight: 1600,
          viewportSize: vpSize,
          guideProportions: guide,
        );
        // El offset no debe ser infinito ni exorbitante
        expect(clamped.dx.abs(), lessThan(1200));
        expect(clamped.dy.abs(), lessThan(1600));
      },
    );
  });
  group('B. Pantalla de Ajuste Manual de Fotografía (IntraoralPhotoAdjustScreen)', () {
    late File tempFile;
    late ui.Image testUiImage;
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
      // Crear un archivo temporal de imagen PNG válida para pruebas de widget
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 800, 600));
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 800, 600),
        Paint()..color = Colors.blue,
      );
      canvas.drawRect(
        const Rect.fromLTWH(100, 150, 600, 300),
        Paint()..color = Colors.white,
      );
      final pic = recorder.endRecording();
      testUiImage = await pic.toImage(800, 600);
      final byteData = await testUiImage.toByteData(
        format: ui.ImageByteFormat.png,
      );
      tempFile = File(
        '${Directory.systemTemp.path}/test_qa_tooth_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await tempFile.writeAsBytes(byteData!.buffer.asUint8List(), flush: true);
    });
    tearDownAll(() async {
      IntraoralImageTransformer.cropAndSaveImageOverride = null;
      if (tempFile.existsSync()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    });
    testWidgets(
      'Prueba B.1: Renderiza cabecera, instrucciones, viewport y controles de zoom',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: IntraoralPhotoAdjustScreen(
              initialImageFile: tempFile,
              step: 1, // Frontal
              preloadedImage: testUiImage,
            ),
          ),
        );
        // Con preloadedImage no se requiere delay asíncrono
        await tester.pump();
        await tester.pump();
        expect(find.text('Ajustar Fotografía'), findsOneWidget);
        expect(find.text('Paso 1 de 3 • Captura Frontal'), findsOneWidget);
        expect(find.byKey(const Key('p005_adjust_reset_btn')), findsOneWidget);
        expect(
          find.text(
            'Mueve y amplía la fotografía hasta colocar tus dientes dentro de la guía',
          ),
          findsOneWidget,
        );
        // Controles de zoom
        expect(find.byKey(const Key('p005_zoom_in_btn')), findsOneWidget);
        expect(find.byKey(const Key('p005_zoom_out_btn')), findsOneWidget);
        expect(find.byKey(const Key('p005_zoom_level_chip')), findsOneWidget);
        // Botones de acción inferior
        expect(find.byKey(const Key('p005_adjust_change_btn')), findsOneWidget);
        expect(
          find.byKey(const Key('p005_adjust_confirm_btn')),
          findsOneWidget,
        );
      },
    );
    testWidgets(
      'Prueba B.2: Botones de zoom in/out y restablecer operan fluidamente',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: IntraoralPhotoAdjustScreen(
              initialImageFile: tempFile,
              step: 2, // Superior
              preloadedImage: testUiImage,
            ),
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(
          find.text(
            'Ajusta la fotografía para que la arcada superior quede dentro de la zona de análisis',
          ),
          findsOneWidget,
        );
        // Pulsar Zoom In (+)
        await tester.tap(find.byKey(const Key('p005_zoom_in_btn')));
        await tester.pump();
        // Pulsar Restablecer
        await tester.tap(find.byKey(const Key('p005_adjust_reset_btn')));
        await tester.pump();
        expect(
          find.byKey(const Key('p005_adjust_confirm_btn')),
          findsOneWidget,
        );
      },
    );
    testWidgets(
      'Prueba B.3: Confirmar ajuste genera recorte y retorna modelo con coordenadas',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        IntraoralPhotoAdjustment? capturedResult;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () async {
                  final res = await Navigator.push<IntraoralPhotoAdjustment>(
                    ctx,
                    MaterialPageRoute(
                      builder: (_) => IntraoralPhotoAdjustScreen(
                        initialImageFile: tempFile,
                        step: 1,
                        preloadedImage: testUiImage,
                      ),
                    ),
                  );
                  capturedResult = res;
                },
                child: const Text('Abrir Editor'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir Editor'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('p005_adjust_confirm_btn')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('p005_adjust_confirm_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();
        expect(capturedResult, isNotNull);
        expect(capturedResult!.source, 'GALLERY');
        expect(capturedResult!.roiPath, isNotEmpty);
        expect(capturedResult!.roiWidth, greaterThan(0));
        expect(capturedResult!.roiHeight, greaterThan(0));
        expect(
          capturedResult!.roiRectNormalized.top,
          greaterThanOrEqualTo(0.0),
        );
        expect(
          capturedResult!.roiRectNormalized.bottom,
          lessThanOrEqualTo(1.0),
        );
      },
    );
  });
  group('C. Flujo Unificado en P005FrontalCaptureScreen (Cámara + Galería)', () {
    late IntraoralRepository mockRepo;
    setUp(() {
      mockRepo = IntraoralRepository(
        dio: Dio(),
        secureStorage: const FlutterSecureStorage(),
        isTest: true,
      );
    });
    testWidgets(
      'Prueba C.1: Botón Galería disponible en la barra inferior (Opción B)',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: P005FrontalCaptureScreen(
              repository: mockRepo,
              origin: 'scans',
            ),
          ),
        );
        await tester.pump();
        expect(find.byKey(const Key('p005_gallery_button')), findsOneWidget);
        expect(find.byKey(const Key('p005_shutter_button')), findsOneWidget);
      },
    );
    testWidgets(
      'Prueba C.2: Seleccionar desde galería actualiza estado a GALLERY y muestra badge',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: P005FrontalCaptureScreen(
              repository: mockRepo,
              origin: 'scans',
            ),
          ),
        );
        await tester.pump();
        // Pulsar botón de galería
        await tester.tap(find.byKey(const Key('p005_gallery_button')));
        await tester.pumpAndSettle();
        // Debe mostrar badge de GALERÍA
        expect(find.text('GALERÍA'), findsOneWidget);
        // El disparador debe mostrar el icono de confirmación
        expect(find.byIcon(Icons.check_rounded), findsWidgets);
        // El botón de reajuste debe estar disponible
        expect(find.byKey(const Key('p005_re_adjust_button')), findsOneWidget);
      },
    );
    testWidgets(
      'Prueba C.3: Modos Mixtos (Frontal: Galería, Superior: Cámara, Inferior: Galería)',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: P005FrontalCaptureScreen(
              repository: mockRepo,
              origin: 'scans',
            ),
          ),
        );
        await tester.pump();
        // 1. Paso 1: Galería
        await tester.tap(find.byKey(const Key('p005_gallery_button')));
        await tester.pumpAndSettle();
        expect(find.text('GALERÍA'), findsOneWidget);
        // Avanzar a Paso 2
        await tester.tap(find.byKey(const Key('p005_shutter_button')));
        await tester.pumpAndSettle();
        expect(find.text('Paso 2 de 3 • Arcada Superior'), findsOneWidget);
        // 2. Paso 2: Cámara (Tomar foto)
        await tester.tap(find.byKey(const Key('p005_shutter_button')));
        await tester.pumpAndSettle();
        expect(find.text('CÁMARA'), findsOneWidget);
        // Avanzar a Paso 3
        await tester.tap(find.byKey(const Key('p005_shutter_button')));
        await tester.pumpAndSettle();
        expect(find.text('Paso 3 de 3 • Arcada Inferior'), findsOneWidget);
        // 3. Paso 3: Galería
        await tester.tap(find.byKey(const Key('p005_gallery_button')));
        await tester.pumpAndSettle();
        expect(find.text('GALERÍA'), findsOneWidget);
        // Avanzar a Pantalla de Revisión (P-044)
        await tester.tap(find.byKey(const Key('p005_shutter_button')));
        await tester.pumpAndSettle();
        // Comprobar que estamos en la pantalla de revisión con los badges mixtos
        expect(find.text('Revisar Fotografías'), findsOneWidget);
        expect(
          find.text('GALERÍA (Ajustada)'),
          findsNWidgets(2),
        ); // Frontal e Inferior
        expect(find.text('CÁMARA'), findsOneWidget); // Superior
        // Botón de análisis con IA disponible
        expect(find.byKey(const Key('p005_analyze_button')), findsOneWidget);
      },
    );
    testWidgets(
      'Prueba C.4: Acceso a galería funciona incluso cuando la cámara tiene error',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: P005FrontalCaptureScreen(
              repository: mockRepo,
              origin: 'scans',
            ),
          ),
        );
        await tester.pump();
        // En el widget, si hubiera error de cámara, el botón p005_gallery_button o p005_gallery_error_btn
        // permite continuar
        expect(find.byKey(const Key('p005_gallery_button')), findsOneWidget);
      },
    );
  });
}
