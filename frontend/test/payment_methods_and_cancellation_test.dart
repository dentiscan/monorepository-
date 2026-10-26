import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/account/presentation/o038_professional_settings_screen.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/presentation/o084_subscription_plans_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget createTestWidget({required GoRouter router}) {
    return ProviderScope(
      child: MaterialApp.router(
        routerConfig: router,
      ),
    );
  }

  group('Módulo de Métodos de Pago y Cancelación de Suscripción (PO Requirements)', () {
    setUp(() {
      SubscriptionRepository.resetMocks();
      SubscriptionRepository.isDemoMode = true;
      SubscriptionRepository.setTestMode(true);
      SubscriptionRepository.clearLinkedCard();
      SubscriptionRepository.clearLinkedYape();
    });

    testWidgets('1. Ajustes sin métodos de pago: NO muestra el bloque MÉTODOS DE PAGO', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, __) => const O038ProfessionalSettingsScreen()),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      expect(find.text('MÉTODOS DE PAGO'), findsNothing);
      expect(find.byKey(const Key('payment_methods_card')), findsNothing);
    });

    testWidgets('2. Ajustes con solo tarjeta registrada: Muestra bloque con fila de Tarjeta', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.saveLinkedCard({
        'brand': 'Visa',
        'last_four': '4242',
        'holder': 'Dr. Valentin Paredes',
      });

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, __) => const O038ProfessionalSettingsScreen()),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      expect(find.text('MÉTODOS DE PAGO'), findsOneWidget);
      expect(find.text('Tarjeta Visa ****4242'), findsOneWidget);
      expect(find.text('Para cargos automáticos'), findsOneWidget);
      expect(find.byKey(const Key('edit_card_button')), findsOneWidget);
      expect(find.byKey(const Key('delete_card_button')), findsOneWidget);
      expect(find.byKey(const Key('yape_payment_method_tile')), findsNothing);
    });

    testWidgets('3. Ajustes con solo Yape registrado: Muestra bloque con fila de Yape', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.saveLinkedYape({
        'phone_number': '987 654 321',
        'type': 'Autopago',
      });

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, __) => const O038ProfessionalSettingsScreen()),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      expect(find.text('MÉTODOS DE PAGO'), findsOneWidget);
      expect(find.text('Yape (Autopago)'), findsOneWidget);
      expect(find.textContaining('987 654 321'), findsOneWidget);
      expect(find.byKey(const Key('edit_yape_button')), findsOneWidget);
      expect(find.byKey(const Key('delete_yape_button')), findsOneWidget);
      expect(find.byKey(const Key('card_payment_method_tile')), findsNothing);
    });

    testWidgets('4. Ajustes con tarjeta + Yape: Muestra ambas filas simultáneas', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});
      SubscriptionRepository.saveLinkedYape({'phone_number': '987 654 321', 'type': 'Autopago'});

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, __) => const O038ProfessionalSettingsScreen()),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      expect(find.text('MÉTODOS DE PAGO'), findsOneWidget);
      expect(find.text('Tarjeta Visa ****4242'), findsOneWidget);
      expect(find.text('Yape (Autopago)'), findsOneWidget);
    });

    testWidgets('5. Con suscripción activa: Tocar editar o eliminar muestra modal de advertencia de bloqueo', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.setConfirmedPaidSubscription(true);
      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, __) => const O038ProfessionalSettingsScreen()),
          GoRoute(path: '/settings/subscription/plans', builder: (_, __) => const Scaffold(body: Text('Planes Mock'))),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      // Tocar editar tarjeta con suscripción activa
      await tester.tap(find.byKey(const Key('edit_card_button')));
      await tester.pumpAndSettle();

      // Debe abrir el modal de advertencia
      expect(find.text('Método de pago vinculado'), findsOneWidget);
      expect(find.textContaining('No es posible editar ni eliminar'), findsOneWidget);
      expect(find.byKey(const Key('go_to_cancel_subscription_button')), findsOneWidget);
      expect(find.byKey(const Key('close_warning_modal_button')), findsOneWidget);

      // Tocar "Ir a cancelar suscripción" -> Navega a O-084 Planes mensuales
      await tester.tap(find.byKey(const Key('go_to_cancel_subscription_button')));
      await tester.pumpAndSettle();

      expect(find.text('Planes Mock'), findsOneWidget);
    });

    testWidgets('6. O-084: Botón "Cancelar suscripción" abre modal y cancela suscripción en DEMO', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.setConfirmedPaidSubscription(true);

      final router = GoRouter(
        initialLocation: '/settings/subscription/plans',
        routes: [
          GoRoute(path: '/settings/subscription/plans', builder: (_, __) => const O084SubscriptionPlansScreen()),
          GoRoute(path: '/settings', builder: (_, __) => const Scaffold(body: Text('Ajustes Mock'))),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      // Botón "Cancelar suscripción" presente
      final cancelBtn = find.byKey(const Key('cancel_subscription_button'));
      expect(cancelBtn, findsOneWidget);

      // Tocar "Cancelar suscripción"
      await tester.tap(cancelBtn);
      await tester.pumpAndSettle();

      // Se abre modal de confirmación
      expect(find.text('Cancelar Suscripción'), findsOneWidget);
      expect(find.textContaining('¿Estás seguro de que deseas cancelar tu suscripción actual?'), findsOneWidget);
      expect(find.byKey(const Key('confirm_cancel_subscription_button')), findsOneWidget);
      expect(find.byKey(const Key('close_cancel_modal_button')), findsOneWidget);

      // Confirmar cancelación
      await tester.tap(find.byKey(const Key('confirm_cancel_subscription_button')));
      await tester.pumpAndSettle();

      // Verifica que el estado de suscripción quedó cancelado/inactivo
      expect(SubscriptionRepository.isSubscriptionActive(), isFalse);
    });

    testWidgets('7. Tras cancelar suscripción: En Ajustes se permite editar y eliminar método de pago', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});
      SubscriptionRepository.cancelSubscriptionDemo(); // Suscripción previamente cancelada

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, __) => const O038ProfessionalSettingsScreen()),
          GoRoute(path: '/settings/subscription/card', builder: (_, __) => const Scaffold(body: Text('Card Edit Mock'))),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      // 1. Tocar editar tarjeta ahora navega directamente a la pantalla de tarjeta
      await tester.tap(find.byKey(const Key('edit_card_button')));
      await tester.pumpAndSettle();
      expect(find.text('Card Edit Mock'), findsOneWidget);

      // Volver a ajustes
      router.go('/settings');
      await tester.pumpAndSettle();

      // 2. Tocar eliminar tarjeta muestra diálogo de confirmación
      await tester.tap(find.byKey(const Key('delete_card_button')));
      await tester.pumpAndSettle();

      expect(find.text('Eliminar método de pago'), findsOneWidget);
      expect(find.textContaining('¿Deseas eliminar esta tarjeta'), findsOneWidget);

      // Confirmar eliminación
      await tester.tap(find.byKey(const Key('confirm_delete_method_button')));
      await tester.pumpAndSettle();

      // Bloque Métodos de pago desaparece por completo al no quedar métodos
      expect(find.text('MÉTODOS DE PAGO'), findsNothing);
      expect(SubscriptionRepository.hasAnyPaymentMethod(), isFalse);
    });

    testWidgets('8. Regla PO 2B: Durante TRIAL sin cobro confirmado, NO se bloquea editar/eliminar', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Estado por defecto es TRIAL gratuito sin cobro confirmado
      SubscriptionRepository.setConfirmedPaidSubscription(false);
      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, __) => const O038ProfessionalSettingsScreen()),
          GoRoute(path: '/settings/subscription/card', builder: (_, __) => const Scaffold(body: Text('Card Edit Mock'))),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      // Tocar editar tarjeta: como es TRIAL gratuito, NO debe mostrar modal de bloqueo
      await tester.tap(find.byKey(const Key('edit_card_button')));
      await tester.pumpAndSettle();

      expect(find.text('Card Edit Mock'), findsOneWidget);
      expect(find.text('Método de pago vinculado'), findsNothing);
    });

    testWidgets('9. Observación PO 1: Estado cancelado en O-038 muestra «CANCELADA (DEMO)» y NO muestra «VENCIDO»', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.cancelSubscriptionDemo();

      final router = GoRouter(
        initialLocation: '/settings',
        routes: [
          GoRoute(path: '/settings', builder: (_, __) => const O038ProfessionalSettingsScreen()),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      // Debe mostrar CANCELADA (DEMO)
      expect(find.text('CANCELADA (DEMO)'), findsOneWidget);
      expect(find.textContaining('Suscripción cancelada (DEMO)'), findsOneWidget);
      expect(find.textContaining('no afecta la suscripción real en PostgreSQL'), findsOneWidget);

      // NO debe mostrar VENCIDO ni inventar fechas de expiración
      expect(find.text('VENCIDO'), findsNothing);
      expect(find.textContaining('Suscripción Vencida'), findsNothing);
    });

    testWidgets('10. Observación PO 2: O-084 muestra tarjeta violeta introductoria y estructura Figma', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.setConfirmedPaidSubscription(true);

      final router = GoRouter(
        initialLocation: '/settings/subscription/plans',
        routes: [
          GoRoute(path: '/settings/subscription/plans', builder: (_, __) => const O084SubscriptionPlansScreen()),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      // Tarjeta violeta introductoria de Figma O-084
      expect(find.text('PLANES MENSUALES'), findsOneWidget);
      expect(find.textContaining('Potencia tu práctica'), findsOneWidget);

      // Bloque con plan Profesional Premium
      expect(find.text('MEMBRESÍA RECOMENDADA'), findsOneWidget);
      expect(find.text('Profesional (Premium)'), findsOneWidget);
      expect(find.text('S/ 89.00'), findsOneWidget);

      // Botón de cancelar suscripción presente al estar activa
      expect(find.byKey(const Key('cancel_subscription_button')), findsOneWidget);
      expect(find.byKey(const Key('invoices_history_button')), findsOneWidget);
      expect(find.byKey(const Key('back_to_settings_button')), findsOneWidget);
    });

    testWidgets('11. Observación PO 2: O-084 previene contratación duplicada cuando ya está activo', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.setConfirmedPaidSubscription(true);

      final router = GoRouter(
        initialLocation: '/settings/subscription/plans',
        routes: [
          GoRoute(path: '/settings/subscription/plans', builder: (_, __) => const O084SubscriptionPlansScreen()),
          GoRoute(path: '/settings/subscription/checkout', builder: (_, __) => const Scaffold(body: Text('Checkout Duplicado'))),
        ],
      );

      await tester.pumpWidget(createTestWidget(router: router));
      await tester.pumpAndSettle();

      // Botón muestra estado vigente «Plan actual activo»
      expect(find.text('Plan actual activo'), findsOneWidget);

      // Al tocarlo, no navega al checkout (previene contratación duplicada)
      await tester.tap(find.byKey(const Key('choose_professional_button')));
      await tester.pumpAndSettle();

      expect(find.text('Checkout Duplicado'), findsNothing);
      expect(find.textContaining('Ya cuentas con el Plan Profesional activo'), findsOneWidget);
    });

    testWidgets('12. Observación PO 3: Persistencia local DEMO segura y aislada por odontólogo', (tester) async {
      const dentistIdA = 'dentist-uuid-alice';

      // Guardar tarjeta y Yape con datos potencialmente sensibles (PAN simulado, CVV, OTP, approval code)
      SubscriptionRepository.saveLinkedCard({
        'id': 'demo-card-alice',
        'brand': 'Visa',
        'last_four': '1234',
        'holder': 'Dra. Alice',
        'pan': '4111111111111234', // Sensible -> NO DEBE PERSISTIRSE
        'cvv': '999',              // Sensible -> NO DEBE PERSISTIRSE
      }, dentistId: dentistIdA);

      SubscriptionRepository.saveLinkedYape({
        'id': 'demo-yape-alice',
        'phone_number': '987 111 222',
        'type': 'Autopago',
        'approval_code': '999999', // Sensible -> NO DEBE PERSISTIRSE
      }, dentistId: dentistIdA);

      // Verificar que en memoria existen
      expect(SubscriptionRepository.hasLinkedCard(), isTrue);
      expect(SubscriptionRepository.hasLinkedYape(), isTrue);

      // Simular reinicio de la aplicación (borrar estado en memoria)
      SubscriptionRepository.resetPaymentMethods();
      expect(SubscriptionRepository.hasLinkedCard(), isFalse);
      expect(SubscriptionRepository.hasLinkedYape(), isFalse);

      // Cargar desde almacenamiento local para Dra. Alice
      await SubscriptionRepository.loadPersistedDemoMethods(dentistIdA);

      // Los métodos deben haberse restaurado tras el reinicio
      expect(SubscriptionRepository.hasLinkedCard(), isTrue);
      expect(SubscriptionRepository.getLinkedCard()!['last_four'], '1234');
      expect(SubscriptionRepository.getLinkedCard()!['brand'], 'Visa');
      expect(SubscriptionRepository.getLinkedCard()!.containsKey('pan'), isFalse);
      expect(SubscriptionRepository.getLinkedCard()!.containsKey('cvv'), isFalse);

      expect(SubscriptionRepository.hasLinkedYape(), isTrue);
      expect(SubscriptionRepository.getLinkedYape()!['phone_number'], '987 111 222');
      expect(SubscriptionRepository.getLinkedYape()!.containsKey('approval_code'), isFalse);
    });

    testWidgets('13. Observación PO 3: Aislamiento multi-cuenta no filtra métodos de otro odontólogo', (tester) async {
      const dentistIdA = 'dentist-uuid-alice';
      const dentistIdB = 'dentist-uuid-bob';

      // Dra. Alice guarda métodos
      SubscriptionRepository.saveLinkedCard({
        'brand': 'Visa',
        'last_four': '1234',
        'holder': 'Dra. Alice',
      }, dentistId: dentistIdA);

      // Cambiar a cuenta de Dr. Bob y cargar
      SubscriptionRepository.resetPaymentMethods();
      await SubscriptionRepository.loadPersistedDemoMethods(dentistIdB);

      // Dr. Bob NO debe ver los métodos de Dra. Alice
      expect(SubscriptionRepository.hasLinkedCard(), isFalse);
      expect(SubscriptionRepository.hasLinkedYape(), isFalse);

      // Dr. Bob registra su propio Yape
      SubscriptionRepository.saveLinkedYape({
        'phone_number': '987 888 999',
        'type': 'Autopago',
      }, dentistId: dentistIdB);

      // Verificar que Dra. Alice no ve el Yape de Bob
      SubscriptionRepository.resetPaymentMethods();
      await SubscriptionRepository.loadPersistedDemoMethods(dentistIdA);
      expect(SubscriptionRepository.hasLinkedYape(), isFalse);
      expect(SubscriptionRepository.hasLinkedCard(), isTrue);
      expect(SubscriptionRepository.getLinkedCard()!['last_four'], '1234');
    });
  });
}

