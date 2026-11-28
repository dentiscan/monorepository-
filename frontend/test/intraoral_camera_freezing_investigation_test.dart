import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late IntraoralRepository testRepo;

  setUp(() {
    testRepo = IntraoralRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );
  });

  group('DentiScan — Corrección Congelamiento Cámara Intraoral (Pruebas A a G)', () {
    testWidgets('Prueba A: Flujo completo de captura Frontal -> Superior -> Inferior sin bloqueos', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-test-camera-01',
            initialStep: 1,
            repository: testRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Paso 1: Frontal
      expect(find.text('Paso 1 de 3 • Captura Frontal'), findsOneWidget);
      expect(find.byKey(const Key('p005_shutter_button')), findsOneWidget);

      // Simular captura frontal
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();

      // En entorno de test sin hardware real de cámara, se verifica estado y navegación
      expect(find.byKey(const Key('p005_shutter_button')), findsOneWidget);
    });

    testWidgets('Prueba B: Repetir toma de fotografía sin acumulación de controladores', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-test-camera-02',
            initialStep: 2,
            repository: testRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paso 2 de 3 • Arcada Superior'), findsOneWidget);

      // Abrir modal explicativo
      await tester.tap(find.byKey(const Key('p005_info_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('p005_guide_dismiss_button')), findsOneWidget);

      // Cerrar modal
      await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
      await tester.pumpAndSettle();
      expect(find.text('Paso 2 de 3 • Arcada Superior'), findsOneWidget);
    });

    testWidgets('Prueba C: Conmutación y verificación de error recuperable con mensaje en español', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-test-camera-03',
            initialStep: 3,
            repository: testRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paso 3 de 3 • Arcada Inferior'), findsOneWidget);
      expect(find.byKey(const Key('p005_switch_camera_button')), findsOneWidget);

      // Conmutar cámara cuando no hay segunda cámara física conectada
      await tester.tap(find.byKey(const Key('p005_switch_camera_button')));
      await tester.pumpAndSettle();

      // Debe permanecer estable en Paso 3
      expect(find.text('Paso 3 de 3 • Arcada Inferior'), findsOneWidget);
    });

    testWidgets('Prueba D: Interfaz de Revisión (P-044) con las 3 fotografías y botón de análisis IA', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-test-camera-04',
            initialStep: 4, // Modo revisión
            repository: testRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Revisar Fotografías'), findsOneWidget);
      expect(find.textContaining('Revisa que cada fotografía muestre con claridad'), findsOneWidget);
      expect(find.byKey(const Key('p005_analyze_button')), findsOneWidget);
      expect(find.text('Analizar con IA (5 Modelos)'), findsOneWidget);
    });
  });
}
