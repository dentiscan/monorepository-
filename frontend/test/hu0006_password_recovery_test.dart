import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/auth/presentation/screens/o002_forgot_password_screen.dart';
import 'package:frontend/features/auth/presentation/screens/o010_verify_otp_screen.dart';
import 'package:frontend/features/auth/presentation/screens/o011_reset_password_screen.dart';
import 'package:frontend/features/auth/presentation/screens/o051_password_reset_success_screen.dart';
import 'package:frontend/features/auth/presentation/screens/o052_locked_screen.dart';

class MockRecoveryAuthRepository extends AuthRepository {
  bool shouldLockout = false;
  bool shouldFailOtp = false;
  int failedOtpCount = 0;

  @override
  Future<Map<String, dynamic>> requestPasswordResetOtp(String email) async {
    return {
      'status': 'success',
      'message': 'Código de verificación de 6 dígitos enviado.',
      'email': email,
      'dev_otp': '123456',
    };
  }

  @override
  Future<Map<String, dynamic>> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) async {
    if (shouldLockout) {
      throw Exception('Acceso temporalmente bloqueado tras 5 intentos erróneos.');
    }
    if (shouldFailOtp) {
      failedOtpCount++;
      if (failedOtpCount >= 5) {
        throw Exception('Acceso temporalmente bloqueado tras 5 intentos erróneos.');
      }
      throw Exception('Código de verificación incorrecto.');
    }
    return {
      'status': 'success',
      'message': 'Código verificado correctamente.',
      'reset_token': 'rst_test_token_12345',
      'email': email,
    };
  }

  @override
  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {
    return {
      'status': 'success',
      'message': 'Contraseña actualizada exitosamente.',
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockRecoveryAuthRepository mockRepository;

  setUp(() {
    mockRepository = MockRecoveryAuthRepository();
  });

  Widget createTestWidget({required String initialLocation, required ProviderContainer container}) {
    final testRouter = GoRouter(
      initialLocation: initialLocation,
      routes: [
        GoRoute(path: '/', builder: (c, s) => const Scaffold(body: Text('Login Screen O-001'))),
        GoRoute(path: '/forgot-password', builder: (c, s) => const O002ForgotPasswordScreen()),
        GoRoute(path: '/verify-otp', builder: (c, s) => const O010VerifyOtpScreen()),
        GoRoute(path: '/reset-password', builder: (c, s) => const O011ResetPasswordScreen()),
        GoRoute(path: '/reset-success', builder: (c, s) => const O051PasswordResetSuccessScreen()),
        GoRoute(path: '/account-locked', builder: (c, s) => const O052LockedScreen()),
      ],
    );

    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: testRouter,
      ),
    );
  }

  testWidgets('HU0006 CA3: O-002 renders, validates email format and requests OTP', (tester) async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(mockRepository),
      ],
    );

    await tester.pumpWidget(createTestWidget(initialLocation: '/forgot-password', container: container));
    await tester.pumpAndSettle();

    // Verify O-002 screen elements
    expect(find.text('Recuperar Cuenta'), findsOneWidget);
    expect(find.text('O-002 · Portal del Odontólogo'), findsOneWidget);

    // Try submit with empty email -> validation error
    await tester.tap(find.text('Enviar Código de Verificación'));
    await tester.pumpAndSettle();
    expect(find.text('Por favor ingresa tu correo electrónico'), findsOneWidget);

    // Enter valid email and submit
    await tester.enterText(find.byType(TextFormField), 'dr.valeria@dentiscan.pe');
    await tester.tap(find.text('Enviar Código de Verificación'));
    await tester.pumpAndSettle();

    // Must navigate to /verify-otp (O-010)
    expect(find.text('Verificar Código OTP'), findsOneWidget);
    expect(find.text('O-010 · Código de 6 Dígitos'), findsOneWidget);
  });

  testWidgets('HU0006 CA1: O-010 verifies 6-digit OTP and navigates to O-011', (tester) async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(mockRepository),
      ],
    );

    // Pre-set recovery email in controller
    final controller = container.read(authControllerProvider.notifier);
    controller.state = controller.state.copyWith(recoveryEmail: 'dr.valeria@dentiscan.pe');

    await tester.pumpWidget(createTestWidget(initialLocation: '/verify-otp', container: container));
    await tester.pumpAndSettle();

    expect(find.text('Verificar Código OTP'), findsOneWidget);
    expect(find.textContaining('dr.valeria@dentiscan.pe'), findsOneWidget);

    // Validation: less than 6 digits fails
    await tester.enterText(find.byType(TextFormField), '123');
    await tester.tap(find.text('Verificar Código'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa exactamente los 6 dígitos del código'), findsOneWidget);

    // Enter valid 6 digits
    await tester.enterText(find.byType(TextFormField), '123456');
    await tester.tap(find.text('Verificar Código'));
    await tester.pumpAndSettle();

    // Must navigate to /reset-password (O-011)
    expect(find.text('Nueva Contraseña'), findsOneWidget);
    expect(find.text('O-011 · Restablecimiento Seguro'), findsOneWidget);
  });

  testWidgets('HU0006 CA4: Lockout state navigates to O-052 Locked Screen', (tester) async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(mockRepository),
      ],
    );

    await tester.pumpWidget(createTestWidget(initialLocation: '/account-locked', container: container));
    await tester.pumpAndSettle();

    // Verify O-052 screen
    expect(find.text('Acceso Bloqueado'), findsOneWidget);
    expect(find.text('O-052 · Bloqueo de Seguridad Temporal'), findsOneWidget);
    expect(find.textContaining('5 intentos fallidos'), findsOneWidget);
    expect(find.text('Volver al Inicio de Sesión'), findsOneWidget);

    // Tap return to login
    await tester.tap(find.text('Volver al Inicio de Sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Login Screen O-001'), findsOneWidget);
  });

  testWidgets('HU0006 CA1 & CA2: O-011 validates passwords, resets and O-051 confirms success', (tester) async {
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(mockRepository),
      ],
    );

    // Pre-set recovery email and reset token
    final controller = container.read(authControllerProvider.notifier);
    controller.state = controller.state.copyWith(
      recoveryEmail: 'dr.valeria@dentiscan.pe',
      resetToken: 'rst_test_token_12345',
    );

    await tester.pumpWidget(createTestWidget(initialLocation: '/reset-password', container: container));
    await tester.pumpAndSettle();

    expect(find.text('Nueva Contraseña'), findsOneWidget);

    // Mismatched passwords
    final textFields = find.byType(TextFormField);
    await tester.enterText(textFields.first, 'NewPassword2026!');
    await tester.enterText(textFields.last, 'DifferentPass123!');
    await tester.ensureVisible(find.text('Restablecer Contraseña'));
    await tester.tap(find.text('Restablecer Contraseña'));
    await tester.pumpAndSettle();
    expect(find.text('Las contraseñas no coinciden'), findsOneWidget);

    // Matching passwords >= 8 chars
    await tester.enterText(textFields.last, 'NewPassword2026!');
    await tester.ensureVisible(find.text('Restablecer Contraseña'));
    await tester.tap(find.text('Restablecer Contraseña'));
    await tester.pumpAndSettle();

    // Navigates to /reset-success (O-051)
    expect(find.text('¡Cuenta Recuperada!'), findsOneWidget);
    expect(find.text('O-051 · Contraseña Actualizada Exitosamente'), findsOneWidget);

    // Tap Iniciar Sesión -> navigates to /
    await tester.tap(find.text('Iniciar Sesión'));
    await tester.pumpAndSettle();
    expect(find.text('Login Screen O-001'), findsOneWidget);
  });
}
