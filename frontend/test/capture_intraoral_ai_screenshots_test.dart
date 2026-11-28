import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/data/patient_record_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p006_intraoral_evaluation_results_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p018_intraoral_detail_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IntraoralRepository mockIntraoralRepo;

  setUp(() {
    mockIntraoralRepo = IntraoralRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );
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

  group('Captura Visual DentiScan: IA Intraoral para Pacientes (P-005, P-006, O-022)', () {
    testWidgets('1. 52_p005_captura_intraoral_3vistas.png (P-005 Paso 4: Revisión de 3 fotos antes de IA)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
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
              patientId: 'pat-capture-001',
              initialStep: 4,
              initialPhotos: const {
                'frontal': 'simulated_frontal.jpg',
                'superior': 'simulated_superior.jpg',
                'inferior': 'simulated_inferior.jpg',
              },
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Revisar Fotografías'), findsOneWidget);
      expect(find.byKey(const Key('p005_analyze_button')), findsOneWidget);

      await saveScreenshot(tester, repaintKey, '52_p005_captura_intraoral_3vistas.png');
    });

    testWidgets('2. 53_p006_resultados_ia_intraoral_anotaciones.png (P-006 Visor con 3 vistas, cajas, máscaras y triaje)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final mockEval = await mockIntraoralRepo.getEvaluationDetail('pat-capture-001', 'eval-mock-initial');

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P006IntraoralEvaluationResultsScreen(
              evaluation: mockEval,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Dental IA'), findsOneWidget);
      expect(find.byKey(const Key('intraoral_tab_frontal')), findsOneWidget);
      expect(find.byKey(const Key('intraoral_send_to_dentist_btn')), findsOneWidget);

      await saveScreenshot(tester, repaintKey, '53_p006_resultados_ia_intraoral_anotaciones.png');
    });

    testWidgets('3. 54_o022_revision_odontologo_intraoral.png (O-022 Odontólogo revisa 3 fotos y registra notas)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final mockPatientRepo = PatientRecordRepository(
        dio: Dio(),
        storage: const FlutterSecureStorage(),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: O022PatientClinicalProfileScreen(
              patientId: 'pat-capture-001',
              repository: mockPatientRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scroll to clinical timeline if needed
      final intraoralTile = find.textContaining('Fotográfica Intraoral');
      if (intraoralTile.evaluate().isNotEmpty) {
        await tester.tap(intraoralTile.first);
        await tester.pumpAndSettle();

        final notesField = find.byKey(const Key('dentist_intraoral_review_notes_input'));
        if (notesField.evaluate().isNotEmpty) {
          await tester.enterText(
            notesField,
            'Control preventivo verificado. Posible desmineralización en cara vestibular. Se programa profilaxis dental.',
          );
          await tester.pumpAndSettle();
        }
      }

      await saveScreenshot(tester, repaintKey, '54_o022_revision_odontologo_intraoral.png');
    });

    testWidgets('4. 60_p021_evaluacion_preliminar.png (P-021 Evaluación Preliminar según Figma 1984:1695)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final mockEval = await mockIntraoralRepo.getEvaluationDetail('pat-capture-001', 'eval-mock-initial');

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P021IntraoralPreliminaryScreen(
              evaluation: mockEval,
              repository: mockIntraoralRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Preliminar'), findsOneWidget);
      expect(find.text('Resultados de IA'), findsOneWidget);

      await saveScreenshot(tester, repaintKey, '60_p021_evaluacion_preliminar.png');
    });

    testWidgets('5. 61_p018_detalle_evaluacion.png (P-018 Detalle de Evaluación según Figma 1984:1543)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final mockEval = await mockIntraoralRepo.getEvaluationDetail('pat-capture-001', 'eval-mock-initial');

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P018IntraoralDetailScreen(
              evaluation: mockEval,
              repository: mockIntraoralRepo,
              initialView: 'frontal',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Dental IA'), findsOneWidget);
      expect(find.byKey(const Key('intraoral_zoom_in_btn')), findsOneWidget);

      await saveScreenshot(tester, repaintKey, '61_p018_detalle_evaluacion.png');
    });
  });
}
