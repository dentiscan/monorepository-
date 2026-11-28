import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/router/app_router.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/account/presentation/p031_patient_edit_profile_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p002_clinic_code_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p003_qr_scanner_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p032_privacy_policy_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p035_email_duplicate_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p042_camera_permission_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p057_linking_success_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p058_invalid_code_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p084_patient_register_screen.dart';

Widget makeTestApp() {
  return ProviderScope(
    child: MaterialApp.router(
      routerConfig: appRouter,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
    ),
  );
}

void setScreenSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() => tester.view.resetPhysicalSize());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Pruebas Obligatorias de Rutas del Registro y Flujo del Paciente en appRouter', () {
    testWidgets('1. /patient/clinic-code se resuelve correctamente y muestra P002ClinicCodeScreen', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());
      appRouter.go('/patient/clinic-code');
      await tester.pumpAndSettle();

      expect(find.byType(P002ClinicCodeScreen), findsOneWidget);
      expect(find.text('Código de la clínica'), findsOneWidget);
      expect(find.text('Ingresar'), findsOneWidget);
      expect(find.text('Escanear QR'), findsOneWidget);
    });

    testWidgets('2. O-001 navegar a /patient/clinic-code no arroja Page Not Found', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());
      appRouter.go('/');
      await tester.pumpAndSettle();

      final guestBtn = find.text('Paciente Invitado / Código');
      expect(guestBtn, findsOneWidget);

      await tester.ensureVisible(guestBtn);
      await tester.tap(guestBtn);
      await tester.pumpAndSettle();

      expect(find.textContaining('Page Not Found'), findsNothing);
      expect(find.byType(P002ClinicCodeScreen), findsOneWidget);
    });

    testWidgets('3. /patient/scan-qr se resuelve correctamente y muestra P003QrScannerScreen', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());
      appRouter.go('/patient/scan-qr');
      // P003 tiene un AnimationController continuo (láser de escaneo), por lo que usamos pump con duración finita
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(P003QrScannerScreen), findsOneWidget);
      expect(find.textContaining('Page Not Found'), findsNothing);
    });

    testWidgets('4. /patient/clinic-confirmation se resuelve en modo pre-registro con datos', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());
      appRouter.go(
        '/patient/clinic-confirmation',
        extra: {
          'clinicId': 'c-100',
          'clinicName': 'Clínica Dental San Marcos',
          'clinicCity': 'Huánuco, Perú',
          'invitationCode': 'CLINICA-100',
          'isPreRegistration': true,
        },
      );
      await tester.pumpAndSettle();

      expect(find.byType(P057LinkingSuccessScreen), findsOneWidget);
      expect(find.text('Clínica verificada'), findsOneWidget);
      expect(find.text('Clínica Dental San Marcos'), findsOneWidget);
      expect(find.text('CLINICA-100'), findsOneWidget);
      expect(find.text('Crear Cuenta'), findsOneWidget);
      expect(find.text('Volver'), findsOneWidget);
    });

    testWidgets('5. /patient/linking-success se resuelve en modo post-registro', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());
      appRouter.go(
        '/patient/linking-success',
        extra: {
          'clinicId': 'c-100',
          'clinicName': 'Clínica Dental San Marcos',
          'invitationCode': 'CLINICA-100',
          'isPreRegistration': false,
        },
      );
      await tester.pumpAndSettle();

      expect(find.byType(P057LinkingSuccessScreen), findsOneWidget);
      expect(find.text('¡Vinculación completada!'), findsOneWidget);
      expect(find.text('Ir a mi inicio'), findsOneWidget);
    });

    testWidgets('6. /patient/register recibe argumentos de clínica y muestra banner de vinculación', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());
      appRouter.go(
        '/patient/register',
        extra: {
          'invitationCode': 'CLINICA-100',
          'clinicName': 'Clínica Dental San Marcos',
          'clinicId': 'c-100',
        },
      );
      await tester.pumpAndSettle();

      expect(find.byType(P084PatientRegisterScreen), findsOneWidget);
      expect(find.text('Crear mi cuenta'), findsOneWidget);
      expect(find.textContaining('Vinculando con Clínica Dental San Marcos'), findsOneWidget);
      expect(find.text('Nombre'), findsOneWidget);
      expect(find.text('Apellido'), findsOneWidget);
    });

    testWidgets('7. /patient/error/invalid-code muestra pantalla P058InvalidCodeScreen', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());
      appRouter.go(
        '/patient/error/invalid-code',
        extra: {
          'code': 'EXP-999',
          'title': 'Código Expirado',
          'reason': 'El código ha superado las 48 horas de vigencia.',
        },
      );
      await tester.pumpAndSettle();

      expect(find.byType(P058InvalidCodeScreen), findsOneWidget);
      expect(find.text('Código Expirado'), findsOneWidget);
      expect(find.text('Escanear otro código QR'), findsOneWidget);
      expect(find.text('Ingresar código manual'), findsOneWidget);
    });

    testWidgets('8. /patient/error/duplicate-email muestra pantalla P035EmailDuplicateScreen', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());
      appRouter.go(
        '/patient/error/duplicate-email',
        extra: {
          'email': 'paciente_existente@dentiscan.pe',
        },
      );
      await tester.pumpAndSettle();

      expect(find.byType(P035EmailDuplicateScreen), findsOneWidget);
      expect(find.text('Correo ya registrado'), findsOneWidget);
      expect(find.textContaining('paciente_existente@dentiscan.pe'), findsOneWidget);
    });

    testWidgets('9. /patient/camera-permission muestra P042CameraPermissionScreen', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());
      appRouter.go(
        '/patient/camera-permission',
        extra: {'purpose': 'QR'},
      );
      await tester.pumpAndSettle();

      expect(find.byType(P042CameraPermissionScreen), findsOneWidget);
      expect(find.text('Escanear Código de Clínica'), findsOneWidget);
    });

    testWidgets('10. Conservación de rutas previas: /patient/profile/edit y /patient/privacy-policy', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(makeTestApp());

      // Ruta editar perfil
      appRouter.go('/patient/profile/edit');
      await tester.pumpAndSettle();
      expect(find.byType(P031PatientEditProfileScreen), findsOneWidget);
      expect(find.textContaining('Page Not Found'), findsNothing);

      // Ruta política de privacidad
      appRouter.go('/patient/privacy-policy');
      await tester.pumpAndSettle();
      expect(find.byType(P032PrivacyPolicyScreen), findsOneWidget);
      expect(find.textContaining('Page Not Found'), findsNothing);
    });
  });
}
