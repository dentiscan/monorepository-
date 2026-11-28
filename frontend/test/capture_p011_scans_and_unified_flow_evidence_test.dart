import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p011_scans_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p018_intraoral_detail_screen.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IntraoralRepository mockRepo;
  late IntraoralEvaluationModel draftEvaluation;
  late IntraoralEvaluationModel sharedEvaluation;
  late IntraoralEvaluationModel reviewedEvaluation;

  setUp(() async {
    mockRepo = IntraoralRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );

    final baseEval = await mockRepo.getEvaluationDetail('pat-mock-01', 'eval-mock-initial');

    draftEvaluation = IntraoralEvaluationModel(
      evaluationId: 'eval-draft-101',
      patientId: 'pat-mock-01',
      clinicId: 'clinic-mock-01',
      createdAt: DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(),
      status: 'COMPLETED',
      reviewStatus: 'DRAFT',
      views: baseEval.views,
      patientNotes: 'Evaluación privada en casa',
      summary: baseEval.summary,
      clinicalGovernance: baseEval.clinicalGovernance,
    );

    sharedEvaluation = IntraoralEvaluationModel(
      evaluationId: 'eval-shared-202',
      patientId: 'pat-mock-01',
      clinicId: 'clinic-mock-01',
      createdAt: DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
      status: 'COMPLETED',
      reviewStatus: 'PENDING_REVIEW',
      views: baseEval.views,
      patientNotes: 'Evaluación enviada a la clínica',
      summary: baseEval.summary,
      clinicalGovernance: baseEval.clinicalGovernance,
    );

    reviewedEvaluation = IntraoralEvaluationModel(
      evaluationId: 'eval-rev-303',
      patientId: 'pat-mock-01',
      clinicId: 'clinic-mock-01',
      createdAt: DateTime.now().subtract(const Duration(days: 5)).toIso8601String(),
      status: 'COMPLETED',
      reviewStatus: 'REVIEWED',
      views: baseEval.views,
      patientNotes: 'Evaluación de control',
      dentistNotes: 'Se observa buena higiene general. Continuar cepillado 3 veces al día.',
      reviewedAt: DateTime.now().subtract(const Duration(days: 4)).toIso8601String(),
      summary: baseEval.summary,
      clinicalGovernance: baseEval.clinicalGovernance,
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

  group('DentiScan — Captura de Evidencias Visuales P-011 y Flujo Unificado', () {
    testWidgets('112_p011_mis_escaneos_todos.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final dashboardState = PatientDashboardState(
        intraoralEvaluations: [draftEvaluation, sharedEvaluation, reviewedEvaluation],
        radiographs: [
          {
            'id': 'rad-001',
            'original_filename': 'panoramica_general.jpg',
            'notes': 'Radiografía Panorámica Completa',
            'created_at': DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
          }
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: RepaintBoundary(
              key: repaintKey,
              child: P011ScansScreen(
                dashboardState: dashboardState,
                intraoralRepository: mockRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '112_p011_mis_escaneos_todos.png');
    });

    testWidgets('113_p011_mis_escaneos_en_clinica.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final dashboardState = PatientDashboardState(
        intraoralEvaluations: [draftEvaluation, sharedEvaluation, reviewedEvaluation],
        radiographs: [
          {
            'id': 'rad-001',
            'original_filename': 'panoramica_general.jpg',
            'notes': 'Radiografía Panorámica Completa',
            'created_at': DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
          }
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: RepaintBoundary(
              key: repaintKey,
              child: P011ScansScreen(
                dashboardState: dashboardState,
                intraoralRepository: mockRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cambiar a pestaña "En Clínica"
      await tester.tap(find.byKey(const Key('p011_filter_en_clinica')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '113_p011_mis_escaneos_en_clinica.png');
    });

    testWidgets('114_p011_mis_escaneos_en_casa.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final dashboardState = PatientDashboardState(
        intraoralEvaluations: [draftEvaluation, sharedEvaluation, reviewedEvaluation],
        radiographs: [
          {
            'id': 'rad-001',
            'original_filename': 'panoramica_general.jpg',
            'notes': 'Radiografía Panorámica Completa',
            'created_at': DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
          }
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: RepaintBoundary(
              key: repaintKey,
              child: P011ScansScreen(
                dashboardState: dashboardState,
                intraoralRepository: mockRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cambiar a pestaña "En Casa"
      await tester.tap(find.byKey(const Key('p011_filter_en_casa')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '114_p011_mis_escaneos_en_casa.png');
    });

    testWidgets('115_p017_modal_filtros_avanzados.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final dashboardState = PatientDashboardState(
        intraoralEvaluations: [draftEvaluation, sharedEvaluation],
        radiographs: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: RepaintBoundary(
              key: repaintKey,
              child: P011ScansScreen(
                dashboardState: dashboardState,
                intraoralRepository: mockRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir modal P-017
      await tester.tap(find.byKey(const Key('p011_filter_icon_btn')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '115_p017_modal_filtros_avanzados.png');
    });

    testWidgets('116_p048_estado_vacio_en_casa.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();
      final emptyState = PatientDashboardState(
        intraoralEvaluations: [],
        radiographs: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: RepaintBoundary(
              key: repaintKey,
              child: P011ScansScreen(
                dashboardState: emptyState,
                intraoralRepository: mockRepo,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cambiar a pestaña "En Casa"
      await tester.tap(find.byKey(const Key('p011_filter_en_casa')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '116_p048_estado_vacio_en_casa.png');
    });

    testWidgets('117_p018_detalle_desde_tarjeta_p011.png', (tester) async {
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
              evaluation: draftEvaluation,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '117_p018_detalle_desde_tarjeta_p011.png');
    });

    testWidgets('118_p007_dashboard_escaneos_integrado.png', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repaintKey = GlobalKey();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: RepaintBoundary(
              key: repaintKey,
              child: const P007PatientDashboardScreen(initialIndex: 1),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, repaintKey, '118_p007_dashboard_escaneos_integrado.png');
    });
  });
}

