import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';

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

  group('DentiScan — Guías Flotantes y Controles de Cámara (P-005)', () {
    testWidgets('1. Pulsar el encabezado del Paso 1 abre la Guía Frontal con sus 6 indicaciones', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-guide-01',
            initialStep: 1,
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar indicador de paso 1
      final stepHeader = find.byKey(const Key('p005_step_header'));
      expect(stepHeader, findsOneWidget);
      await tester.tap(stepHeader);
      await tester.pumpAndSettle();

      // Verificar Modal Bottom Sheet
      expect(find.text('Cómo tomar la fotografía frontal'), findsOneWidget);
      expect(find.textContaining('Coloca el teléfono frente a tu boca'), findsOneWidget);
      expect(find.textContaining('Separa suavemente los labios'), findsOneWidget);
      expect(find.textContaining('Dientes anteriores en oclusión'), findsOneWidget);

      // Botón Entendido
      final dismissBtn = find.byKey(const Key('p005_guide_dismiss_button'));
      expect(dismissBtn, findsOneWidget);
      await tester.tap(dismissBtn);
      await tester.pumpAndSettle();

      // Modal cerrado, se conserva pantalla de captura
      expect(find.text('Cómo tomar la fotografía frontal'), findsNothing);
      expect(find.text('Paso 1 de 3 • Captura Frontal'), findsOneWidget);
    });

    testWidgets('2. Pulsar botón de información en Paso 2 abre Guía de Arcada Superior', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-guide-01',
            initialStep: 2,
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar icono info
      final infoBtn = find.byKey(const Key('p005_info_button'));
      expect(infoBtn, findsOneWidget);
      await tester.tap(infoBtn);
      await tester.pumpAndSettle();

      expect(find.text('Cómo tomar la fotografía de la arcada superior'), findsOneWidget);
      expect(find.textContaining('bóveda palatina'), findsOneWidget);
      expect(find.textContaining('Paladar y superficies oclusales'), findsOneWidget);

      await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
      await tester.pumpAndSettle();
      expect(find.text('Paso 2 de 3 • Arcada Superior'), findsOneWidget);
    });

    testWidgets('3. Pulsar encabezado en Paso 3 abre Guía de Arcada Inferior', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: P005FrontalCaptureScreen(
            patientId: 'pat-guide-01',
            initialStep: 3,
            repository: mockIntraoralRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final stepHeader = find.byKey(const Key('p005_step_header'));
      await tester.tap(stepHeader);
      await tester.pumpAndSettle();

      expect(find.text('Cómo tomar la fotografía de la arcada inferior'), findsOneWidget);
      expect(find.textContaining('lengua no impida la visualización'), findsOneWidget);
      expect(find.textContaining('Superficies oclusales inferiores con lengua retraída'), findsOneWidget);

      await tester.tap(find.byKey(const Key('p005_guide_dismiss_button')));
      await tester.pumpAndSettle();
      expect(find.text('Paso 3 de 3 • Arcada Inferior'), findsOneWidget);
    });
  });
}

