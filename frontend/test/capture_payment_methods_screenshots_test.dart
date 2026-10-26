import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/account/presentation/o038_professional_settings_screen.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/presentation/o084_subscription_plans_screen.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';

class FakeAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
        isAuthenticated: true,
        userData: {
          'user': {'email': 'dr.valentin@dentiscan.pe', 'role': 'DENTIST'},
          'dentist': {'first_name': 'Valentín', 'last_name': 'Paredes', 'cop_number': '45892'},
        },
      );

  @override
  Future<void> fetchProfile() async {}
}

Widget buildTestScreen({required GlobalKey key, required Widget child}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(FakeAuthController.new),
    ],
    child: RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: 'Roboto',
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF0288D1),
            primary: const Color(0xFF0288D1),
          ),
        ),
        home: child,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('../docs/screenshots/$filename');
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(byteData!.buffer.asUint8List());
    });
  }

  group('Generación de las 8 Capturas de Métodos de Pago y Cancelación', () {
    setUp(() {
      SubscriptionRepository.resetMocks();
      SubscriptionRepository.isDemoMode = true;
      SubscriptionRepository.setTestMode(true);
      SubscriptionRepository.clearLinkedCard();
      SubscriptionRepository.clearLinkedYape();
    });

    testWidgets('1. Ajustes sin métodos de pago', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '01_ajustes_sin_metodos_pago.png');
    });

    testWidgets('2. Ajustes con tarjeta registrada', (tester) async {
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

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '02_ajustes_con_tarjeta_registrada.png');
    });

    testWidgets('3. Ajustes con Yape registrado', (tester) async {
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

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '03_ajustes_con_yape_registrado.png');
    });

    testWidgets('4. Ajustes con tarjeta + Yape', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});
      SubscriptionRepository.saveLinkedYape({'phone_number': '987 654 321', 'type': 'Autopago'});

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '04_ajustes_con_tarjeta_y_yape.png');
    });

    testWidgets('5. Modal de bloqueo por suscripción activa', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar editar tarjeta
      await tester.tap(find.byKey(const Key('edit_card_button')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '05_modal_bloqueo_suscripcion_activa.png');
    });

    testWidgets('6. O-084 con botón Cancelar suscripción', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O084SubscriptionPlansScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '06_o084_boton_cancelar_suscripcion.png');
    });

    testWidgets('7. Modal de confirmar cancelación en O-084', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O084SubscriptionPlansScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar Cancelar suscripción
      await tester.tap(find.byKey(const Key('cancel_subscription_button')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '07_modal_confirmar_cancelacion.png');
    });

    testWidgets('8. Ajustes después de cancelar: permite editar/eliminar', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});
      SubscriptionRepository.saveLinkedYape({'phone_number': '987 654 321', 'type': 'Autopago'});
      SubscriptionRepository.cancelSubscriptionDemo(); // Suscripción cancelada

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar eliminar tarjeta para mostrar diálogo de confirmación de eliminación
      await tester.tap(find.byKey(const Key('delete_card_button')));
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, '08_ajustes_tras_cancelar_confirmar_eliminacion.png');
    });
  });
}
