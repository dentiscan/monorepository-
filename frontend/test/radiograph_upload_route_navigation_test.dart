import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/guards/membership_guard.dart';
import 'package:frontend/core/router/app_router.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/data/dashboard_repository.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o031_radiographs_gallery_screen.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o053_radiograph_protection_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o056_incompatible_file_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o057_file_too_large_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o093_no_patient_dialog.dart';
import 'package:frontend/features/subscriptions/presentation/controllers/subscription_controller.dart';
import 'package:frontend/features/subscriptions/presentation/o082_membership_expired_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o084_subscription_plans_screen.dart';
import 'package:go_router/go_router.dart';

class _TestAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
        isAuthenticated: true,
        userData: {
          'user': {
            'id': 'dentist-test-001',
            'email': 'dentist.test@example.com',
            'role': 'DENTIST',
          },
          'dentist': {
            'id': 'prof-test-001',
            'first_name': 'Dra. Valeria',
            'last_name': 'Mendoza',
            'cop_number': '554433',
            'clinic_name': 'Clínica Test Odontológica',
          },
          'patient': {
            'clinic_name': 'Clínica Test Odontológica',
            'clinic_id': 'clinic-test-001',
          },
        },
      );

  @override
  Future<void> fetchProfile() async {}
}

class _TestSubscriptionNotifier extends SubscriptionNotifier {
  final Map<String, dynamic> _initialData;

  _TestSubscriptionNotifier(this._initialData);

  @override
  SubscriptionState build() => SubscriptionState(
        isLoading: false,
        data: Map<String, dynamic>.from(_initialData),
        lastFetched: DateTime.now(),
      );

  @override
  Future<void> fetchStatus({bool force = false, String? userId}) async {}
}

class _TestDashboardRepository extends DashboardRepository {
  @override
  Future<Map<String, dynamic>> getClinicDashboard({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
    Set<String>? planStates,
    String? timeRange,
  }) async {
    return {
      'metrics': {
        'total_patients': 2,
        'pending_reviews': 1,
        'active_treatments': 1,
        'high_priority_cases': 0,
      },
      'cases': [
        {
          'id': 'patient-xray-001',
          'full_name': 'Lucía Rojas Saldaña',
          'priority': 'NORMAL',
          'priority_label': 'Prioridad Baja',
          'risk_level': 'BAJO',
          'risk_label': 'Riesgo Bajo',
          'clinical_stage': 'XRAY_PENDING',
          'clinical_stage_label': 'Subir Radiografía',
          'treatment_status': 'EN_EVALUACION',
          'treatment_status_label': 'Subir Radiografía',
          'payment_status': 'AL_DIA',
          'payment_status_label': 'Al Día',
          'is_manual_priority': false,
          'code': '#XR1001',
          'time_label': 'Hoy, 10:00 AM',
        },
      ],
    };
  }
}

class _TestPatientsRepository extends PatientsRepository {
  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    return [
      {
        'id': 'patient-dir-001',
        'first_name': 'Carlos',
        'last_name': 'Navarro',
        'dni': '44556677',
        'priority': 'NORMAL',
      },
    ];
  }
}

class _TestRadiographRepository extends RadiographRepository {
  bool analyzeAsyncCalled = false;

  @override
  Future<List<dynamic>> getPatientRadiographs(
    String patientId, {
    int? year,
  }) async {
    return [
      {
        'id': 'rad-hist-001',
        'patient_id': patientId,
        'original_filename': 'panoramica_historica_2026.jpg',
        'anonymized_filename': 'anon_hist_001.png',
        'file_format': 'JPEG',
        'created_at': '2026-05-10T10:00:00Z',
        'ai_status': 'COMPLETED',
      },
    ];
  }

  @override
  Future<Map<String, dynamic>> getRadiographPreview({
    required String filename,
    required List<int> fileBytes,
  }) async {
    return {
      'status': 'success',
      'detected_format': 'JPEG',
      'filename': filename,
      'size_bytes': fileBytes.length,
      'dimensions': [640, 480],
      'preview_base64': null,
    };
  }

  @override
  Future<Map<String, dynamic>> uploadRadiograph({
    required String patientId,
    required String filename,
    required List<int> fileBytes,
    String? notes,
  }) async {
    return {
      'id': 'rad-new-001',
      'patient_id': patientId,
      'anonymized_filename': 'anon_new_001.png',
      'is_anonymized': true,
    };
  }

