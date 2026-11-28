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
import 'package:frontend/features/patients/presentation/screens/p047_local_saved_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p059_share_evaluation_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p071_synced_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

class FailingIntraoralRepository extends IntraoralRepository {
  FailingIntraoralRepository() : super(dio: Dio(), secureStorage: const FlutterSecureStorage(), isTest: true);

  @override
  Future<bool> shareEvaluationWithDentist(String patientId, String evaluationId) async {
    return false;
  }
}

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

  Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData!.buffer.asUint8List();

      final fileArtifact = File('$artifactDir/$filename');
      await fileArtifact.writeAsBytes(bytes);
    });
  }

  group('DentiScan — Generación Evidencias Visuales FASE 8 (101 a 111)', () {
    testWidgets('101: P-005 Frontal con ROI ancho completo (x_min: 0.0, x_max: 1.0)', (tester) async {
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
              patientId: 'pat-capture-001',
              initialStep: 1,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '101_p005_frontal_guia_ancho_completo.png');
    });

    testWidgets('102: P-005 Arcada Superior con guía palatina y ROI ancho completo', (tester) async {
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
              patientId: 'pat-capture-001',
              initialStep: 2,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '102_p005_superior_guia_ancho_completo.png');
    });

    testWidgets('103: P-005 Arcada Inferior con guía mandibular y ROI ancho completo', (tester) async {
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
              patientId: 'pat-capture-001',
              initialStep: 3,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '103_p005_inferior_guia_ancho_completo.png');
    });

    testWidgets('104: P-021 Hallazgos agrupados reales filtrados (count > 0) y gauge circular', (tester) async {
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
            child: P021IntraoralPreliminaryScreen(
              evaluation: sampleEvaluation,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '104_p021_hallazgos_filtrados_reales.png');
    });

    testWidgets('105: P-021 Estado vacío cuando hay 0 hallazgos y extensión no calculable', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final emptyEvaluation = IntraoralEvaluationModel(
        evaluationId: 'eval-zero-findings',
        patientId: 'pat-clean-teeth',
        createdAt: DateTime.now().toIso8601String(),
        status: 'COMPLETED',
        reviewStatus: 'DRAFT',
        views: {
          'frontal': IntraoralViewResultModel(
            photoView: 'frontal',
            imageUrl: '',
            analysisId: 'anal-f-clean',
            imageQuality: {},
            triage: {'top_prediction': 'Normal', 'confidence': 0.98},
            findings: [],
            toothSegmentations: [],
            summary: {},
          ),
        },
        summary: {'caries_extension': {'is_calculable': false, 'attention_label': 'Extensión no calculable'}},
        clinicalGovernance: {},
      );

      final repaintKey = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P021IntraoralPreliminaryScreen(
              evaluation: emptyEvaluation,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '105_p021_estado_vacio_cero_hallazgos.png');
    });

    testWidgets('106: P-046 Diálogo «¿Salir sin guardar?» al pulsar atrás en P-021', (tester) async {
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
            child: P021IntraoralPreliminaryScreen(
              evaluation: sampleEvaluation,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p021_back_btn')));
      await tester.pumpAndSettle();

      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '106_p046_dialogo_salir_sin_guardar.png');
    });

    testWidgets('107: P-059 Pantalla Compartir Evaluación con clínica vinculada', (tester) async {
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
            child: P059ShareEvaluationScreen(
              evaluation: sampleEvaluation,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '107_p059_compartir_evaluacion.png');
    });

    testWidgets('108: P-060 Modal de confirmación «Evaluación Enviada»', (tester) async {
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
            child: P059ShareEvaluationScreen(
              evaluation: sampleEvaluation,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p059_submit_evaluation_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Enviada'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '108_p060_modal_evaluacion_enviada.png');
    });

    testWidgets('109: P-061 Modal «Error de envío» con opción guardar para después', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final failingRepo = FailingIntraoralRepository();

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Roboto', useMaterial3: false),
          home: RepaintBoundary(
            key: repaintKey,
            child: P059ShareEvaluationScreen(
              evaluation: sampleEvaluation,
              repository: failingRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p059_submit_evaluation_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Error de envío'), findsOneWidget);
      await saveScreenshot(tester, repaintKey, '109_p061_modal_error_envio.png');
    });

    testWidgets('110: P-047 Guardado Local sin Conexión', (tester) async {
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
            child: P047LocalSavedScreen(
              evaluation: sampleEvaluation,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '110_p047_guardado_local.png');
    });

    testWidgets('111: P-071 Evaluación Sincronizada con opciones P-018 y P-059', (tester) async {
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
            child: P071SyncedScreen(
              evaluation: sampleEvaluation,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, repaintKey, '111_p071_evaluacion_sincronizada.png');
    });
  });
}
