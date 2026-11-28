import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/auth/presentation/screens/o001_login_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o046_odontogram_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o085_subscription_checkout_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o087_subscription_receipt_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p084_patient_register_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o015_schedules_screen.dart';

Widget buildDarkScreen({required GlobalKey key, required Widget child}) {
  return ProviderScope(
    child: RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.dark,
        home: child,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('../docs/screenshots/$filename');
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(byteData!.buffer.asUint8List());
    });
  }

  group('Capturas de Muestra Representativa en Modo Oscuro (Figma O-148)', () {
    testWidgets('1. Autenticación O-001 Login en Dark Mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildDarkScreen(
          key: key,
          child: const O001LoginScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o001_login_dark.png');
    });

    testWidgets('2. Odontograma Interactivo O-046 en Dark Mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildDarkScreen(
          key: key,
          child: const O046OdontogramScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Mendoza (Demo)',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o046_odontogram_dark.png');
    });

    testWidgets('3. Radiografías O-030 Subir Radiografía en Dark Mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildDarkScreen(
          key: key,
          child: const O030UploadRadiographScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Mendoza',
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o030_radiograph_upload_dark.png');
    });

    testWidgets('4. Checkout Suscripción O-085 en Dark Mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildDarkScreen(
          key: key,
          child: const O085SubscriptionCheckoutScreen(
            initialPlan: {
              'plan_name': 'Plan Profesional Mensual',
              'amount_soles': '89.00',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o085_checkout_dark.png');
    });

    testWidgets('5. Comprobante O-087 en Dark Mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildDarkScreen(
          key: key,
          child: const O087SubscriptionReceiptScreen(
            data: {
              'invoice_number': 'FAC-2026-00042',
              'plan_name': 'Plan Profesional Mensual',
              'amount_soles': '89.00',
              'method': 'Tarjeta VISA **** 4242',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o087_receipt_dark.png');
    });

    testWidgets('6. Flujo Paciente P-084 Registro en Dark Mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildDarkScreen(
          key: key,
          child: const P084PatientRegisterScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'p084_patient_register_dark.png');
    });

    testWidgets('7. Horarios de Atención O-015 en Dark Mode', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildDarkScreen(
          key: key,
          child: const O015SchedulesScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o015_schedules_dark.png');
    });
  });
}