  @override
  Future<Map<String, dynamic>> analyzeRadiographAsync(
    String radiographId, {
    bool forceNewRun = false,
    String? idempotencyKey,
  }) async {
    analyzeAsyncCalled = true;
    return {'status': 'PROCESSING', 'radiograph_id': radiographId};
  }
}

Map<String, dynamic> _activePaidSubscription() => {
      'status': 'ACTIVE',
      'is_active': true,
      'is_read_only': false,
      'is_trial': false,
      'days_remaining': 28,
      'plan': {'code': 'PRO_MONTHLY', 'name': 'Plan Profesional Mensual'},
    };

Map<String, dynamic> _activeTrialSubscription() => {
      'status': 'TRIAL',
      'is_active': true,
      'is_read_only': false,
      'is_trial': true,
      'days_remaining': 120,
      'plan': {'code': 'TRIAL', 'name': 'Prueba Gratuita'},
    };

Map<String, dynamic> _expiredSubscription() => {
      'status': 'EXPIRED',
      'is_active': false,
      'is_read_only': true,
      'is_trial': true,
      'days_remaining': 0,
      'plan': {'code': 'TRIAL', 'name': 'Prueba Gratuita'},
    };

Widget _buildRouterApp({required Map<String, dynamic> subscriptionData}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(_TestAuthController.new),
      dashboardRepositoryProvider.overrideWithValue(_TestDashboardRepository()),
      patientsRepositoryProvider.overrideWithValue(_TestPatientsRepository()),
      subscriptionControllerProvider
          .overrideWith(() => _TestSubscriptionNotifier(subscriptionData)),
    ],
    child: MaterialApp.router(
      routerConfig: appRouter,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final validJpgBytes = Uint8List.fromList([
    0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
    0x01, 0x01, 0x00, 0x48, 0x00, 0x48, 0x00, 0x00, 0xFF, 0xD9,
  ]);

  void configureScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  tearDown(() {
    O005ClinicDashboardScreen.fromExpiredScreen = false;
    appRouter.go('/login');
  });

  group('DentiScan — Ruta /radiographs/upload y Entradas de Carga O-005 / O-007', () {
    testWidgets('1. La ruta /radiographs/upload existe en appRouter y abre O030UploadRadiographScreen', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _activePaidSubscription()));
      appRouter.go('/radiographs/upload');
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsOneWidget);
      expect(find.text('O-007 · Subir Radiografía'), findsOneWidget);
      expect(find.textContaining('GoException'), findsNothing);
      expect(find.textContaining('Page Not Found'), findsNothing);
    });

    testWidgets('2. O-005 FAB + Subir Radiografía Panorámica abre O-007 con membresía activa', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _activePaidSubscription()));
      appRouter.go('/dashboard');
      await tester.pumpAndSettle();

      expect(find.byType(O005ClinicDashboardScreen), findsOneWidget);
      final uploadBtn = find.byKey(const Key('dashboard_upload_panoramic_btn'));
      expect(uploadBtn, findsOneWidget);

      await tester.tap(uploadBtn);
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsOneWidget);
      expect(find.text('O-007 · Subir Radiografía'), findsOneWidget);
      expect(find.textContaining('GoException'), findsNothing);
    });

    testWidgets('3. O-005 FAB + Subir Radiografía Panorámica permite abrir O-007 en período de prueba vigente', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _activeTrialSubscription()));
      appRouter.go('/dashboard');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dashboard_upload_panoramic_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsOneWidget);
      expect(find.text('O-007 · Subir Radiografía'), findsOneWidget);
    });

    testWidgets('4. O-005 caso XRAY_PENDING abre O030 con patientId y patientName preservados', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _activePaidSubscription()));
      appRouter.go('/dashboard');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Subir Radiografía'));
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsOneWidget);
      expect(find.text('Paciente Asociado (O-145)'), findsOneWidget);
      expect(find.text('Lucía Rojas Saldaña'), findsOneWidget);
      expect(find.text('Cambiar'), findsOneWidget);
    });

    testWidgets('5. O-007 desde /radiographs/upload sin patientId permite elegir/asociar paciente', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _activePaidSubscription()));
      appRouter.go('/radiographs/upload');
      await tester.pumpAndSettle();

      expect(find.text('Asociar Paciente (O-123)'), findsOneWidget);
      expect(find.text('Ningún paciente seleccionado'), findsOneWidget);
      expect(find.text('Elegir'), findsOneWidget);
    });

    testWidgets('6. /radiographs/upload preserva patientId y patientName cuando se pasan por parámetro o extra', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _activePaidSubscription()));
      appRouter.go(
        '/radiographs/upload',
        extra: const {
          'patient_id': 'patient-extra-009',
          'patient_name': 'Mateo Quispe Paredes',
        },
      );
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsOneWidget);
      expect(find.text('Paciente Asociado (O-145)'), findsOneWidget);
      expect(find.text('Mateo Quispe Paredes'), findsOneWidget);
    });

    testWidgets('7. /patients/:id/radiographs/new conserva el flujo existente con patientId y patientName', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _activePaidSubscription()));
      appRouter.go(
        '/patients/patient-gallery-077/radiographs/new',
        extra: const {'patient_name': 'Elena Vargas Tovar'},
      );
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsOneWidget);
      expect(find.text('Elena Vargas Tovar'), findsOneWidget);
    });

    testWidgets('8. Navegar atrás desde O-007 retorna correctamente al Dashboard O-005', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _activePaidSubscription()));
      appRouter.go('/dashboard');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dashboard_upload_panoramic_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(O030UploadRadiographScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('o030_back_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O005ClinicDashboardScreen), findsOneWidget);
      expect(find.byType(O030UploadRadiographScreen), findsNothing);
    });

    testWidgets('9. Con membresía vencida, pulsar + Subir Radiografía Panorámica bloquea y muestra aviso profesional', (tester) async {
      configureScreen(tester);
      O005ClinicDashboardScreen.fromExpiredScreen = true;
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _expiredSubscription()));
      appRouter.go('/dashboard');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('dashboard_upload_panoramic_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsNothing);
      expect(find.text('Tu período de prueba ha finalizado'), findsOneWidget);
      expect(find.text('Subir nueva radiografía y análisis de IA'), findsOneWidget);
      expect(find.text('Renovar membresía'), findsOneWidget);

      await tester.tap(find.text('Seguir consultando'));
      await tester.pumpAndSettle();
    });

    testWidgets('10. Con membresía vencida, pulsar caso XRAY_PENDING en O-005 bloquea y no abre O030', (tester) async {
      configureScreen(tester);
      O005ClinicDashboardScreen.fromExpiredScreen = true;
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _expiredSubscription()));
      appRouter.go('/dashboard');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Subir Radiografía'));
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsNothing);
      expect(find.text('Tu período de prueba ha finalizado'), findsOneWidget);

      await tester.tap(find.text('Seguir consultando'));
      await tester.pumpAndSettle();
    });

    testWidgets('11. Acceso directo por ruta /radiographs/upload con membresía vencida redirige a O-082 y permite ir a O-084', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _expiredSubscription()));
      appRouter.go('/radiographs/upload');
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsNothing);
      expect(find.byType(O082MembershipExpiredScreen), findsOneWidget);
      expect(find.text('Renovar membresía'), findsOneWidget);

      await tester.tap(find.text('Renovar membresía'));
      await tester.pumpAndSettle();
      expect(find.byType(O084SubscriptionPlansScreen), findsOneWidget);
    });

    testWidgets('12. Acceso directo por ruta /patients/:id/radiographs/new con membresía vencida redirige a O-082', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(_buildRouterApp(subscriptionData: _expiredSubscription()));
      appRouter.go('/patients/patient-blocked-01/radiographs/new');
      await tester.pumpAndSettle();

      expect(find.byType(O030UploadRadiographScreen), findsNothing);
      expect(find.byType(O082MembershipExpiredScreen), findsOneWidget);
    });

    testWidgets('13. Montaje directo de O030UploadRadiographScreen con membresía vencida bloquea UI mostrando O-082', (tester) async {
      configureScreen(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            subscriptionControllerProvider
                .overrideWith(() => _TestSubscriptionNotifier(_expiredSubscription())),
          ],
          child: MaterialApp(
            home: O030UploadRadiographScreen(
              patientId: 'patient-direct-01',
              patientName: 'Paciente Bloqueado',
              repository: _TestRadiographRepository(),
              patientsRepository: _TestPatientsRepository(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(O082MembershipExpiredScreen), findsOneWidget);
      expect(find.byKey(const Key('upload_and_analyze_ai_btn')), findsNothing);
      expect(find.text('O-007 · Subir Radiografía'), findsNothing);
    });

    testWidgets('14. Galería O-031 permite consultar historial en solo lectura y bloquea Subir Placa si está vencido', (tester) async {
      configureScreen(tester);
      final mockRadRepo = _TestRadiographRepository();
      String? pushedRoute;
      String? pushedPatientName;

      final testRouter = GoRouter(
        initialLocation: '/patients/p-hist-1/radiographs',
        routes: [
          GoRoute(
            path: '/patients/:id/radiographs',
            builder: (context, state) => O031RadiographsGalleryScreen(
              patientId: state.pathParameters['id'] ?? '',
              patientName: 'Paciente Histórico',
              repository: mockRadRepo,
            ),
          ),
          GoRoute(
            path: '/patients/:id/radiographs/new',
            builder: (context, state) {
              pushedRoute = state.uri.toString();
              final extra = state.extra as Map<String, dynamic>?;
              pushedPatientName = extra?['patient_name']?.toString();
              return const Scaffold(body: Text('DESTINO_O030_ACTIVO'));
            },
          ),
          GoRoute(
            path: '/settings/subscription/plans',
            builder: (context, state) => const Scaffold(body: Text('O084_PLANS')),
          ),
        ],
      );

      final container = ProviderContainer();
      container.read(subscriptionControllerProvider.notifier).setSubscriptionData(_expiredSubscription());

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(routerConfig: testRouter),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('panoramica_historica_2026.jpg'), findsOneWidget);

      await tester.tap(find.text('Subir Placa'));
      await tester.pumpAndSettle();
      expect(find.text('DESTINO_O030_ACTIVO'), findsNothing);
      expect(find.text('Tu período de prueba ha finalizado'), findsOneWidget);

      await tester.tap(find.text('Seguir consultando'));
      await tester.pumpAndSettle();

      container.read(subscriptionControllerProvider.notifier).setSubscriptionData(_activePaidSubscription());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Subir Placa'));
      await tester.pumpAndSettle();

      expect(find.text('DESTINO_O030_ACTIVO'), findsOneWidget);
      expect(pushedRoute, '/patients/p-hist-1/radiographs/new');
      expect(pushedPatientName, 'Paciente Histórico');
    });

    testWidgets('15. Validaciones O-093, O-056, O-057 y protección O-053 permanecen intactas al entrar por /radiographs/upload', (tester) async {
      configureScreen(tester);
      final mockRadRepo = _TestRadiographRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_TestAuthController.new),
            subscriptionControllerProvider
                .overrideWith(() => _TestSubscriptionNotifier(_activePaidSubscription())),
          ],
          child: MaterialApp(
            home: O030UploadRadiographScreen(
              repository: mockRadRepo,
              patientsRepository: _TestPatientsRepository(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // O-093 sin paciente -> elegir paciente en O-145 y confirmar
      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(O093NoPatientDialog), findsOneWidget);
      await tester.tap(find.byKey(const Key('o093_choose_patient_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('o145_patient_tile_patient-dir-001')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('o145_confirm_button')));
      await tester.pumpAndSettle();
      expect(find.text('Carlos Navarro'), findsOneWidget);

      final dynamic state = tester.state(find.byType(O030UploadRadiographScreen));

      // O-056 formato incompatible
      state.processSelectedFile('documento.pdf', Uint8List.fromList([0x25, 0x50, 0x44, 0x46]), 1024);
      await tester.pumpAndSettle();
      expect(find.byType(O056IncompatibleFileDialog), findsOneWidget);
      await tester.tap(find.byKey(const Key('o056_return_btn')));
      await tester.pumpAndSettle();

      // O-057 archivo mayor a 20 MB
      state.processSelectedFile('gigante.jpg', validJpgBytes, 21 * 1024 * 1024);
      await tester.pumpAndSettle();
      expect(find.byType(O057FileTooLargeDialog), findsOneWidget);
      await tester.tap(find.byKey(const Key('o057_return_btn')));
      await tester.pumpAndSettle();

      // Archivo válido -> Analizar con IA -> Modal O-053 de anonimización
      state.processSelectedFile('panoramica_ok.jpg', validJpgBytes, validJpgBytes.length);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(O053RadiographProtectionDialog), findsOneWidget);
      expect(MembershipGuard, isNotNull);
    });
  });
}
