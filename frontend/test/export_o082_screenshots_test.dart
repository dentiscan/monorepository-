import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

Widget wrapWithRepaintBoundary({
  required Widget child,
  required GlobalKey key,
  bool isDark = true,
}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(FakeAuthController.new),
    ],
    child: MaterialApp(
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
      home: RepaintBoundary(
        key: key,
        child: child,
      ),
    ),
  );
}

Future<void> saveBoundaryToImage(
  WidgetTester tester,
  GlobalKey key,
  String filename,
) async {
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2.5);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  final bytes = byteData!.buffer.asUint8List();

  final docPath = '../docs/screenshots/$filename';
  final artPath = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d/$filename';

  File(docPath).writeAsBytesSync(bytes);
  File(artPath).writeAsBytesSync(bytes);
  print('SAVED: $filename (${bytes.length} bytes)');
}

void main() {
  group('Export O-082 High-Resolution Visual Evidence', () {
    setUp(() {
      SubscriptionRepository.resetMocks();
      O005ClinicDashboardScreen.fromExpiredScreen = false;
    });

    testWidgets('Export 01_o082_trial_expired_dark', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.resetPhysicalSize);

      final key = GlobalKey();
      await tester.pumpWidget(
        wrapWithRepaintBoundary(
          key: key,
          isDark: true,
          child: const O082MembershipExpiredScreen(
            initialData: {
              'is_trial': true,
              'status': 'TRIAL',
              'is_read_only': true,
              'is_active': false,
              'clinic_name': 'Clínica Dental Valdivia & Asociados',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveBoundaryToImage(tester, key, '01_o082_trial_expired_dark.png');
    });

    testWidgets('Export 02_o082_trial_expired_light', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.resetPhysicalSize);

      final key = GlobalKey();
      await tester.pumpWidget(
        wrapWithRepaintBoundary(
          key: key,
          isDark: false,
          child: const O082MembershipExpiredScreen(
            initialData: {
              'is_trial': true,
              'status': 'TRIAL',
              'is_read_only': true,
              'is_active': false,
              'clinic_name': 'Clínica Dental Valdivia & Asociados',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveBoundaryToImage(tester, key, '02_o082_trial_expired_light.png');
    });

    testWidgets('Export 03_o082_subscription_expired_dark', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.resetPhysicalSize);

      final key = GlobalKey();
      await tester.pumpWidget(
        wrapWithRepaintBoundary(
          key: key,
          isDark: true,
          child: const O082MembershipExpiredScreen(
            initialData: {
              'is_trial': false,
              'status': 'EXPIRED',
              'is_cancelled': false,
              'is_read_only': true,
              'is_active': false,
              'clinic_name': 'Clínica Dental Valdivia & Asociados',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveBoundaryToImage(tester, key, '03_o082_subscription_expired_dark.png');
    });

    testWidgets('Export 04_o082_subscription_cancelled_dark', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.resetPhysicalSize);

      final key = GlobalKey();
      await tester.pumpWidget(
        wrapWithRepaintBoundary(
          key: key,
          isDark: true,
          child: const O082MembershipExpiredScreen(
            initialData: {
              'is_trial': false,
              'status': 'CANCELLED',
              'is_cancelled': true,
              'is_read_only': true,
              'is_active': false,
              'clinic_name': 'Clínica Dental Valdivia & Asociados',
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveBoundaryToImage(tester, key, '04_o082_subscription_cancelled_dark.png');
    });

    testWidgets('Export 05_o084_renew_from_o082', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.resetPhysicalSize);

      final key = GlobalKey();
      await tester.pumpWidget(
        wrapWithRepaintBoundary(
          key: key,
          isDark: true,
          child: const O084SubscriptionPlansScreen(),
        ),
      );
      await tester.pumpAndSettle();
      await saveBoundaryToImage(tester, key, '05_o084_renew_from_o082.png');
    });
  });
}
