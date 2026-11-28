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
import 'package:frontend/features/patients/presentation/screens/p059_share_evaluation_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p047_local_saved_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p071_synced_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IntraoralRepository mockIntraoralRepo;
  late IntraoralEvaluationModel sampleEvaluation;

  setUp(() async {
    mockIntraoralRepo = IntraoralRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );
    sampleEvaluation = await mockIntraoralRepo.getEvaluationDetail('pat-mock-01', 'eval-mock-initial');
  });

  Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData!.buffer.asUint8List();

      final fileArtifact = File('$artifactDir/$filename');
      await fileArtifact.writeAsBytes(bytes);

      final fileDocs = File('../docs/screenshots/$filename');
      await fileDocs.parent.create(recursive: true);
      await fileDocs.writeAsBytes(bytes);
    });
  }

  group('DentiScan — Captura de Evidencias Visuales de Pantallas y Modales Figma', () {
    testWidgets('63_p005_guias_anatomicas_red_roi.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: repaintKey,
            child: P005FrontalCaptureScreen(
              patientId: 'pat-capture-01',
              initialStep: 1,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '63_p005_guias_anatomicas_red_roi.png');
    });

    testWidgets('64_p043_calidad_insuficiente_modal.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: Colors.black54,
            body: RepaintBoundary(
              key: repaintKey,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFCBD5E1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFFFECACA), width: 2),
                        ),
                        child: const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444), size: 34),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'La calidad no es suficiente',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'La fotografía presenta desenfoque o iluminación insuficiente en la zona dental.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: Color(0xFF475569), height: 1.4),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.lightbulb_outline, size: 20, color: Color(0xFF0284C7)),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Consejo: Mantén el teléfono firme a 15-20 cm, alinea la boca entre las dos líneas rojas y activa el flash si la habitación está oscura.',
                                style: TextStyle(fontSize: 11, color: Color(0xFF334155)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        key: const Key('p043_retake_button'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: () {},
                        child: const Text('Volver a tomar fotografía', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '64_p043_calidad_insuficiente_modal.png');
    });

    testWidgets('65_p021_evaluacion_preliminar_caries_extension.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: repaintKey,
            child: P021IntraoralPreliminaryScreen(
              evaluation: sampleEvaluation,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '65_p021_evaluacion_preliminar_caries_extension.png');
    });

    testWidgets('66_p059_compartir_evaluacion_clinica.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: repaintKey,
            child: P059ShareEvaluationScreen(
              evaluation: sampleEvaluation,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '66_p059_compartir_evaluacion_clinica.png');
    });

    testWidgets('67_p060_evaluacion_enviada_modal.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: repaintKey,
            child: P059ShareEvaluationScreen(
              evaluation: sampleEvaluation,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p059_submit_evaluation_btn')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '67_p060_evaluacion_enviada_modal.png');
    });

    testWidgets('68_p061_error_envio_modal.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: Colors.black54,
            body: RepaintBoundary(
              key: repaintKey,
              child: Center(
                child: AlertDialog(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  title: const Row(
                    children: [
                      Icon(Icons.error_outline_rounded, color: Color(0xFFEF4444), size: 26),
                      SizedBox(width: 10),
                      Text('Error de envío', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  content: const Text(
                    'No se pudo conectar con el servidor para remitir la evaluación. '
                    'Tus fotografías están a salvo en tu dispositivo y puedes intentar de nuevo o guardarlas para después.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.4),
                  ),
                  actions: [
                    TextButton(
                      key: const Key('p061_save_later_btn'),
                      onPressed: () {},
                      child: const Text('Guardar para después', style: TextStyle(color: Color(0xFF64748B))),
                    ),
                    ElevatedButton(
                      key: const Key('p061_retry_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {},
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '68_p061_error_envio_modal.png');
    });

    testWidgets('69_p047_guardado_local_sin_internet.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: repaintKey,
            child: P047LocalSavedScreen(
              evaluation: sampleEvaluation,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '69_p047_guardado_local_sin_internet.png');
    });

    testWidgets('70_p071_evaluacion_sincronizada.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: repaintKey,
            child: P071SyncedScreen(
              evaluation: sampleEvaluation,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '70_p071_evaluacion_sincronizada.png');
    });

    testWidgets('71_p018_detalle_evaluacion_anatomica.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: repaintKey,
            child: P018IntraoralDetailScreen(
              evaluation: sampleEvaluation,
              repository: mockIntraoralRepo,
              initialView: 'frontal',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '71_p018_detalle_evaluacion_anatomica.png');
    });

    testWidgets('72_p045_tomar_nuevas_fotos_modal.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: repaintKey,
            child: P021IntraoralPreliminaryScreen(
              evaluation: sampleEvaluation,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p021_retake_photos_btn')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '72_p045_tomar_nuevas_fotos_modal.png');
    });

    testWidgets('73_p046_descartar_evaluacion_modal.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          home: RepaintBoundary(
            key: repaintKey,
            child: P021IntraoralPreliminaryScreen(
              evaluation: sampleEvaluation,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p021_discard_btn')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '73_p046_descartar_evaluacion_modal.png');
    });
  });
}
