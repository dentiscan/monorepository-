import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/screens/p001_patient_login_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p008_patient_recover_account_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p037_patient_wrong_password_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p038_patient_account_locked_screen.dart';
import 'package:frontend/features/registration_patient/data/patient_registration_repository.dart';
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

class MockAuthRepoTest extends AuthRepository {
  final bool shouldFailWrongPassword;
  final bool shouldFailLockout;

  MockAuthRepoTest({
    this.shouldFailWrongPassword = false,
    this.shouldFailLockout = false,
  });

  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    if (shouldFailLockout) {
      throw Exception('Cuenta bloqueada por 15 minutos (HTTP 423).');
    }
    if (shouldFailWrongPassword) {
      throw Exception('Credenciales incorrectas (HTTP 401).');
    }
    return {
      'status': 'success',
      'access_token': 'jwt_patient_valid_test_token',
      'refresh_token': 'refresh_patient_test_token',
      'role': 'PATIENT',
      'user': {
        'id': 'pat-usr-001',
        'email': email,
        'role': 'PATIENT',
      },
      'patient': {
        'id': 'pat-001',
        'full_name': 'Camila Vega',
        'clinic_id': 'clinic-test-123',
        'clinic_name': 'Clínica Dental San Marcos',
      },
    };
  }

  @override
  Future<Map<String, dynamic>> requestPasswordResetOtp(String email) async {
    return {'status': 'success', 'message': 'OTP sent'};
  }

  @override
  Future<Map<String, dynamic>> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) async {
    if (otp != '123456') {
      throw Exception('Código incorrecto o expirado');
    }
    return {'status': 'success', 'reset_token': 'reset_jwt_token_abc'};
  }

  @override
  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {
    return {'status': 'success', 'message': 'Password updated'};
  }
}

class MockPatientRegRepoTest extends PatientRegistrationRepository {
  final bool shouldRejectCode;

  MockPatientRegRepoTest({this.shouldRejectCode = false});

  @override
  Future<Map<String, dynamic>> validateInvitationCode(String code) async {
    if (shouldRejectCode || code == 'EXPIRED') {
      throw Exception('Código expirado o inválido (HTTP 410)');
    }
    return {
      'valid': true,
      'clinic_id': 'clinic-777',
      'clinic_name': 'Clínica Odontológica Central',
      'code_type': 'SHARED',
    };
  }
}

Widget wrapWithMaterial(Widget child, {ThemeMode mode = ThemeMode.light}) {
  return ProviderScope(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: mode,
      home: child,
    ),
  );
}

void setMobileSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() => tester.view.resetPhysicalSize());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Suite Integral E2E - 17 Pantallas Figma del Paciente', () {
    testWidgets('1. P-001 Acceso del paciente: renders form, checkbox y enlaces', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        P001PatientLoginScreen(authRepository: MockAuthRepoTest()),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Acceso del Paciente'), findsOneWidget);
      expect(find.byKey(const Key('p001_email_input')), findsOneWidget);
      expect(find.byKey(const Key('p001_password_input')), findsOneWidget);
      expect(find.byKey(const Key('p001_remember_me_checkbox')), findsOneWidget);
      expect(find.byKey(const Key('p001_submit_button')), findsOneWidget);
      expect(find.byKey(const Key('p001_clinic_code_button')), findsOneWidget);
    });

    testWidgets('2. P-002 Código de la clínica: input validation & actions', (tester) async {
      setMobileSize(tester);
      final repo = MockPatientRegRepoTest();
      await tester.pumpWidget(wrapWithMaterial(
        P002ClinicCodeScreen(repository: repo),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Código de la clínica'), findsOneWidget);
      expect(find.byKey(const Key('p002_code_input')), findsOneWidget);

      final button = tester.widget<ElevatedButton>(find.byKey(const Key('p002_validate_button')));
      expect(button.enabled, isFalse);

      await tester.enterText(find.byKey(const Key('p002_code_input')), 'CLNICADE-08872');
      await tester.pumpAndSettle();

      final updatedButton = tester.widget<ElevatedButton>(find.byKey(const Key('p002_validate_button')));
      expect(updatedButton.enabled, isTrue);
    });

    testWidgets('3. P-003 Lectura QR: visor central, linterna y trigger de simulador', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P003QrScannerScreen(),
      ));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Escanear código QR'), findsOneWidget);
      expect(find.byKey(const Key('p003_torch_toggle')), findsOneWidget);
      expect(find.byKey(const Key('p003_manual_code_button')), findsOneWidget);
      expect(find.byKey(const Key('p003_simulator_trigger')), findsOneWidget);

      await tester.tap(find.byKey(const Key('p003_simulator_trigger')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Simulador de lectura QR'), findsOneWidget);
    });

    testWidgets('4. P-005 Captura Frontal: pasos 1 de 3, overlay bucal y flash toggle', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P005FrontalCaptureScreen(),
      ));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.textContaining('Captura Frontal'), findsOneWidget);
      expect(find.textContaining('Paso 1 de 3'), findsOneWidget);
      expect(find.byKey(const Key('p005_shutter_button')), findsOneWidget);
      expect(find.byKey(const Key('p005_flash_button')), findsOneWidget);
    });

    testWidgets('5. P-007 Inicio Paciente: visualiza paciente real y estado unlinked / linked', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P007PatientDashboardScreen(),
      ));
      await tester.pumpAndSettle();

      expect(find.textContaining('Hola,'), findsOneWidget);
      expect(find.text('Progreso de Tratamiento'), findsOneWidget);
      expect(find.byKey(const Key('p007_start_capture_button')), findsNothing);
      expect(find.byKey(const Key('p007_quick_qr')), findsNothing);
      expect(find.byKey(const Key('p007_quick_privacy')), findsNothing);
    });

    testWidgets('6. P-008 Recuperación de cuenta: Variante 1 (Email) -> Variante 2 (OTP)', (tester) async {
      setMobileSize(tester);
      final authRepo = MockAuthRepoTest();
      await tester.pumpWidget(wrapWithMaterial(
        P008PatientRecoverAccountScreen(repository: authRepo),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Recuperar cuenta'), findsOneWidget);
      expect(find.byKey(const Key('p008_email_input')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('p008_email_input')), 'paciente@test.com');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('p008_send_otp_button')));
      await tester.pumpAndSettle();

      expect(find.text('Código de verificación'), findsOneWidget);
      expect(find.byKey(const Key('p008_otp_input')), findsOneWidget);
      expect(find.byKey(const Key('p008_new_password_input')), findsOneWidget);
      expect(find.byKey(const Key('p008_confirm_password_input')), findsOneWidget);
    });

    testWidgets('7. P-032 Política de Privacidad: renderiza artículos formales y Ley N° 29733', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P032PrivacyPolicyScreen(),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Política de Privacidad'), findsOneWidget);
      expect(find.textContaining('Ley N° 29733'), findsWidgets);
      expect(find.byKey(const Key('p032_accept_button')), findsOneWidget);
    });

    testWidgets('8. P-033 Bienvenido: saludo amigable, detalles de clínica e inicio', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P033PatientWelcomeScreen(
          patientName: 'Valeria Ramos',
          clinicName: 'Clínica Dental San Marcos',
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Tu cuenta se creó\ncorrectamente'), findsOneWidget);
      expect(find.text('Valeria Ramos'), findsOneWidget);
      expect(find.text('Clínica Dental San Marcos'), findsOneWidget);
      expect(find.byKey(const Key('p033_start_eval_button')), findsOneWidget);
      expect(find.byKey(const Key('p033_home_button')), findsOneWidget);
    });

    testWidgets('9. P-035 Correo Duplicado: alerta de conflicto e inicio de sesión', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P035EmailDuplicateScreen(email: 'existente@dentiscan.pe'),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Correo ya registrado'), findsOneWidget);
      expect(find.text('existente@dentiscan.pe'), findsOneWidget);
      expect(find.byKey(const Key('p035_login_button')), findsOneWidget);
      expect(find.byKey(const Key('p035_recover_button')), findsOneWidget);
    });

    testWidgets('10. P-037 Contraseña Incorrecta: badge de intentos y botón recuperar', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P037PatientWrongPasswordScreen(
          email: 'paciente@error.com',
          attemptsLeft: 2,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('No se pudo iniciar sesión'), findsOneWidget);
      expect(find.textContaining('Te quedan 2 intentos'), findsOneWidget);
      expect(find.byKey(const Key('p037_retry_button')), findsOneWidget);
      expect(find.byKey(const Key('p037_recover_button')), findsOneWidget);
    });

    testWidgets('11. P-038 Acceso Restringido: candado de bloqueo temporal por 15 min', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P038PatientAccountLockedScreen(
          email: 'bloqueado@dentiscan.pe',
          lockDurationMinutes: 15,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Acceso Restringido'), findsOneWidget);
      expect(find.textContaining('15 minutos'), findsWidgets);
      expect(find.byKey(const Key('p038_back_button')), findsOneWidget);
    });

    testWidgets('12. P-042 Permisos de Cámara: soporte modo QR y modo Intraoral', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P042CameraPermissionScreen(purpose: 'INTRAORAL'),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Dental Intraoral'), findsOneWidget);
      expect(find.byKey(const Key('p042_allow_button')), findsOneWidget);
      expect(find.byKey(const Key('p042_cancel_button')), findsOneWidget);
    });

    testWidgets('13. P-057 Vinculación Exitosa: confirmación, datos de clínica y navegación al inicio P-007', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P057LinkingSuccessScreen(
          clinicName: 'Clínica Especializada Dentident',
          invitationCode: 'CLNICADE-08872',
          codeType: 'SHARED',
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('¡Vinculación completada!'), findsOneWidget);
      expect(find.text('Clínica Especializada Dentident'), findsOneWidget);
      expect(find.text('CLNICADE-08872'), findsOneWidget);
      expect(find.byKey(const Key('p057_home_button')), findsOneWidget);
      expect(find.byKey(const Key('p057_start_evaluation_button')), findsOneWidget);
    });

    testWidgets('14. P-058 Código Inválido: estado de error con código afectado y opciones', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P058InvalidCodeScreen(
          code: 'CLINIC-EXPIRADO',
          reason: 'El código ha alcanzado el límite máximo de pacientes permitidos.',
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('El código no es válido'), findsOneWidget);
      expect(find.text('CLINIC-EXPIRADO'), findsOneWidget);
      expect(find.textContaining('límite máximo'), findsOneWidget);
      expect(find.byKey(const Key('p058_scan_qr_button')), findsOneWidget);
      expect(find.byKey(const Key('p058_manual_code_button')), findsOneWidget);
      expect(find.byKey(const Key('p058_continue_without_clinic_button')), findsNothing);
    });

    testWidgets('15. P-084 & P-036 Crear mi cuenta: toggle reactivo de consentimiento activa botón', (tester) async {
      setMobileSize(tester);
      await tester.pumpWidget(wrapWithMaterial(
        const P084PatientRegisterScreen(
          clinicName: 'Clínica Dental Santa Rosa',
          invitationCode: 'INV-SR2026',
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Crear mi cuenta'), findsOneWidget);
      expect(find.textContaining('Vinculando con Clínica Dental Santa Rosa'), findsOneWidget);

      final submitFinder = find.widgetWithText(ElevatedButton, 'Crear cuenta');
      expect(submitFinder, findsOneWidget);
      var btn = tester.widget<ElevatedButton>(submitFinder);
      expect(btn.enabled, isFalse);

      final checkboxFinder = find.byType(Checkbox);
      await tester.ensureVisible(checkboxFinder);
      await tester.pumpAndSettle();

      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();

      btn = tester.widget<ElevatedButton>(submitFinder);
      expect(btn.enabled, isTrue);
    });
  });
}
