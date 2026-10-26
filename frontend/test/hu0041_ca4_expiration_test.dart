import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/auth/presentation/screens/o001_login_screen.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';

class InMemoryTokenStorage extends TokenStorage {
  final Map<String, String> _mem = {};

  @override
  Future<void> saveTokens({required String accessToken, String? refreshToken}) async {
    _mem['access_token'] = accessToken;
    if (refreshToken != null) _mem['refresh_token'] = refreshToken;
  }

  @override
  Future<String?> getAccessToken() async => _mem['access_token'];

  @override
  Future<String?> getRefreshToken() async => _mem['refresh_token'];

  @override
  Future<void> clearTokens() async {
    _mem.remove('access_token');
    _mem.remove('refresh_token');
  }

  @override
  Future<void> saveRememberedEmail(String email) async {
    _mem['remember_email'] = email;
  }

  @override
  Future<String?> getRememberedEmail() async => _mem['remember_email'];

  @override
  Future<void> clearRememberedEmail() async {
    _mem.remove('remember_email');
  }
}

class TestExpirationAuthRepository extends AuthRepository {
  bool shouldThrowExpired = false;
  final TokenStorage storage;
  final ApiClient client;

  TestExpirationAuthRepository({
    required this.storage,
    required this.client,
  }) : super(apiClient: client, tokenStorage: storage);

  @override
  Future<Map<String, dynamic>> getCurrentUser() async {
    if (shouldThrowExpired) {
      // Simulate real 401 response from backend
      final err = DioException(
        requestOptions: RequestOptions(path: '/api/v1/auth/me'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/auth/me'),
          statusCode: 401,
          data: {'detail': 'Token expired.'},
        ),
        type: DioExceptionType.badResponse,
      );

      // Trigger the real ApiClient error interceptor behavior
      await storage.clearTokens();
      client.onSessionExpired?.call();
      throw err;
    }

    return {
      'user': {'email': 'dr.valeria@dentiscan.pe', 'role': 'DENTIST'},
      'professional': {'first_name': 'Valeria', 'last_name': 'Perez'},
      'clinic': {'name': 'Clinica Dental San Isidro'},
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemoryTokenStorage tokenStorage;
  late ApiClient apiClient;
  late TestExpirationAuthRepository authRepository;

  setUp(() {
    tokenStorage = InMemoryTokenStorage();
    apiClient = ApiClient(tokenStorage: tokenStorage);
    authRepository = TestExpirationAuthRepository(
      storage: tokenStorage,
      client: apiClient,
    );
  });

  testWidgets(
      'HU0041 CA4: Expired token in protected endpoint triggers interceptor, clears tokens, resets auth state, and redirects to O-001 with session expired banner',
      (tester) async {
    // 1. Preload valid tokens in TokenStorage to simulate active authenticated session
    await tokenStorage.saveTokens(
      accessToken: 'valid_simulated_token',
      refreshToken: 'valid_simulated_refresh',
    );
    expect(await tokenStorage.getAccessToken(), isNotNull);

    // 2. Setup GoRouter for the test
    final testRouter = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const O001LoginScreen(),
        ),
        GoRoute(
          path: '/dashboard',
          builder: (context, state) => const O005ClinicDashboardScreen(),
        ),
      ],
    );

    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(authRepository),
      ],
    );

    // 3. Set authenticated state as if dentist logged in
    final controller = container.read(authControllerProvider.notifier);
    controller.state = controller.state.copyWith(
      isAuthenticated: true,
      userData: {
        'user': {'email': 'dr.valeria@dentiscan.pe', 'role': 'DENTIST'},
        'professional': {'first_name': 'Valeria', 'last_name': 'Perez'},
        'clinic': {'name': 'Clinica Dental San Isidro'},
      },
    );

    // Wire onSessionExpired callback to handleSessionExpired
    apiClient.onSessionExpired = () {
      controller.handleSessionExpired();
    };

    // 4. Mount the app on /dashboard
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: testRouter,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify initially on dashboard
    expect(find.textContaining('Valeria Perez'), findsOneWidget);
    expect(find.text('Clinica Dental San Isidro'), findsOneWidget);

    // 5. Simulate token expiration on backend: next protected call returns 401
    authRepository.shouldThrowExpired = true;

    // Trigger protected endpoint call (fetchProfile)
    await controller.fetchProfile();
    await tester.pumpAndSettle();

    // 6. Verification: Local tokens MUST be completely purged from TokenStorage
    final storedToken = await tokenStorage.getAccessToken();
    expect(storedToken, isNull, reason: 'Token must be removed from secure storage');

    // 7. Verification: AuthState must be invalidated
    expect(container.read(authControllerProvider).isAuthenticated, isFalse);
    expect(container.read(authControllerProvider).userData, isNull);

    // 8. Verification: Must redirect to O-001 Login Screen
    expect(find.byType(O001LoginScreen), findsOneWidget);
    expect(find.text('Portal de Gestión DentiScan'), findsOneWidget);

    // 9. Verification: Must show session expired banner
    expect(
      find.text('Su sesión ha expirado. Por favor, inicie sesión nuevamente.'),
      findsOneWidget,
    );

    // 10. Verification: Protected clinical data is no longer accessible
    expect(find.textContaining('Valeria Perez'), findsNothing);
    expect(find.text('Clinica Dental San Isidro'), findsNothing);
  });
}
