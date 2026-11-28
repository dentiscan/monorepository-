import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/presentation/o082_membership_expired_screen.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';

void main() {
  group('HU0038 / Figma O-082 · Membresía Vencida (Node: 1984:84354)', () {
    setUp(() {
      SubscriptionRepository.resetMocks();
      O005ClinicDashboardScreen.fromExpiredScreen = false;
    });

    testWidgets('Caso A — Prueba gratuita finalizada: Título, advertencia, listas permitidas y restringidas', (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O082MembershipExpiredScreen(
              initialData: {
                'is_trial': true,
                'status': 'TRIAL',
                'is_read_only': true,
                'is_active': false,
                'clinic_name': 'Clínica Dental San Juan',
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Encabezado con nombre de clínica y badge de modo sólo lectura
      expect(find.text('Clínica Dental San Juan'), findsOneWidget);
      expect(find.text('Modo Sólo Lectura'), findsOneWidget);

      // Tarjeta de advertencia amarilla/ámbar oficial
      expect(find.byIcon(Icons.priority_high_rounded), findsOneWidget);
      expect(find.text('Tu período de prueba ha finalizado'), findsOneWidget);
      expect(
        find.textContaining('Puedes seguir consultando tus expedientes clínicos, pero las funciones de IA'),
        findsOneWidget,
      );

      // Sección Disponible en modo sólo lectura (4 ítems con checks verdes)
      expect(find.text('Disponible en modo sólo lectura:'), findsOneWidget);
      expect(find.text('Consultar pacientes y expedientes clínicos existentes'), findsOneWidget);
      expect(find.text('Visualizar radiografías y análisis IA anteriores'), findsOneWidget);
      expect(find.text('Consultar citas, presupuestos y modelo 3D histórico'), findsOneWidget);
      expect(find.text('Revisar chat clínico y acceder a Ajustes de la cuenta'), findsOneWidget);

      // Sección Temporalmente restringido (4 ítems con candados naranjas)
      expect(find.text('Temporalmente restringido:'), findsOneWidget);
      expect(find.text('Registrar nuevos pacientes en la clínica'), findsOneWidget);
      expect(find.text('Crear o reprogramar citas en la agenda'), findsOneWidget);
      expect(find.text('Subir radiografías para nuevos análisis con IA'), findsOneWidget);
      expect(find.text('Emitir órdenes clínicas, tratamientos y nuevos cobros'), findsOneWidget);

      // Botones oficiales de acción
      expect(find.text('Renovar membresía'), findsOneWidget);
      expect(find.text('Consultar historial clínico'), findsOneWidget);
    });

    testWidgets('Caso B — Suscripción mensual pagada vencida: Título y mensaje de expiración', (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O082MembershipExpiredScreen(
              initialData: {
                'is_trial': false,
                'status': 'EXPIRED',
                'is_cancelled': false,
                'is_read_only': true,
                'is_active': false,
                'clinic_name': 'Centro Odontológico Miraflores',
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Centro Odontológico Miraflores'), findsOneWidget);
      expect(find.text('Tu suscripción ha vencido'), findsOneWidget);
      expect(
        find.textContaining('Tu suscripción mensual ha expirado y no se detectó una renovación válida'),
        findsOneWidget,
      );
      expect(find.text('Renovar membresía'), findsOneWidget);
      expect(find.text('Consultar historial clínico'), findsOneWidget);
    });

    testWidgets('Caso C — Suscripción cancelada y período pagado concluido', (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O082MembershipExpiredScreen(
              initialData: {
                'is_trial': false,
                'status': 'CANCELLED',
                'is_cancelled': true,
                'is_read_only': true,
                'is_active': false,
                'clinic_name': 'Dra. María Ramos - Odontología',
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dra. María Ramos - Odontología'), findsOneWidget);
      expect(find.text('Tu membresía ha finalizado'), findsOneWidget);
      expect(
        find.textContaining('Tu suscripción fue cancelada y el período pagado ha terminado'),
        findsOneWidget,
      );
      expect(find.text('Renovar membresía'), findsOneWidget);
      expect(find.text('Consultar historial clínico'), findsOneWidget);
    });

    testWidgets('Caso D — Suscripción cancelada con días pagados restantes NO es vencida ni read-only', (WidgetTester tester) async {
      // Simular cancelación con 15 días restantes
      SubscriptionRepository.mockSetStatusCancelledWithRemainingDays(15);
      final status = await SubscriptionRepository().getStatus();

      expect(status['status'], equals('CANCELLED'));
      expect(status['is_cancelled'], isTrue);
      expect(status['is_active'], isTrue);
      expect(status['is_read_only'], isFalse);
      expect(status['days_remaining'], equals(15));
    });

    testWidgets('Soporte de Tema Oscuro oficial de DentiScan (Figma Tokens)', (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const O082MembershipExpiredScreen(
              forcedReason: MembershipExpiredReason.trialExpired,
              initialData: {
                'clinic_name': 'Dental Dark Studio',
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dental Dark Studio'), findsOneWidget);
      expect(find.text('Tu período de prueba ha finalizado'), findsOneWidget);
      expect(find.text('Renovar membresía'), findsOneWidget);
    });

    testWidgets('Navegación: Botón "Consultar historial clínico" activa flag fromExpiredScreen y navega', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      bool navigatedToDashboard = false;

      final router = GoRouter(
        initialLocation: '/subscription/expired',
        routes: [
          GoRoute(
            path: '/subscription/expired',
            builder: (context, state) => const O082MembershipExpiredScreen(
              initialData: {
                'is_trial': true,
                'status': 'TRIAL',
                'is_read_only': true,
              },
            ),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (context, state) {
              navigatedToDashboard = true;
              return const Scaffold(body: Text('DASHBOARD_DESTINATION'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(O005ClinicDashboardScreen.fromExpiredScreen, isFalse);

      final consultButton = find.text('Consultar historial clínico');
      expect(consultButton, findsOneWidget);
      await tester.ensureVisible(consultButton);
      await tester.pumpAndSettle();
      await tester.tap(consultButton);
      await tester.pumpAndSettle();

      expect(O005ClinicDashboardScreen.fromExpiredScreen, isTrue);
      expect(navigatedToDashboard, isTrue);
      expect(find.text('DASHBOARD_DESTINATION'), findsOneWidget);
    });

    testWidgets('Navegación: Botón "Renovar membresía" navega hacia O-084 (/settings/subscription/plans)', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      bool navigatedToPlans = false;

      final router = GoRouter(
        initialLocation: '/subscription/expired',
        routes: [
          GoRoute(
            path: '/subscription/expired',
            builder: (context, state) => const O082MembershipExpiredScreen(
              initialData: {
                'is_trial': true,
                'status': 'TRIAL',
                'is_read_only': true,
              },
            ),
          ),
          GoRoute(
            path: '/settings/subscription/plans',
            builder: (context, state) {
              navigatedToPlans = true;
              return const Scaffold(body: Text('O084_PLANS_DESTINATION'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final renewButton = find.text('Renovar membresía');
      expect(renewButton, findsOneWidget);
      await tester.ensureVisible(renewButton);
      await tester.pumpAndSettle();
      await tester.tap(renewButton);
      await tester.pumpAndSettle();

      expect(navigatedToPlans, isTrue);
      expect(find.text('O084_PLANS_DESTINATION'), findsOneWidget);
    });
  });
}
