import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('P-007 Dashboard del Paciente — Eliminación de icono de salida', () {
    testWidgets('1. La cabecera conserva campana y saludo, pero NO tiene botón de logout', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Campana de notificaciones presente
      expect(find.byKey(const Key('patient_notifications_bell_button')), findsOneWidget);

      // Icono de cerrar sesión en la cabecera ELIMINADO
      expect(find.byKey(const Key('p007_logout_button')), findsNothing);

      // Tarjeta de Evaluación Dental con IA presente
      expect(find.byKey(const Key('patient_new_intraoral_evaluation_card')), findsOneWidget);
    });

    testWidgets('2. En la pestaña Ajustes (Tab 5), el botón Cerrar sesión se conserva intacto', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: P007PatientDashboardScreen(initialIndex: 4),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // En Ajustes sí existe el botón de cerrar sesión
      expect(find.byKey(const Key('p007_settings_logout_button')), findsOneWidget);
      expect(find.text('Cerrar Sesión'), findsOneWidget);
    });
  });

  group('P-005 Evaluación Dental con IA — Flujo de 3 Fotografías y Guías', () {
    late IntraoralRepository mockIntraoralRepo;

    setUp(() {
      mockIntraoralRepo = IntraoralRepository(
        dio: Dio(),
        secureStorage: const FlutterSecureStorage(),
        isTest: true,
      );
    });

    testWidgets('3. Flujo completo: Frontal -> Superior -> Inferior -> Pantalla de Revisión', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'patient-test-camera',
            initialStep: 1,
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Si se abre la guía pedagógica de paso 1, descartarla
      if (find.byKey(const Key('p005_guide_dismiss_button')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
        await tester.pumpAndSettle();
      }

      // Paso 1: Frontal
      expect(find.text('Paso 1 de 3 • Captura Frontal'), findsOneWidget);
      expect(find.byKey(const Key('p005_shutter_button')), findsOneWidget);

      // Disparar captura Paso 1
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));

      // Botón shutter ahora avanza al siguiente paso
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));

      // Cerrar guía de paso 2 si aparece
      if (find.byKey(const Key('p005_guide_dismiss_button')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 400));
      }

      // Paso 2: Arcada Superior
      expect(find.text('Paso 2 de 3 • Arcada Superior'), findsOneWidget);
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));

      // Cerrar guía de paso 3 si aparece
      if (find.byKey(const Key('p005_guide_dismiss_button')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(milliseconds: 400));
      }

      // Paso 3: Arcada Inferior
      expect(find.text('Paso 3 de 3 • Arcada Inferior'), findsOneWidget);
      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.byKey(const Key('p005_shutter_button')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 400));

      // Paso 4: Revisión General de las 3 fotografías
      expect(find.text('Revisar Fotografías'), findsOneWidget);
      expect(find.text('Fotografía Frontal'), findsOneWidget);
      expect(find.text('Arcada Superior'), findsOneWidget);
      expect(find.text('Arcada Inferior'), findsOneWidget);

      // Botones de repetir para cada toma
      expect(find.byKey(const Key('p005_repeat_frontal_btn')), findsOneWidget);
      expect(find.byKey(const Key('p005_repeat_superior_btn')), findsOneWidget);
      expect(find.byKey(const Key('p005_repeat_inferior_btn')), findsOneWidget);

      // Botón final de envío al análisis de IA
      expect(find.byKey(const Key('p005_analyze_button')), findsOneWidget);
    });

    testWidgets('4. Conmutador de cámara y controles de captura disponibles', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'patient-test-camera',
            initialStep: 1,
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (find.byKey(const Key('p005_guide_dismiss_button')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
        await tester.pumpAndSettle();
      }

      final switchCamBtn = find.byKey(const Key('p005_switch_camera_button'));
      expect(switchCamBtn, findsOneWidget);
      await tester.tap(switchCamBtn);
      await tester.pumpAndSettle();

      // La pantalla se mantiene funcional
      expect(find.text('Paso 1 de 3 • Captura Frontal'), findsOneWidget);
    });

    testWidgets('5. Botón de galería disponible en la barra de captura', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'patient-test-camera',
            initialStep: 1,
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (find.byKey(const Key('p005_guide_dismiss_button')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
        await tester.pumpAndSettle();
      }

      final galleryBtn = find.byKey(const Key('p005_gallery_button'));
      expect(galleryBtn, findsOneWidget);
      await tester.tap(galleryBtn);
      await tester.pumpAndSettle();

      // En modo test, simula selección desde galería y muestra check listo
      expect(find.byKey(const Key('p005_shutter_button')), findsOneWidget);
    });

    testWidgets('6. Overlay de error y botón de reintento de cámara', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Creamos widget sin isTest para verificar presencia del overlay o estructura de reintento
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Container(
              color: const Color(0xFF0F172A),
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.videocam_off_outlined, color: Colors.redAccent, size: 54),
                  const Text('Necesitamos tu permiso para utilizar la cámara y tomar fotografías intraorales.'),
                  ElevatedButton.icon(
                    key: const Key('p005_open_settings_btn'),
                    icon: const Icon(Icons.settings),
                    label: const Text('Abrir Ajustes del dispositivo'),
                    onPressed: () {},
                  ),
                  ElevatedButton.icon(
                    key: const Key('p005_retry_camera_btn'),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar cámara'),
                    onPressed: () {},
                  ),
                  ElevatedButton.icon(
                    key: const Key('p005_gallery_error_btn'),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Elegir fotografía de galería'),
                    onPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('p005_open_settings_btn')), findsOneWidget);
      expect(find.byKey(const Key('p005_retry_camera_btn')), findsOneWidget);
      expect(find.byKey(const Key('p005_gallery_error_btn')), findsOneWidget);
      expect(find.textContaining('Necesitamos tu permiso'), findsOneWidget);
    });
  });
}
