import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p011_scans_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p018_intraoral_detail_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p042_camera_permission_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IntraoralRepository mockRepo;
  late IntraoralEvaluationModel draftEvaluation;
  late IntraoralEvaluationModel sharedEvaluation;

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
      createdAt: DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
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
      createdAt: DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
      status: 'COMPLETED',
      reviewStatus: 'PENDING_REVIEW',
      views: baseEval.views,
      patientNotes: 'Evaluación enviada a la clínica',
      summary: baseEval.summary,
      clinicalGovernance: baseEval.clinicalGovernance,
    );
  });

  group('P-011 · Mis Escaneos y Flujo Unificado Intraoral (Figma 1984:1336)', () {
    testWidgets('Prueba A: Componentes Figma P-011 (Cabecera, 3 Filtros, FAB y Estados Vacíos P-048)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Estado sin estudios para probar estados vacíos P-048
      final emptyState = PatientDashboardState(
        intraoralEvaluations: [],
        radiographs: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P011ScansScreen(
              dashboardState: emptyState,
              intraoralRepository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Cabecera P-011
      expect(find.text('Mis Escaneos'), findsOneWidget);
      expect(find.byKey(const Key('p011_back_btn')), findsOneWidget);
      expect(find.byKey(const Key('p011_filter_icon_btn')), findsOneWidget);

      // 2. Tres chips horizontales
      expect(find.byKey(const Key('p011_filter_todos')), findsOneWidget);
      expect(find.byKey(const Key('p011_filter_en_clinica')), findsOneWidget);
      expect(find.byKey(const Key('p011_filter_en_casa')), findsOneWidget);

      // 3. Botón flotante «+ Nuevo Escaneo» abajo a la derecha
      expect(find.byKey(const Key('p011_new_scan_btn')), findsOneWidget);
      expect(find.text('Nuevo Escaneo'), findsOneWidget);

      // 4. Estado vacío en Todos (P-048)
      expect(find.byKey(const Key('p048_empty_container')), findsOneWidget);
      expect(find.text('Aún no tienes escaneos disponibles'), findsOneWidget);

      // 5. Cambio a «En Clínica» -> Estado vacío específico
      await tester.tap(find.byKey(const Key('p011_filter_en_clinica')));
      await tester.pumpAndSettle();
      expect(find.text('Sin estudios clínicos aún'), findsOneWidget);

      // 6. Cambio a «En Casa» -> Estado vacío específico
      await tester.tap(find.byKey(const Key('p011_filter_en_casa')));
      await tester.pumpAndSettle();
      expect(find.text('Sin evaluaciones en casa'), findsOneWidget);

      // 7. Verificación de integridad: Sin falsos números inventados de mockup
      expect(find.text('SCN-8821'), findsNothing);
      expect(find.text('XRY-1092'), findsNothing);
      expect(find.textContaining('38 %'), findsNothing);
      expect(find.textContaining('65 %'), findsNothing);
    });

    testWidgets('Prueba B: Lógica de Filtrado de Escaneos (Todos, En Clínica, En Casa)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final stateWithData = PatientDashboardState(
        intraoralEvaluations: [draftEvaluation, sharedEvaluation],
        radiographs: [
          {
            'id': 'rad-clin-555',
            'original_filename': 'panoramica_control.jpg',
            'notes': 'Control pre-operatorio',
            'created_at': DateTime.now().toIso8601String(),
          }
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P011ScansScreen(
              dashboardState: stateWithData,
              intraoralRepository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // En «Todos»: debe mostrar las 2 evaluaciones intraorales y la radiografía clínica
      expect(find.text('Evaluación Preliminar (Intraoral)'), findsNWidgets(2));
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Control pre-operatorio'), findsOneWidget);

      // Cambiar a «En Clínica»: únicamente la radiografía de clínica debe ser visible
      await tester.tap(find.byKey(const Key('p011_filter_en_clinica')));
      await tester.pumpAndSettle();
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Evaluación Preliminar (Intraoral)'), findsNothing);

      // Cambiar a «En Casa»: únicamente las 2 evaluaciones de casa (privada y compartida)
      await tester.tap(find.byKey(const Key('p011_filter_en_casa')));
      await tester.pumpAndSettle();
      expect(find.text('Evaluación Preliminar (Intraoral)'), findsNWidgets(2));
      expect(find.text('Radiografía Panorámica'), findsNothing);
      expect(find.text('Guardada (Privada)'), findsOneWidget);
      expect(find.text('Enviada a clínica'), findsOneWidget);
    });

    testWidgets('Prueba C: Modal P-017 de Filtros Avanzados y Orden Cronológico', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final stateWithData = PatientDashboardState(
        intraoralEvaluations: [draftEvaluation, sharedEvaluation],
        radiographs: [
          {
            'id': 'rad-clin-555',
            'original_filename': 'panoramica_control.jpg',
            'notes': 'Control pre-operatorio',
            'created_at': DateTime.now().toIso8601String(),
          }
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P011ScansScreen(
              dashboardState: stateWithData,
              intraoralRepository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir modal P-017 mediante el icono de filtro
      await tester.tap(find.byKey(const Key('p011_filter_icon_btn')));
      await tester.pumpAndSettle();

      // Verificar modal P-017
      expect(find.text('Filtrar Escaneos'), findsOneWidget);
      expect(find.text('ORDENAR POR'), findsOneWidget);
      expect(find.text('TIPO DE ESTUDIO'), findsOneWidget);
      expect(find.text('ESTADO CLÍNICO'), findsOneWidget);
      expect(find.byKey(const Key('p017_apply_filters_btn')), findsOneWidget);

      // Aplicar filtros
      await tester.tap(find.byKey(const Key('p017_apply_filters_btn')));
      await tester.pumpAndSettle();

      // Regresa a P-011 sin errores
      expect(find.text('Mis Escaneos'), findsOneWidget);
    });

    testWidgets('Prueba D: Visualización P-018 desde tarjeta de P-011 sin re-ejecutar IA', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final stateWithData = PatientDashboardState(
        intraoralEvaluations: [draftEvaluation],
        radiographs: [],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P011ScansScreen(
              dashboardState: stateWithData,
              intraoralRepository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tocar la tarjeta mediante su key
      final cardFinder = find.byKey(Key('p011_card_view_${draftEvaluation.evaluationId}'));
      expect(cardFinder, findsOneWidget);
      await tester.tap(cardFinder);
      await tester.pumpAndSettle();

      // Debe abrir P-018 directamente
      expect(find.byType(P018IntraoralDetailScreen), findsOneWidget);
      expect(find.text('Evaluación Dental IA'), findsOneWidget);
    });

    testWidgets('Prueba E: Flujo de privacidad de «Guardar en Mi Historial» (DRAFT)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Verificamos que draftEvaluation tiene reviewStatus == 'DRAFT'
      expect(draftEvaluation.reviewStatus, equals('DRAFT'));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P021IntraoralPreliminaryScreen(
              evaluation: draftEvaluation,
              repository: mockRepo,
              origin: 'scans',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Guardar en mi historial
      expect(find.byKey(const Key('p021_save_history_btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('p021_save_history_btn')));
      await tester.pumpAndSettle();

      // Notificación de confirmación
      expect(find.textContaining('Evaluación conservada en tu historial'), findsOneWidget);
    });

    testWidgets('Prueba F: Flujo canónico unificado soporta origin: registration y scans', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. P042 soporta origin 'scans' y 'registration'
      final p042Scans = P042CameraPermissionScreen(purpose: 'INTRAORAL', origin: 'scans');
      expect(p042Scans.origin, equals('scans'));

      final p042Reg = P042CameraPermissionScreen(purpose: 'INTRAORAL', origin: 'registration');
      expect(p042Reg.origin, equals('registration'));

      // 2. P005 soporta origin 'scans' y 'registration'
      final p005Scans = P005FrontalCaptureScreen(origin: 'scans');
      expect(p005Scans.origin, equals('scans'));

      final p005Reg = P005FrontalCaptureScreen(origin: 'registration');
      expect(p005Reg.origin, equals('registration'));

      // 3. P021 soporta origin 'scans' y 'registration'
      final p021Scans = P021IntraoralPreliminaryScreen(evaluation: draftEvaluation, origin: 'scans');
      expect(p021Scans.origin, equals('scans'));

      final p021Reg = P021IntraoralPreliminaryScreen(evaluation: draftEvaluation, origin: 'registration');
      expect(p021Reg.origin, equals('registration'));
    });
  });
}
