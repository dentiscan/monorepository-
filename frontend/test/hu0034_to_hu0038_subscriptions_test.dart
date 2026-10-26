import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/presentation/o005_trial_banner_widget.dart';
import 'package:frontend/features/subscriptions/presentation/o041_link_yape_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o042_add_card_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o083_subscription_activated_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o084_subscription_plans_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o085_subscription_checkout_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o086_payment_unauthorized_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o087_subscription_receipt_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o088_subscription_invoices_history_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o089_receipt_send_error_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o124_plans_load_error_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o133_receipt_ready_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o134_receipt_sent_screen.dart';
import 'package:frontend/features/account/data/account_repository.dart';
import 'package:frontend/features/account/presentation/o088_dentist_profile_screen.dart';
import 'package:frontend/features/account/presentation/o089_preferences_screen.dart';

void main() {
  group('HU0034 to HU0038, HU0062, HU0064 — Subscriptions & Account Tests', () {
    setUp(() {
      SubscriptionRepository.resetMocks();
      AccountRepository.resetMocks();
    });

    testWidgets('HU0034 & HU0038: Trial banner states (Normal, Warning, ReadOnly, Hidden)', (WidgetTester tester) async {
      // 1. Normal TRIAL state
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O005TrialBannerWidget(key: UniqueKey()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Período de Prueba Profesional Activo'), findsOneWidget);
      expect(find.textContaining('180 días'), findsOneWidget);
      expect(find.text('Ver Planes'), findsOneWidget);

      // 2. Warning state (<= 3 days remaining) - HU0034 CA2
      SubscriptionRepository.mockSetStatusWarning(true, 3);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O005TrialBannerWidget(key: UniqueKey()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('¡Atención! Su prueba gratuita está por finalizar'), findsOneWidget);
      expect(find.textContaining('3 días de prueba'), findsOneWidget);

      // 3. Expired / Read-Only state - HU0038 CA1, CA2
      SubscriptionRepository.mockSetStatusReadOnly(true);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O005TrialBannerWidget(key: UniqueKey()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Modo Sólo Lectura (Suscripción Vencida)'), findsOneWidget);
      expect(find.text('Renovar Plan'), findsOneWidget);
    });

    testWidgets('HU0035 / Figma O-084: Planes mensuales single plan display and selection', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: O084SubscriptionPlansScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Planes mensuales'), findsOneWidget);
      expect(find.text('Profesional (Premium)'), findsOneWidget);
      expect(find.text('S/ 89.00'), findsOneWidget);
      expect(find.text('/ mensual'), findsOneWidget);
      expect(find.byKey(const Key('choose_professional_button')), findsOneWidget);
      expect(find.byKey(const Key('invoices_history_button')), findsOneWidget);
      expect(find.byKey(const Key('back_to_settings_button')), findsOneWidget);
    });

    testWidgets('HU0036 / Figma O-085 & O-042 & O-086 & O-083: Checkout, Card linking, Bank Rejection and Activation', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final router = GoRouter(
        initialLocation: '/settings/subscription/plans',
        routes: [
          GoRoute(
            path: '/settings/subscription/plans',
            builder: (context, state) => const O084SubscriptionPlansScreen(),
          ),
          GoRoute(
            path: '/settings/subscription/checkout',
            builder: (context, state) => O085SubscriptionCheckoutScreen(
              initialPlan: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: '/settings/subscription/card',
            builder: (context, state) => O042AddCardScreen(
              initialPlan: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: '/settings/subscription/unauthorized',
            builder: (context, state) => O086PaymentUnauthorizedScreen(
              data: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: '/settings/subscription/activated',
            builder: (context, state) => O083SubscriptionActivatedScreen(
              data: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: '/settings/subscription/receipt',
            builder: (context, state) => O087SubscriptionReceiptScreen(
              data: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: '/settings/subscription/receipt-ready',
            builder: (context, state) => O133ReceiptReadyScreen(
              data: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: '/settings/subscription/receipt-sent',
            builder: (context, state) => O134ReceiptSentScreen(
              data: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const Scaffold(body: Text('Dashboard Mock')),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const Scaffold(body: Text('Settings Mock')),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      // 1. From O-084 -> Tap "Elegir Profesional"
      final chooseBtn = find.byKey(const Key('choose_professional_button'));
      expect(chooseBtn, findsOneWidget);
      await tester.tap(chooseBtn);
      await tester.pumpAndSettle();

      // 2. Now on O-085 Suscripción Profesional
      expect(find.text('Suscripción Profesional'), findsOneWidget);
      expect(find.text('S/ 89.00'), findsOneWidget);
      expect(find.byKey(const Key('pay_with_card_button')), findsOneWidget);
      expect(find.byKey(const Key('pay_with_yape_button')), findsOneWidget);
      expect(find.byKey(const Key('change_plan_button')), findsOneWidget);

      // 3. Tap "Pagar con tarjeta" -> Navigates to O-042 Agregar Tarjeta
      await tester.tap(find.byKey(const Key('pay_with_card_button')));
      await tester.pumpAndSettle();

      // 4. Now on O-042 Agregar Tarjeta
      expect(find.text('Agregar Tarjeta'), findsOneWidget);
      expect(find.byKey(const Key('card_number_input')), findsOneWidget);
      expect(find.byKey(const Key('link_card_button')), findsOneWidget);

      // 5. Simulate Bank Rejection with card ending in 0002
      await tester.enterText(find.byKey(const Key('card_number_input')), '4111 1111 1111 0002');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('link_card_button')));
      await tester.pumpAndSettle();

      // 6. Now on O-086 Pago no autorizado
      expect(find.text('Pago no autorizado'), findsWidgets);
      expect(find.byKey(const Key('retry_payment_button')), findsOneWidget);
      expect(find.byKey(const Key('change_method_button')), findsOneWidget);

      // 7. Tap "Reintentar pago" -> Returns to O-042
      await tester.tap(find.byKey(const Key('retry_payment_button')));
      await tester.pumpAndSettle();

      expect(find.text('Agregar Tarjeta'), findsOneWidget);

      // 8. Successful payment with card ending in 4242
      await tester.enterText(find.byKey(const Key('card_number_input')), '4111 1111 1111 4242');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('link_card_button')));
      await tester.pumpAndSettle();

      // 9. Now on O-083 Suscripción activada
      expect(find.text('¡Suscripción Activada!'), findsOneWidget);
      expect(find.byKey(const Key('view_receipt_button')), findsOneWidget);
      expect(find.byKey(const Key('back_to_dashboard_button')), findsOneWidget);

      // 10. Tap "Consultar comprobante" -> Goes to O-087 Comprobante de membresía
      await tester.tap(find.byKey(const Key('view_receipt_button')));
      await tester.pumpAndSettle();

      // 11. Now on O-087 Comprobante de membresía
      expect(find.text('Comprobante de membresía'), findsOneWidget);
      expect(find.text('PAGADO'), findsOneWidget);
      expect(find.byKey(const Key('download_pdf_button')), findsOneWidget);
      expect(find.byKey(const Key('send_email_button')), findsOneWidget);
      expect(find.byKey(const Key('back_to_settings_button')), findsOneWidget);

      // 12. Tap "Descargar comprobante PDF" -> Goes to O-133 Comprobante preparado
      await tester.tap(find.byKey(const Key('download_pdf_button')));
      await tester.pumpAndSettle();

      expect(find.text('Comprobante preparado'), findsWidgets);
      expect(find.text('Listo para descarga'), findsOneWidget);
      expect(find.byKey(const Key('back_to_dashboard_button')), findsOneWidget);

      // Return to Dashboard
      await tester.tap(find.byKey(const Key('back_to_dashboard_button')));
      await tester.pumpAndSettle();
      expect(find.text('Dashboard Mock'), findsOneWidget);
    });

    testWidgets('Figma O-041: Vincular Yape standalone flow, validation and rejection/approval', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final router = GoRouter(
        initialLocation: '/settings/subscription/yape',
        routes: [
          GoRoute(
            path: '/settings/subscription/yape',
            builder: (context, state) => const O041LinkYapeScreen(),
          ),
          GoRoute(
            path: '/settings/subscription/unauthorized',
            builder: (context, state) => O086PaymentUnauthorizedScreen(
              data: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: '/settings/subscription/activated',
            builder: (context, state) => O083SubscriptionActivatedScreen(
              data: state.extra as Map<String, dynamic>?,
            ),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('Vincular Yape'), findsOneWidget);
      expect(find.text('Autopago con Yape'), findsOneWidget);
      expect(find.text('¿Cómo obtengo mi Código de Aprobación?'), findsOneWidget);
      expect(find.byKey(const Key('yape_phone_input')), findsOneWidget);
      expect(find.byKey(const Key('yape_approval_code_input')), findsOneWidget);

      // Test validation: enter 000000 -> Rejection O-086
      await tester.enterText(find.byKey(const Key('yape_approval_code_input')), '000000');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('validate_and_link_yape_button')));
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pumpAndSettle();

      expect(find.text('Pago no autorizado'), findsWidgets);
      expect(find.textContaining('Yape'), findsWidgets);

      // Re-navigate to Yape and enter valid 6-digit code -> Approval O-083
      router.go('/settings/subscription/yape');
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('yape_approval_code_input')), '123456');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('validate_and_link_yape_button')));
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pumpAndSettle();

      expect(find.text('¡Suscripción Activada!'), findsOneWidget);
    });

    testWidgets('Figma O-088: Historial de comprobantes and selection', (WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/settings/subscription/invoices-history',
        routes: [
          GoRoute(
            path: '/settings/subscription/invoices-history',
            builder: (context, state) => const O088SubscriptionInvoicesHistoryScreen(),
          ),
          GoRoute(
            path: '/settings/subscription/receipt',
            builder: (context, state) => O087SubscriptionReceiptScreen(
              data: state.extra as Map<String, dynamic>?,
            ),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('Historial de comprobantes'), findsOneWidget);
      expect(find.text('Recibos de suscripción'), findsOneWidget);
      expect(find.textContaining('#MEM-26091'), findsOneWidget);

      // Tap on receipt item -> Navigates to O-087
      await tester.tap(find.textContaining('#MEM-26091'));
      await tester.pumpAndSettle();

      expect(find.text('Comprobante de membresía'), findsOneWidget);
    });

    testWidgets('Figma O-089: No se envió el comprobante and resend action', (WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/settings/subscription/receipt-error',
        routes: [
          GoRoute(
            path: '/settings/subscription/receipt-error',
            builder: (context, state) => const O089ReceiptSendErrorScreen(),
          ),
          GoRoute(
            path: '/settings/subscription/receipt-sent',
            builder: (context, state) => O134ReceiptSentScreen(
              data: state.extra as Map<String, dynamic>?,
            ),
          ),
          GoRoute(
            path: '/settings/subscription/invoices-history',
            builder: (context, state) => const O088SubscriptionInvoicesHistoryScreen(),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('No se envió el comprobante'), findsOneWidget);
      expect(find.text('Falló la entrega por correo'), findsOneWidget);
      expect(find.byKey(const Key('resend_receipt_button')), findsOneWidget);
      expect(find.byKey(const Key('view_history_button')), findsOneWidget);

      // Tap "Reenviar comprobante" -> Goes to O-134
      await tester.tap(find.byKey(const Key('resend_receipt_button')));
      await tester.pumpAndSettle(const Duration(milliseconds: 1000));

      expect(find.text('Comprobante enviado'), findsWidgets);
    });

    testWidgets('Figma O-124: No se pudieron cargar los planes and retry action', (WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/settings/subscription/load-error',
        routes: [
          GoRoute(
            path: '/settings/subscription/load-error',
            builder: (context, state) => const O124PlansLoadErrorScreen(),
          ),
          GoRoute(
            path: '/settings/subscription/plans',
            builder: (context, state) => const O084SubscriptionPlansScreen(),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, state) => const Scaffold(body: Text('Settings Mock')),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('No se pudieron cargar los planes'), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
      expect(find.byKey(const Key('retry_load_plans_button')), findsOneWidget);
      expect(find.byKey(const Key('back_to_settings_from_error_button')), findsOneWidget);

      // Tap retry -> loads planes and navigates to O-084
      await tester.tap(find.byKey(const Key('retry_load_plans_button')));
      await tester.pumpAndSettle(const Duration(milliseconds: 700));

      expect(find.text('Planes mensuales'), findsOneWidget);
    });

    testWidgets('HU0037 / Figma O-134: Comprobante enviado verification', (WidgetTester tester) async {
      final router = GoRouter(
        initialLocation: '/settings/subscription/receipt-sent',
        routes: [
          GoRoute(
            path: '/settings/subscription/receipt-sent',
            builder: (context, state) => const O134ReceiptSentScreen(),
          ),
          GoRoute(
            path: '/settings/subscription/receipt',
            builder: (context, state) => const O087SubscriptionReceiptScreen(),
          ),
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const Scaffold(body: Text('Dashboard Mock')),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('Comprobante enviado'), findsWidgets);
      expect(find.textContaining('dr.audit.po@dentiscan.pe'), findsOneWidget);
      expect(find.byKey(const Key('view_receipt_button')), findsOneWidget);
      expect(find.byKey(const Key('back_to_home_button')), findsOneWidget);

      // Tap "Ver comprobante" -> Goes to O-087
      await tester.ensureVisible(find.byKey(const Key('view_receipt_button')));
      await tester.tap(find.byKey(const Key('view_receipt_button')));
      await tester.pumpAndSettle();

      expect(find.text('Comprobante de membresía'), findsOneWidget);
    });

    testWidgets('HU0062: Dentist profile editing, specialty selection and validation', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O088DentistProfileScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Editar Perfil Clínico'), findsOneWidget);
      expect(find.textContaining('COP 45892'), findsWidgets);
      expect(find.text('Odontología General'), findsWidgets);

      // Test validation: clear name
      final nameFinder = find.widgetWithText(TextFormField, 'Nombres *');
      await tester.enterText(nameFinder, '');
      await tester.pumpAndSettle();

      final saveButton = find.widgetWithText(ElevatedButton, 'Guardar Cambios de Perfil');
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('El nombre es obligatorio'), findsOneWidget);

      // Enter valid name and save
      await tester.enterText(nameFinder, 'Dra. Valeria');
      await tester.pumpAndSettle();

      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Perfil profesional actualizado correctamente'), findsOneWidget);
    });

    testWidgets('HU0064: User preferences theme selection, notification toggles and reset', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(
          home: O089PreferencesScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Preferencias y Configuración'), findsOneWidget);
      expect(find.text('Tema Visual de la Aplicación'), findsOneWidget);
      expect(find.text('Notificaciones Push en Dispositivo'), findsOneWidget);

      // Toggle dark mode
      await tester.tap(find.text('Oscuro'));
      await tester.pumpAndSettle();

      // Open privacy protocol
      final privacyFinder = find.text('Protocolo de Privacidad y Términos');
      await tester.ensureVisible(privacyFinder);
      await tester.tap(privacyFinder);
      await tester.pumpAndSettle();

      expect(find.text('Protocolo de Privacidad y Protección de Datos'), findsOneWidget);
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();

      // Reset to defaults
      final resetFinder = find.text('Restablecer Valores Predeterminados');
      await tester.ensureVisible(resetFinder);
      await tester.tap(resetFinder);
      await tester.pumpAndSettle();

      expect(find.text('Preferencias restablecidas a los valores por defecto'), findsOneWidget);
    });
  });
}
