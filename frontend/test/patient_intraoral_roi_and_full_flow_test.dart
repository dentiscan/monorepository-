import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p018_intraoral_detail_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p059_share_evaluation_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p047_local_saved_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p071_synced_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';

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

  group('DentiScan — Auditoría ROI y Flujo Completo Figma (P-005, P-021, P-059, P-060, P-061, P-047, P-071)', () {
    testWidgets('1. P-005: CustomPainter dibuja las dos líneas rojas de delimitación bucal, corchetes y retícula', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-test-roi',
            initialStep: 1,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe encontrar el CustomPaint con la guía superpuesta
      expect(find.byType(CustomPaint), findsWidgets);
      expect(find.text('Paso 1 de 3 • Captura Frontal'), findsOneWidget);
    });

    testWidgets('2. P-021: Solo muestra categorías con count > 0 y oculta las de 0 hallazgos (FASE 5)', (tester) async {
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

      // Métrica de extensión de caries circular
      expect(find.byKey(const Key('p021_caries_extension_value')), findsOneWidget);
      expect(find.byKey(const Key('p021_attention_level_badge')), findsOneWidget);

      // Grupos de hallazgos: muestra solo los que tienen hallazgos > 0
      expect(find.text('HALLAZGOS AGRUPADOS (5 MODELOS IA)'), findsOneWidget);
      expect(find.text('Posibles Caries'), findsOneWidget);
      expect(find.text('Placa / Sarro'), findsOneWidget);
      // Las categorías con 0 hallazgos NO deben mostrarse (FASE 5)
      expect(find.text('Posible Inflamación Gingival'), findsNothing);
      expect(find.text('Otras Observaciones'), findsNothing);

      // Advertencia clínica no validada
      expect(find.textContaining('NO VALIDADA CLÍNICAMENTE'), findsWidgets);
    });

    testWidgets('2b. P-021: Estado vacío cuando hay 0 hallazgos en todas las vistas (FASE 5)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final emptyEvaluation = IntraoralEvaluationModel(
        evaluationId: 'eval-empty-test',
        patientId: 'pat-empty',
        createdAt: DateTime.now().toIso8601String(),
        status: 'COMPLETED',
        reviewStatus: 'DRAFT',
        views: {
          'frontal': IntraoralViewResultModel(
            photoView: 'frontal',
            imageUrl: '',
            analysisId: 'anal-f-0',
            imageQuality: {},
            triage: {'top_prediction': 'Normal', 'confidence': 0.95},
            findings: [],
            toothSegmentations: [],
            summary: {},
          ),
        },
        summary: {'caries_extension': {'is_calculable': false, 'attention_label': 'Extensión no calculable'}},
        clinicalGovernance: {},
      );

      await tester.pumpWidget(
        MaterialApp(
          home: P021IntraoralPreliminaryScreen(
            evaluation: emptyEvaluation,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No se identificaron hallazgos localizados en las fotografías analizadas'), findsOneWidget);
      expect(find.textContaining('Los modelos de IA de cribado no detectaron caries evidentes'), findsOneWidget);
      expect(find.textContaining('Extensión de caries no calculable'), findsWidgets);
    });

    testWidgets('2c. P-021: Botón atrás abre diálogo P-046 «¿Salir sin guardar?» (FASE 7)', (tester) async {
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

      // Pulsar atrás
      await tester.tap(find.byKey(const Key('p021_back_btn')));
      await tester.pumpAndSettle();

      // Diálogo P-046
      expect(find.text('¿Salir sin guardar?'), findsOneWidget);
      expect(find.text('Seguir revisando'), findsOneWidget);
      expect(find.byKey(const Key('p046_confirm_discard_btn')), findsOneWidget);
      expect(find.text('Descartar captura'), findsOneWidget);

      // Cancelar diálogo
      await tester.tap(find.text('Seguir revisando'));
      await tester.pumpAndSettle();
      expect(find.text('¿Salir sin guardar?'), findsNothing);
    });

    testWidgets('3. P-059: Pantalla de compartir evaluación con clínica real y envío exitoso (P-060)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P059ShareEvaluationScreen(
            evaluation: sampleEvaluation,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Compartir Evaluación'), findsOneWidget);
      expect(find.text('Clínica Dental Vinculada'), findsOneWidget);
      expect(find.text('Fotografías Intraorales a Remitir (3)'), findsOneWidget);
      expect(find.text('Frontal'), findsOneWidget);
      expect(find.text('Superior'), findsOneWidget);
      expect(find.text('Inferior'), findsOneWidget);

      // Botón Enviar a la clínica
      final submitBtn = find.byKey(const Key('p059_submit_evaluation_btn'));
      expect(submitBtn, findsOneWidget);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      // Modal P-060 Evaluación Enviada
      expect(find.text('Evaluación Enviada'), findsOneWidget);
      expect(find.byKey(const Key('p060_go_scans_btn')), findsOneWidget);
      expect(find.byKey(const Key('p060_back_home_btn')), findsOneWidget);
    });

    testWidgets('4. P-047: Guardado local sin conexión con reintento de sincronización y P-071', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P047LocalSavedScreen(
            evaluation: sampleEvaluation,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Guardado Local'), findsOneWidget);
      expect(find.text('Evaluación Guardada en tu Dispositivo'), findsOneWidget);
      expect(find.byKey(const Key('p047_sync_now_btn')), findsOneWidget);
      expect(find.byKey(const Key('p047_go_home_btn')), findsOneWidget);

      // Sincronizar ahora (en mockRepo retorna true y navega a P-071)
      await tester.tap(find.byKey(const Key('p047_sync_now_btn')));
      await tester.pumpAndSettle();

      // P-071: Evaluación Sincronizada
      expect(find.text('Evaluación Sincronizada'), findsOneWidget);
      expect(find.text('¡Evaluación Sincronizada con Éxito!'), findsOneWidget);
      expect(find.byKey(const Key('p071_view_eval_btn')), findsOneWidget);
      expect(find.byKey(const Key('p071_send_clinic_btn')), findsOneWidget);
      expect(find.byKey(const Key('p071_go_home_btn')), findsOneWidget);
    });
  });
}

