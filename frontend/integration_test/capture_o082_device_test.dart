import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/presentation/o082_membership_expired_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o084_subscription_plans_screen.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';

class FakeAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
        isAuthenticated: true,
        userData: {
          'user': {'email': 'dr.controlled.qa@dentiscan.pe', 'role': 'DENTIST'},
          'dentist': {'first_name': 'Dr. Carlos', 'last_name': 'Valdivia QA', 'cop_number': '988771'},
          'clinic': {'name': 'Clínica Dental Valdivia & Asociados', 'id': 'c-001'},
        },
      );

  @override
  Future<void> fetchProfile() async {}
}

Widget buildDeviceExpiredApp({
  required Map<String, dynamic> initialData,
  bool isDark = true,
  MembershipExpiredReason? forcedReason,
}) {
  final router = GoRouter(
    initialLocation: '/subscription/expired',
    routes: [
      GoRoute(
        path: '/subscription/expired',
        builder: (context, state) => O082MembershipExpiredScreen(
          initialData: initialData,
          forcedReason: forcedReason,
        ),
      ),
      GoRoute(
        path: '/settings/subscription/plans',
        builder: (context, state) => const O084SubscriptionPlansScreen(),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) => Scaffold(
          appBar: AppBar(
            title: const Text('Dashboard Clínico'),
            backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
          ),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.history_edu_rounded, size: 64, color: Color(0xFFD97706)),
                const SizedBox(height: 16),
                Text(
                  'Consulta Histórica (Modo Solo Lectura)',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'fromExpiredScreen = ${O005ClinicDashboardScreen.fromExpiredScreen}',
                  style: const TextStyle(fontSize: 14, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(FakeAuthController.new),
    ],
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Roboto',
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0288D1),
          brightness: Brightness.light,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Roboto',
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.figmaDarkBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0288D1),
          brightness: Brightness.dark,
        ),
      ),
      routerConfig: router,
    ),
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SubscriptionRepository.resetMocks();
    SubscriptionRepository.isDemoMode = true;
    O005ClinicDashboardScreen.fromExpiredScreen = false;
  });

  testWidgets('STAGE_1_TRIAL_EXPIRED_DARK', (tester) async {
    print('>>> START_STAGE_1');
    await tester.pumpWidget(
      buildDeviceExpiredApp(
        initialData: {
          'is_trial': true,
          'status': 'TRIAL',
          'is_read_only': true,
          'is_active': false,
          'clinic_name': 'Clínica Dental Valdivia & Asociados',
        },
        isDark: true,
      ),
    );
    await tester.pumpAndSettle();
    await Future.delayed(const Duration(seconds: 4));
    print('>>> END_STAGE_1');
  });

  testWidgets('STAGE_2_TRIAL_EXPIRED_LIGHT', (tester) async {
    print('>>> START_STAGE_2');
    await tester.pumpWidget(
      buildDeviceExpiredApp(
        initialData: {
          'is_trial': true,
          'status': 'TRIAL',
          'is_read_only': true,
          'is_active': false,
          'clinic_name': 'Clínica Dental Valdivia & Asociados',
        },
        isDark: false,
      ),
    );
    await tester.pumpAndSettle();
    await Future.delayed(const Duration(seconds: 4));
    print('>>> END_STAGE_2');
  });

  testWidgets('STAGE_3_SUBSCRIPTION_EXPIRED_DARK', (tester) async {
    print('>>> START_STAGE_3');
    await tester.pumpWidget(
      buildDeviceExpiredApp(
        initialData: {
          'is_trial': false,
          'status': 'EXPIRED',
          'is_cancelled': false,
          'is_read_only': true,
          'is_active': false,
          'clinic_name': 'Clínica Dental Valdivia & Asociados',
        },
        isDark: true,
      ),
    );
    await tester.pumpAndSettle();
    await Future.delayed(const Duration(seconds: 4));
    print('>>> END_STAGE_3');
  });

  testWidgets('STAGE_4_SUBSCRIPTION_CANCELLED_DARK', (tester) async {
    print('>>> START_STAGE_4');
    await tester.pumpWidget(
      buildDeviceExpiredApp(
        initialData: {
          'is_trial': false,
          'status': 'CANCELLED',
          'is_cancelled': true,
          'is_read_only': true,
          'is_active': false,
          'clinic_name': 'Clínica Dental Valdivia & Asociados',
        },
        isDark: true,
      ),
    );
    await tester.pumpAndSettle();
    await Future.delayed(const Duration(seconds: 4));
    print('>>> END_STAGE_4');
  });

  testWidgets('STAGE_5_RENEW_NAVIGATES_TO_O084', (tester) async {
    print('>>> START_STAGE_5');
    await tester.pumpWidget(
      buildDeviceExpiredApp(
        initialData: {
          'is_trial': true,
          'status': 'TRIAL',
          'is_read_only': true,
          'is_active': false,
          'clinic_name': 'Clínica Dental Valdivia & Asociados',
        },
        isDark: true,
      ),
    );
    await tester.pumpAndSettle();

    final renewBtn = find.text('Renovar membresía');
    await tester.ensureVisible(renewBtn);
    await tester.pumpAndSettle();
    await tester.tap(renewBtn);
    await tester.pumpAndSettle();
    await Future.delayed(const Duration(seconds: 4));
    print('>>> END_STAGE_5');
  });

  testWidgets('STAGE_6_CONSULT_HISTORY_NAVIGATES_TO_DASHBOARD', (tester) async {
    print('>>> START_STAGE_6');
    await tester.pumpWidget(
      buildDeviceExpiredApp(
        initialData: {
          'is_trial': true,
          'status': 'TRIAL',
          'is_read_only': true,
          'is_active': false,
          'clinic_name': 'Clínica Dental Valdivia & Asociados',
        },
        isDark: true,
      ),
    );
    await tester.pumpAndSettle();

    final consultBtn = find.text('Consultar historial clínico');
    await tester.ensureVisible(consultBtn);
    await tester.pumpAndSettle();
    await tester.tap(consultBtn);
    await tester.pumpAndSettle();
    await Future.delayed(const Duration(seconds: 4));
    print('>>> END_STAGE_6');
  });
}
