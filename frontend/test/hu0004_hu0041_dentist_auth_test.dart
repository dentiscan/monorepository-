import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/auth/presentation/screens/o001_login_screen.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';

class MockAuthRepository extends AuthRepository {
  bool loginCalled = false;
  bool logoutCalled = false;
  String? lastEmail;
  String? lastPassword;
  bool shouldFailWithConnectionError = false;
  bool shouldFailWithBadCredentials = false;
  String mockRole = 'DENTIST';

  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    loginCalled = true;
    lastEmail = email;
    lastPassword = password;

    if (shouldFailWithConnectionError) {
      throw DioException(
        requestOptions: RequestOptions(path: '/api/v1/auth/login'),
        type: DioExceptionType.connectionError,
        error: 'Connection refused / network down',
      );
    }

    if (shouldFailWithBadCredentials) {
      throw DioException(
        requestOptions: RequestOptions(path: '/api/v1/auth/login'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/auth/login'),
          statusCode: 401,
          data: {'detail': 'Credenciales inválidas o incorrectas. Intentos fallidos: 1/3.'},
        ),
      );
    }

    return {
      'access_token': 'mock.jwt.token',
      'refresh_token': 'mock.refresh.token',
      'dashboard_access_allowed': true,
      'user': {
        'id': 'd0000000-0000-0000-0000-000000000001',
        'email': email,
        'role': mockRole,
      },
      'professional': {
        'first_name': 'Carlos',
        'last_name': 'Mendoza',
        'cop_number': '75432',
      },
      'clinic': {
        'name': 'Clínica San Carlos',
      },
    };
  }

  @override
  Future<Map<String, dynamic>> getCurrentUser() async {
    return {
      'user': {
        'id': 'd0000000-0000-0000-0000-000000000001',
        'email': 'dr.carlos@dentiscan.pe',
        'role': mockRole,
      },
      'professional': {
        'first_name': 'Carlos',
        'last_name': 'Mendoza',
        'cop_number': '75432',
      },
      'clinic': {
        'name': 'Clínica San Carlos',
      },
    };
  }

  @override
  Future<void> logout() async {
    logoutCalled = true;
  }
}

void main() {
  group('HU0004 & HU0041 — Dentist Authentication & Secure Logout Tests', () {
    late MockAuthRepository mockRepo;

    setUp(() {
      mockRepo = MockAuthRepository();
    });

    testWidgets('HU0004 CA1 & CA2: O-001 Login screen renders and logs in dentist',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: O001LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check key UI components of O-001
      expect(find.text('DentiScan'), findsOneWidget);
      expect(find.text('Portal de Gestión DentiScan'), findsOneWidget);
      expect(find.text('DENTIST EMAIL'), findsOneWidget);
      expect(find.text('PASSWORD'), findsOneWidget);
      expect(find.text('Remember Me'), findsOneWidget);
      expect(find.text('Log In'), findsOneWidget);
      expect(find.text('Registrarse como Odontólogo'), findsOneWidget);

      // Enter dentist credentials
      await tester.enterText(
          find.byType(TextField).first, 'dr.carlos@dentiscan.pe');
      await tester.enterText(
          find.byType(TextField).last, 'TestPassword2026!');
      await tester.pump();

      // Tap Log In
      await tester.tap(find.text('Log In'));
      await tester.pump();

      expect(mockRepo.loginCalled, isTrue);
      expect(mockRepo.lastEmail, 'dr.carlos@dentiscan.pe');
    });

    testWidgets('HU0004 CA3: Network error shows controlled connection error message',
        (tester) async {
      mockRepo.shouldFailWithConnectionError = true;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: O001LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byType(TextField).first, 'dr.carlos@dentiscan.pe');
      await tester.enterText(
          find.byType(TextField).last, 'TestPassword2026!');
      await tester.pump();

      await tester.tap(find.text('Log In'));
      await tester.pumpAndSettle();

      // Verify connection error message is displayed (both in banner and snackbar)
      expect(
        find.text('Error de conexión. Verifique su acceso a internet.'),
        findsWidgets,
      );
    });

    test('HU0004 CA4: Session restoration via restoreSession() preserves authenticated state',
        () async {
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      final restored = await controller.restoreSession();

      expect(restored, isTrue);
      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.userRole, 'DENTIST');
      expect(state.dashboardAccessAllowed, isTrue);
    });

    testWidgets('HU0041 CA1 & CA2: Logout button in O-005 clears session and triggers repository logout',
        (tester) async {
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      // Set initial authenticated state
      await container
          .read(authControllerProvider.notifier)
          .login('dr.carlos@dentiscan.pe', 'TestPassword2026!');

      expect(container.read(authControllerProvider).isAuthenticated, isTrue);

      final router = GoRouter(
        initialLocation: '/dashboard',
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const Scaffold(body: Text('Login View')),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const O005ClinicDashboardScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find logout button in dashboard header
      final logoutButton = find.byTooltip('Cerrar Sesión');
      expect(logoutButton, findsOneWidget);

      await tester.tap(logoutButton);
      await tester.pumpAndSettle();

      // Verify repo was called and controller state reset
      expect(mockRepo.logoutCalled, isTrue);
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
      expect(container.read(authControllerProvider).userData, isNull);
      expect(find.text('Login View'), findsOneWidget);
    });

    test('HU0041 CA4: handleSessionExpired resets state and sets notification message', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      controller.handleSessionExpired();

      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isFalse);
      expect(
        state.errorMessage,
        'Su sesión ha expirado. Por favor, inicie sesión nuevamente.',
      );
    });
  });
}
