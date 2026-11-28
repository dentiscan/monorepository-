import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/auth/presentation/screens/o001_login_screen.dart';
import 'package:frontend/features/auth/presentation/screens/p001_patient_login_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p002_clinic_code_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p057_linking_success_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p084_patient_register_screen.dart';
import 'package:frontend/features/registration_patient/data/patient_registration_repository.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';

class MockAuthRepo extends AuthRepository {
  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    return {
      'access_token': 'test_token',
      'user': {'id': 'user-1', 'email': email, 'role': 'PATIENT'},
    };
  }
}

class MockPatientRepo extends PatientRegistrationRepository {
  @override
  Future<Map<String, dynamic>> validateInvitationCode(String code) async {
    if (code == 'INVALID') {
      throw Exception('Código inválido (404)');
    }
    return {
      'valid': true,
      'clinic_id': 'clinic-test-123',
      'clinic_name': 'Clínica Odontológica San Marcos',
      'clinic_city': 'Huánuco, Perú',
      'code_type': 'SHARED',
    };
  }
}

Widget wrapWidget(Widget child, {ThemeMode mode = ThemeMode.light}) {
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

void setScreenSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() => tester.view.resetPhysicalSize());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DentiScan — Verificación Flujo Paciente Figma (P-001, P-002, P-057, P-084)', () {
    testWidgets('1. P-001: Elimina registro directo y conserva Paciente Invitado / Código', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(wrapWidget(
        P001PatientLoginScreen(authRepository: MockAuthRepo()),
      ));
      await tester.pumpAndSettle();

      // Verifica controles principales
      expect(find.text('Acceso del Paciente'), findsOneWidget);
      expect(find.byKey(const Key('p001_email_input')), findsOneWidget);
      expect(find.byKey(const Key('p001_password_input')), findsOneWidget);
      expect(find.byKey(const Key('p001_submit_button')), findsOneWidget);

      // Botón "Paciente Invitado / Código"
      expect(find.text('Paciente Invitado / Código'), findsOneWidget);
      expect(find.byKey(const Key('p001_clinic_code_button')), findsOneWidget);

      // NO debe existir el enlace adicional "¿Eres nuevo paciente? Regístrate aquí" ni "Crear cuenta de paciente"
      expect(find.text('¿Eres nuevo paciente? Regístrate aquí'), findsNothing);
      expect(find.text('Crear cuenta de paciente'), findsNothing);
      expect(find.text('¿No tienes cuenta?'), findsNothing);

      // Conserva switch odontólogo
      expect(find.byKey(const Key('p001_dentist_login_switch')), findsOneWidget);
    });

    testWidgets('2. P-002: Botón Ingresar, Escanear QR y sin registro sin código', (tester) async {
      setScreenSize(tester);
      final repo = MockPatientRepo();
      await tester.pumpWidget(wrapWidget(
        P002ClinicCodeScreen(repository: repo),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Código de la clínica'), findsOneWidget);
      expect(find.byKey(const Key('p002_code_input')), findsOneWidget);

      // Botón principal "Ingresar"
      expect(find.text('Ingresar'), findsOneWidget);
      final btn = tester.widget<ElevatedButton>(find.byKey(const Key('p002_validate_button')));
      expect(btn.enabled, isFalse);

      // Botón secundario "Escanear QR"
      expect(find.text('Escanear QR'), findsOneWidget);
      expect(find.byKey(const Key('p002_scan_qr_button')), findsOneWidget);

      // NO debe existir "Registrarse sin clínica" ni "Continuar registro sin código"
      expect(find.text('Registrarse sin clínica'), findsNothing);
      expect(find.text('¿No tienes código? '), findsNothing);
      expect(find.text('Continuar registro sin código'), findsNothing);
    });

    testWidgets('3. P-057 Pre-Registro: Muestra Clínica verificada, Crear Cuenta y Volver', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(wrapWidget(
        const P057LinkingSuccessScreen(
          clinicId: 'clinic-test-123',
          clinicName: 'Clínica Odontológica San Marcos',
          clinicCity: 'Huánuco, Perú',
          invitationCode: 'CLNICASM-01',
          codeType: 'SHARED',
          isPreRegistration: true,
        ),
      ));
      await tester.pumpAndSettle();

      // Título y estado previo
      expect(find.text('Clínica verificada'), findsOneWidget);
      expect(find.text('Hemos identificado tu clínica. Crea tu cuenta para completar la vinculación.'), findsOneWidget);
      expect(find.text('Clínica Odontológica San Marcos'), findsOneWidget);
      expect(find.text('Pendiente de vinculación'), findsOneWidget);
      expect(find.text('Se habilitará al finalizar el registro'), findsOneWidget);
      expect(find.text('CLNICASM-01'), findsOneWidget);

      // Botones antes del registro
      expect(find.text('Crear Cuenta'), findsOneWidget);
      expect(find.byKey(const Key('p057_create_account_button')), findsOneWidget);
      expect(find.text('Volver'), findsOneWidget);
      expect(find.byKey(const Key('p057_back_button')), findsOneWidget);

      // NO debe tener botones posteriores
      expect(find.text('Ir a mi inicio'), findsNothing);
    });

    testWidgets('4. P-057 Post-Registro: Muestra Vinculación completada e Ir a mi inicio', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(wrapWidget(
        const P057LinkingSuccessScreen(
          clinicId: 'clinic-test-123',
          clinicName: 'Clínica Odontológica San Marcos',
          invitationCode: 'CLNICASM-01',
          codeType: 'SHARED',
          isPreRegistration: false,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('¡Vinculación completada!'), findsOneWidget);
      expect(find.text('Tu cuenta está asociada a la clínica.'), findsOneWidget);
      expect(find.text('Vinculado exitosamente'), findsOneWidget);
      expect(find.text('Ir a mi inicio'), findsOneWidget);
      expect(find.byKey(const Key('p057_home_button')), findsOneWidget);
      expect(find.byKey(const Key('p057_start_evaluation_button')), findsOneWidget);

      // NO debe tener botones de pre-registro
      expect(find.text('Crear Cuenta'), findsNothing);
      expect(find.text('Volver'), findsNothing);
    });

    testWidgets('5. P-084: Campos Nombre y Apellido separados, sin código visible y con Ya tengo cuenta', (tester) async {
      setScreenSize(tester);
      await tester.pumpWidget(wrapWidget(
        const P084PatientRegisterScreen(
          clinicName: 'Clínica Odontológica San Marcos',
          clinicId: 'clinic-test-123',
          invitationCode: 'CLNICASM-01',
        ),
      ));
      await tester.pumpAndSettle();

      // Título y clínica identificada debajo del título
      expect(find.text('Crear mi cuenta'), findsOneWidget);
      expect(find.textContaining('Vinculando con Clínica Odontológica San Marcos'), findsOneWidget);

      // Campos Nombre y Apellido independientes y obligatorios
      expect(find.text('Nombre'), findsOneWidget);
      expect(find.byKey(const Key('p084_first_name_input')), findsOneWidget);
      expect(find.text('Apellido'), findsOneWidget);
      expect(find.byKey(const Key('p084_last_name_input')), findsOneWidget);

      // Demás campos obligatorios
      expect(find.text('Correo'), findsOneWidget);
      expect(find.text('Teléfono'), findsOneWidget);
      expect(find.text('Contraseña'), findsOneWidget);

      // NO debe tener campo de código visible
      expect(find.text('Código de Clínica o Invitación (Opcional)'), findsNothing);

      // Botones
      expect(find.widgetWithText(ElevatedButton, 'Crear cuenta'), findsOneWidget);
      expect(find.text('Ya tengo cuenta'), findsOneWidget);
    });

    testWidgets('6. O-001 (Pantalla Raíz Android): Entrada unificada sin modal y navegación a P-002', (tester) async {
      setScreenSize(tester);
      final testRouter = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const O001LoginScreen(),
          ),
          GoRoute(
            path: '/patient/clinic-code',
            builder: (context, state) => P002ClinicCodeScreen(repository: MockPatientRepo()),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            routerConfig: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pantalla de inicio real de la app
      expect(find.text('DentiScan'), findsOneWidget);
      expect(find.text('Log In'), findsOneWidget);
      expect(find.text('Registrarse como Odontólogo'), findsOneWidget);
      expect(find.text('Paciente Invitado / Código'), findsOneWidget);

      // NO debe tener el acceso adicional de registro directo
      expect(find.text('¿Eres nuevo paciente? Regístrate aquí'), findsNothing);

      // Tocar "Paciente Invitado / Código"
      await tester.ensureVisible(find.text('Paciente Invitado / Código'));
      await tester.tap(find.text('Paciente Invitado / Código'));
      await tester.pumpAndSettle();

      // Verifica que abre P-002 como pantalla completa y NO como BottomSheet
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(P002ClinicCodeScreen), findsOneWidget);
      expect(find.text('Código de la clínica'), findsOneWidget);
      expect(find.text('Ingresar'), findsOneWidget);
      expect(find.text('Escanear QR'), findsOneWidget);
    });
  });
}
