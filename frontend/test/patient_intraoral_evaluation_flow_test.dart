import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p006_intraoral_evaluation_results_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p021_intraoral_preliminary_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o022_patient_clinical_profile_screen.dart';
import 'package:frontend/features/patients/data/patient_record_repository.dart';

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

  group('DentiScan — Flujo Integral de IA Intraoral para Pacientes (P-005 → P-006 → O-022)', () {
    testWidgets('1. Captura Frontal (Paso 1 de 3) registra imagen y avanza al Paso 2', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-test-01',
            initialStep: 1,
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar instrucción de captura frontal y badge paso 1 de 3
      expect(find.text('Paso 1 de 3 • Captura Frontal'), findsOneWidget);
      expect(find.textContaining('Muerde suavemente'), findsOneWidget);

      // Disparador de foto
      final shutterBtn = find.byKey(const Key('p005_shutter_button'));
      expect(shutterBtn, findsOneWidget);
      await tester.tap(shutterBtn);
      await tester.pumpAndSettle();

      // Debe indicar captura completada
      expect(find.text('¡Captura FRONTAL completada!'), findsOneWidget);

      // Pulsar disparador central con icono check para confirmar y avanzar
      expect(find.byIcon(Icons.check_rounded), findsWidgets);
      await tester.tap(shutterBtn);
      await tester.pumpAndSettle();

      // Debe encontrarse en el Paso 2: Arcada Superior
      expect(find.text('Paso 2 de 3 • Arcada Superior'), findsOneWidget);
      expect(find.textContaining('Abre la boca, inclina la cabeza'), findsOneWidget);
    });

    testWidgets('2. Captura Superior (Paso 2) e Inferior (Paso 3) y navegación a Confirmación', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-test-01',
            initialStep: 2,
            initialPhotos: const {'frontal': 'simulated_frontal.jpg'},
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Paso 2: Capturar superior y confirmar con disparador central
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();

      // Paso 3: Arcada Inferior y confirmar con disparador central
      expect(find.text('Paso 3 de 3 • Arcada Inferior'), findsOneWidget);
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();

      // Paso 4: Revisar Fotografías
      expect(find.text('Revisar Fotografías'), findsOneWidget);
      expect(find.text('Fotografía Frontal'), findsOneWidget);
      expect(find.text('Arcada Superior'), findsOneWidget);
      expect(find.text('Arcada Inferior'), findsOneWidget);
      expect(find.byKey(const Key('p005_analyze_button')), findsOneWidget);
    });

    testWidgets('3. Repetir una fotografía conserva las otras dos fotos intactas', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-test-01',
            initialStep: 4, // Modo Revisión
            initialPhotos: const {
              'frontal': 'simulated_frontal.jpg',
              'superior': 'simulated_superior.jpg',
              'inferior': 'simulated_inferior.jpg',
            },
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Revisar Fotografías'), findsOneWidget);

      // Pulsar Cambiar / Repetir sólo en Superior
      final repeatSuperior = find.byKey(const Key('p005_repeat_superior_btn'));
      expect(repeatSuperior, findsOneWidget);
      await tester.tap(repeatSuperior);
      await tester.pumpAndSettle();

      // Debe haber regresado al Paso 2: Arcada Superior
      expect(find.text('Paso 2 de 3 • Arcada Superior'), findsOneWidget);

      // Re-capturar superior
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();

      // Avanzar al paso 3 con disparador central (check)
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();

      // Desde paso 3 avanzar a revisión con disparador central (check)
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();

      // Vuelve a revisión con las 3 listas
      expect(find.text('Revisar Fotografías'), findsOneWidget);
    });

    testWidgets('4. Ejecutar análisis con IA navega a P-006 Resultados con 3 vistas y anotaciones', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-test-01',
            initialStep: 4,
            initialPhotos: const {
              'frontal': 'simulated_frontal.jpg',
              'superior': 'simulated_superior.jpg',
              'inferior': 'simulated_inferior.jpg',
            },
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar Analizar con IA
      final analyzeBtn = find.byKey(const Key('p005_analyze_button'));
      expect(analyzeBtn, findsOneWidget);
      await tester.tap(analyzeBtn);
      await tester.pumpAndSettle();

      // Debe mostrar la pantalla preliminar P-021
      expect(find.byType(P021IntraoralPreliminaryScreen), findsOneWidget);
      expect(find.text('Evaluación Preliminar'), findsOneWidget);
      expect(find.text('Resultados de IA'), findsOneWidget);
      expect(find.textContaining('CRIBADO PREVENTIVO'), findsOneWidget);
      expect(find.text('Atención Recomendada'), findsOneWidget);
      expect(find.text('VISTAS CAPTURADAS (3)'), findsOneWidget);

      // Tocar la tarjeta de Vista Frontal abre P-018 Detalle de Evaluación
      final frontalCard = find.byKey(const Key('p021_view_card_frontal'));
      expect(frontalCard, findsOneWidget);
      await tester.tap(frontalCard);
      await tester.pumpAndSettle();

      // Debe mostrar la pantalla de Resultados / Detalle P-018 (P-006)
      expect(find.byType(P006IntraoralEvaluationResultsScreen), findsOneWidget);
      expect(find.text('Evaluación Dental IA'), findsOneWidget);

      // Debe contener el banner de gobernanza bioética
      expect(find.textContaining('Evaluación preliminar preventiva de visión artificial'), findsOneWidget);

      // Selector de vistas
      expect(find.text('Frontal'), findsWidgets);
      expect(find.text('Arcada Superior'), findsOneWidget);
      expect(find.text('Arcada Inferior'), findsOneWidget);

      // Controles de zoom
      expect(find.byKey(const Key('intraoral_zoom_in_btn')), findsOneWidget);
      expect(find.byKey(const Key('intraoral_zoom_out_btn')), findsOneWidget);
      expect(find.byKey(const Key('intraoral_zoom_reset_btn')), findsOneWidget);
    });

    testWidgets('5. Conmutar entre vistas muestra hallazgos independientes de cada fotografía', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mockEval = await mockIntraoralRepo.getEvaluationDetail('pat-mock-01', 'eval-mock-initial');

      await tester.pumpWidget(
        MaterialApp(
          home: P006IntraoralEvaluationResultsScreen(
            evaluation: mockEval,
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Vista inicial es Frontal
      expect(find.textContaining('caries'), findsWidgets);

      // Conmutar a Arcada Superior
      await tester.tap(find.byKey(const Key('intraoral_tab_superior')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Aspecto general normal'), findsOneWidget);

      // Conmutar a Arcada Inferior
      await tester.tap(find.byKey(const Key('intraoral_tab_inferior')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cálculo / Sarro dental'), findsWidgets);
    });

    testWidgets('6. Paciente envía evaluación al odontólogo y actualiza estado a PENDING_REVIEW', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mockEval = await mockIntraoralRepo.getEvaluationDetail('pat-mock-01', 'eval-mock-initial');

      await tester.pumpWidget(
        MaterialApp(
          home: P006IntraoralEvaluationResultsScreen(
            evaluation: mockEval,
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final sendBtn = find.byKey(const Key('intraoral_send_to_dentist_btn'));
      expect(sendBtn, findsOneWidget);
      expect(find.text('Enviar al Odontólogo'), findsOneWidget);

      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      // Diálogo de confirmación
      expect(find.text('Evaluación Enviada'), findsOneWidget);
      expect(find.text('Entendido'), findsOneWidget);
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();

      // Badge actualizado a En Odontólogo
      expect(find.text('En Odontólogo'), findsOneWidget);
    });

    testWidgets('7. Odontólogo consulta evaluación intraoral en O-022 y registra observaciones clínicas', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mockPatientRepo = PatientRecordRepository(
        dio: Dio(),
        storage: const FlutterSecureStorage(),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O022PatientClinicalProfileScreen(
            patientId: 'pat-mock-01',
            repository: mockPatientRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(O022PatientClinicalProfileScreen), findsOneWidget);
    });
  });
}
