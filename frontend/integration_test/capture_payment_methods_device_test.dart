import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:frontend/features/account/presentation/o038_professional_settings_screen.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/presentation/o084_subscription_plans_screen.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';

class FakeAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
        isAuthenticated: true,
        userData: {
          'user': {'email': 'dr.audit.po@dentiscan.pe', 'role': 'DENTIST'},
          'dentist': {'first_name': 'Dr. Valentin', 'last_name': 'Paredes', 'cop_number': '45892'},
          'patient': {'clinic_name': 'DentiScan Huánuco Central', 'clinic_id': 'c-001'},
        },
      );

  @override
  Future<void> fetchProfile() async {}
}

Widget buildDeviceScreen({required Widget child}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(FakeAuthController.new),
    ],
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
  );
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> takeDeviceScreenshot(String filename) async {
    await Future.delayed(const Duration(milliseconds: 600));
    try {
      await binding.convertFlutterSurfaceToImage();
    } catch (_) {}
    final List<int> bytes = await binding.takeScreenshot(filename);
    final file = File('/sdcard/$filename');
    file.writeAsBytesSync(bytes);
  }

  group('Dispositivo Android / Emulador: Capturas Métodos de Pago y Cancelación', () {
    setUp(() {
      SubscriptionRepository.resetMocks();
      SubscriptionRepository.isDemoMode = true;
      SubscriptionRepository.setTestMode(true);
      SubscriptionRepository.clearLinkedCard();
      SubscriptionRepository.clearLinkedYape();
    });

    testWidgets('1. Ajustes sin métodos de pago', (tester) async {
      await tester.pumpWidget(
        buildDeviceScreen(
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await takeDeviceScreenshot('01_ajustes_sin_metodos_pago.png');
    });

    testWidgets('2. Ajustes con tarjeta registrada', (tester) async {
      SubscriptionRepository.saveLinkedCard({
        'brand': 'Visa',
        'last_four': '4242',
        'holder': 'Dr. Valentin Paredes',
      });

      await tester.pumpWidget(
        buildDeviceScreen(
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Desplazar suavemente para centrar el bloque de métodos de pago
      final paymentSection = find.byKey(const Key('payment_methods_card'));
      if (paymentSection.evaluate().isNotEmpty) {
        await tester.ensureVisible(paymentSection);
        await tester.pumpAndSettle();
      }

      await takeDeviceScreenshot('02_ajustes_con_tarjeta_registrada.png');
    });

    testWidgets('3. Ajustes con Yape registrado', (tester) async {
      SubscriptionRepository.saveLinkedYape({
        'phone_number': '987 654 321',
        'type': 'Autopago',
      });

      await tester.pumpWidget(
        buildDeviceScreen(
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final paymentSection = find.byKey(const Key('payment_methods_card'));
      if (paymentSection.evaluate().isNotEmpty) {
        await tester.ensureVisible(paymentSection);
        await tester.pumpAndSettle();
      }

      await takeDeviceScreenshot('03_ajustes_con_yape_registrado.png');
    });

    testWidgets('4. Ajustes con tarjeta + Yape', (tester) async {
      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});
      SubscriptionRepository.saveLinkedYape({'phone_number': '987 654 321', 'type': 'Autopago'});

      await tester.pumpWidget(
        buildDeviceScreen(
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final paymentSection = find.byKey(const Key('payment_methods_card'));
      if (paymentSection.evaluate().isNotEmpty) {
        await tester.ensureVisible(paymentSection);
        await tester.pumpAndSettle();
      }

      await takeDeviceScreenshot('04_ajustes_con_tarjeta_y_yape.png');
    });

    testWidgets('5. Modal de bloqueo por suscripción activa', (tester) async {
      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});

      await tester.pumpWidget(
        buildDeviceScreen(
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final paymentSection = find.byKey(const Key('payment_methods_card'));
      if (paymentSection.evaluate().isNotEmpty) {
        await tester.ensureVisible(paymentSection);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byKey(const Key('edit_card_button')));
      await tester.pumpAndSettle();

      await takeDeviceScreenshot('05_modal_bloqueo_suscripcion_activa.png');
    });

    testWidgets('6. O-084 con botón Cancelar suscripción', (tester) async {
      await tester.pumpWidget(
        buildDeviceScreen(
          child: const O084SubscriptionPlansScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final cancelBtn = find.byKey(const Key('cancel_subscription_button'));
      if (cancelBtn.evaluate().isNotEmpty) {
        await tester.ensureVisible(cancelBtn);
        await tester.pumpAndSettle();
      }

      await takeDeviceScreenshot('06_o084_boton_cancelar_suscripcion.png');
    });

    testWidgets('7. Modal de confirmar cancelación en O-084', (tester) async {
      await tester.pumpWidget(
        buildDeviceScreen(
          child: const O084SubscriptionPlansScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final cancelBtn = find.byKey(const Key('cancel_subscription_button'));
      if (cancelBtn.evaluate().isNotEmpty) {
        await tester.ensureVisible(cancelBtn);
        await tester.pumpAndSettle();
      }

      await tester.tap(cancelBtn);
      await tester.pumpAndSettle();

      await takeDeviceScreenshot('07_modal_confirmar_cancelacion.png');
    });

    testWidgets('8. Ajustes después de cancelar: permite editar/eliminar', (tester) async {
      SubscriptionRepository.saveLinkedCard({'brand': 'Visa', 'last_four': '4242'});
      SubscriptionRepository.saveLinkedYape({'phone_number': '987 654 321', 'type': 'Autopago'});
      SubscriptionRepository.cancelSubscriptionDemo(); // Suscripción cancelada

      await tester.pumpWidget(
        buildDeviceScreen(
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final paymentSection = find.byKey(const Key('payment_methods_card'));
      if (paymentSection.evaluate().isNotEmpty) {
        await tester.ensureVisible(paymentSection);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.byKey(const Key('delete_card_button')));
      await tester.pumpAndSettle();

      await takeDeviceScreenshot('08_ajustes_tras_cancelar_permitir_editar_eliminar.png');
    });
  });
}
