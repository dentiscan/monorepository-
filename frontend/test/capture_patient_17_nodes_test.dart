import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/auth/presentation/screens/p001_patient_login_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p008_patient_recover_account_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p037_patient_wrong_password_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p038_patient_account_locked_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p002_clinic_code_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p003_qr_scanner_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p005_frontal_capture_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p032_privacy_policy_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p033_patient_welcome_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p035_email_duplicate_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p042_camera_permission_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p057_linking_success_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p058_invalid_code_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p084_patient_register_screen.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';

Widget buildFrame({
  required GlobalKey key,
  required Widget child,
  ThemeMode mode = ThemeMode.light,
}) {
  return ProviderScope(
    child: RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: mode,
        home: child,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const artifactDir = r'C:\Users\bruce\.gemini\antigravity\brain\f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

  Future<void> savePng(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData!.buffer.asUint8List();

      final fileDocs = File('../docs/screenshots/$filename');
      fileDocs.parent.createSync(recursive: true);
      fileDocs.writeAsBytesSync(bytes);

      try {
        final fileArtifact = File('$artifactDir/$filename');
        fileArtifact.parent.createSync(recursive: true);
        fileArtifact.writeAsBytesSync(bytes);
      } catch (_) {}
    });
  }

  void setupViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
  }

  group('Generación de Evidencia Visual de los 17 Nodos Figma del Paciente', () {
    testWidgets('P-001 Acceso del Paciente (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyL, child: const P001PatientLoginScreen(), mode: ThemeMode.light));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p001_patient_login_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyD, child: const P001PatientLoginScreen(), mode: ThemeMode.dark));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p001_patient_login_dark.png');
    });

    testWidgets('P-002 Código de la Clínica (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyL, child: const P002ClinicCodeScreen(), mode: ThemeMode.light));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p002_clinic_code_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyD, child: const P002ClinicCodeScreen(), mode: ThemeMode.dark));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p002_clinic_code_dark.png');
    });

    testWidgets('P-003 Lectura de Código QR (Visor Oscuro)', (tester) async {
      setupViewport(tester);

      final key = GlobalKey();
      await tester.pumpWidget(buildFrame(key: key, child: const P003QrScannerScreen(), mode: ThemeMode.dark));
      await tester.pump(const Duration(milliseconds: 300));
      await savePng(tester, key, 'p003_qr_scanner_dark.png');
    });

    testWidgets('P-005 Captura Frontal Paso 1 de 3 (Guía Bucal)', (tester) async {
      setupViewport(tester);

      final key = GlobalKey();
      await tester.pumpWidget(buildFrame(key: key, child: const P005FrontalCaptureScreen(), mode: ThemeMode.dark));
      await tester.pump(const Duration(milliseconds: 300));
      await savePng(tester, key, 'p005_frontal_capture_dark.png');
    });

    testWidgets('P-007 Inicio del Paciente (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyL, child: const P007PatientDashboardScreen(), mode: ThemeMode.light));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p007_patient_dashboard_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyD, child: const P007PatientDashboardScreen(), mode: ThemeMode.dark));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p007_patient_dashboard_dark.png');
    });

    testWidgets('P-008 Recuperar Cuenta Variante 1 (Email) & Variante 2 (OTP)', (tester) async {
      setupViewport(tester);

      final keyStep1 = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyStep1, child: const P008PatientRecoverAccountScreen(), mode: ThemeMode.light));
      await tester.pumpAndSettle();
      await savePng(tester, keyStep1, 'p008_recover_step1_light.png');

      final keyStep1D = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyStep1D, child: const P008PatientRecoverAccountScreen(), mode: ThemeMode.dark));
      await tester.pumpAndSettle();
      await savePng(tester, keyStep1D, 'p008_recover_step1_dark.png');
    });

    testWidgets('P-032 Política de Privacidad (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyL, child: const P032PrivacyPolicyScreen(), mode: ThemeMode.light));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p032_privacy_policy_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(key: keyD, child: const P032PrivacyPolicyScreen(), mode: ThemeMode.dark));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p032_privacy_policy_dark.png');
    });

    testWidgets('P-033 Bienvenido a DentiScan (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyL,
        child: const P033PatientWelcomeScreen(
          patientName: 'Camila Vega',
          clinicName: 'Clínica Dental San Marcos',
        ),
        mode: ThemeMode.light,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p033_welcome_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyD,
        child: const P033PatientWelcomeScreen(
          patientName: 'Camila Vega',
          clinicName: 'Clínica Dental San Marcos',
        ),
        mode: ThemeMode.dark,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p033_welcome_dark.png');
    });

    testWidgets('P-035 Registro: Correo Duplicado (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyL,
        child: const P035EmailDuplicateScreen(email: 'camila.vega@dentiscan.pe'),
        mode: ThemeMode.light,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p035_email_duplicate_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyD,
        child: const P035EmailDuplicateScreen(email: 'camila.vega@dentiscan.pe'),
        mode: ThemeMode.dark,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p035_email_duplicate_dark.png');
    });

    testWidgets('P-037 Contraseña Incorrecta (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyL,
        child: const P037PatientWrongPasswordScreen(email: 'paciente@ejemplo.com', attemptsLeft: 3),
        mode: ThemeMode.light,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p037_wrong_password_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyD,
        child: const P037PatientWrongPasswordScreen(email: 'paciente@ejemplo.com', attemptsLeft: 3),
        mode: ThemeMode.dark,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p037_wrong_password_dark.png');
    });

    testWidgets('P-038 Acceso Restringido 15 Minutos (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyL,
        child: const P038PatientAccountLockedScreen(email: 'bloqueado@ejemplo.com', lockDurationMinutes: 15),
        mode: ThemeMode.light,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p038_account_locked_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyD,
        child: const P038PatientAccountLockedScreen(email: 'bloqueado@ejemplo.com', lockDurationMinutes: 15),
        mode: ThemeMode.dark,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p038_account_locked_dark.png');
    });

    testWidgets('P-042 Permisos de Cámara QR vs Intraoral (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyL,
        child: const P042CameraPermissionScreen(purpose: 'QR'),
        mode: ThemeMode.light,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p042_camera_permission_qr_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyD,
        child: const P042CameraPermissionScreen(purpose: 'INTRAORAL'),
        mode: ThemeMode.dark,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p042_camera_permission_intraoral_dark.png');
    });

    testWidgets('P-057 Vinculación Completada (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyL,
        child: const P057LinkingSuccessScreen(
          clinicName: 'Clínica Especializada Dentident',
          invitationCode: 'CLNICADE-08872',
          codeType: 'SHARED',
        ),
        mode: ThemeMode.light,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p057_linking_success_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyD,
        child: const P057LinkingSuccessScreen(
          clinicName: 'Clínica Especializada Dentident',
          invitationCode: 'CLNICADE-08872',
          codeType: 'SHARED',
        ),
        mode: ThemeMode.dark,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p057_linking_success_dark.png');
    });

    testWidgets('P-058 Vincular Clínica: Código Inválido (Light & Dark)', (tester) async {
      setupViewport(tester);

      final keyL = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyL,
        child: const P058InvalidCodeScreen(
          code: 'CLINIC-EXPIRADO',
          reason: 'El código ha alcanzado el límite de 20 pacientes en periodo de prueba.',
        ),
        mode: ThemeMode.light,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyL, 'p058_invalid_code_light.png');

      final keyD = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: keyD,
        child: const P058InvalidCodeScreen(
          code: 'CLINIC-EXPIRADO',
          reason: 'El código ha alcanzado el límite de 20 pacientes en periodo de prueba.',
        ),
        mode: ThemeMode.dark,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, keyD, 'p058_invalid_code_dark.png');
    });

    testWidgets('P-084 & P-036 Crear mi Cuenta (Unchecked & Checked Consent)', (tester) async {
      setupViewport(tester);

      // P-084 Unchecked (Light)
      final key84 = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: key84,
        child: const P084PatientRegisterScreen(
          clinicName: 'Clínica Dental San Marcos',
          invitationCode: 'CLNICADE-08872',
        ),
        mode: ThemeMode.light,
      ));
      await tester.pumpAndSettle();
      await savePng(tester, key84, 'p084_patient_register_unchecked_light.png');

      // P-036 Checked (Dark)
      final key36 = GlobalKey();
      await tester.pumpWidget(buildFrame(
        key: key36,
        child: const P084PatientRegisterScreen(
          clinicName: 'Clínica Dental San Marcos',
          invitationCode: 'CLNICADE-08872',
        ),
        mode: ThemeMode.dark,
      ));
      await tester.pumpAndSettle();

      final cb = find.byType(Checkbox);
      await tester.ensureVisible(cb);
      await tester.pumpAndSettle();
      await tester.tap(cb);
      await tester.pumpAndSettle();
      await savePng(tester, key36, 'p036_patient_register_checked_dark.png');
    });
  });
}

