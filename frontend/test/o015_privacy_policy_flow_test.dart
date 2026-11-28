import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/registration/presentation/screens/o015_register_clinic_screen.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p032_privacy_policy_screen.dart';

void main() {
  group('HU0002 / Registro Odontólogo — Enlace a Términos y Privacidad (Ley N.° 29733)', () {
    testWidgets('1. El enlace de términos navega a P032 y al regresar preserva los datos del formulario y estado del checkbox', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Creamos un GoRouter de prueba que incluya la pantalla de registro y la de privacidad
      final testRouter = GoRouter(
        initialLocation: '/register',
        routes: [
          GoRoute(
            path: '/register',
            builder: (context, state) => const O015RegisterClinicScreen(),
          ),
          GoRoute(
            path: '/patient/privacy-policy',
            builder: (context, state) => const P032PrivacyPolicyScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que estamos en O015
      expect(find.text('Registra tu Clínica'), findsOneWidget);

      // Ingresar datos de prueba en el formulario
      final nameField = find.byType(TextField).at(0); // NOMBRES
      await tester.enterText(nameField, 'Dra. Carmen');
      final lastNameField = find.byType(TextField).at(1); // APELLIDOS
      await tester.enterText(lastNameField, 'Ortiz');
      final copField = find.byType(TextField).at(2); // COP
      await tester.enterText(copField, '67890');
      final clinicNameField = find.byType(TextField).at(3); // Nombre Clínica
      await tester.enterText(clinicNameField, 'Clínica Dental del Norte');

      await tester.pumpAndSettle();

      // Verificar que el checkbox inicia desmarcado
      final checkboxFinder = find.byKey(const Key('o015_consent_checkbox'));
      expect(checkboxFinder, findsOneWidget);
      Checkbox checkboxWidget = tester.widget<Checkbox>(checkboxFinder);
      expect(checkboxWidget.value, isFalse);

      // Localizar el texto de términos y privacidad
      final termsTextFinder = find.textContaining('términos y el tratamiento de mis datos personales');
      expect(termsTextFinder, findsOneWidget);
      await tester.ensureVisible(termsTextFinder);
      await tester.pumpAndSettle();

      // Pulsar sobre el texto de términos y privacidad
      await tester.tap(termsTextFinder);
      await tester.pumpAndSettle();

      // Verificar que se abrió la pantalla de Política de Privacidad (P032)
      expect(find.text('Política de Privacidad'), findsOneWidget);
      expect(find.textContaining('Cumplimiento con la Ley N° 29733'), findsOneWidget);
      expect(find.textContaining('1. Identificación del Responsable y Finalidad'), findsOneWidget);
      expect(find.text('Entendido y Volver al Registro'), findsOneWidget);

      // Volver usando el botón del AppBar
      final backButtonFinder = find.byKey(const Key('p032_back_button'));
      expect(backButtonFinder, findsOneWidget);
      await tester.tap(backButtonFinder);
      await tester.pumpAndSettle();

      // Verificar que volvimos a O015
      expect(find.text('Registra tu Clínica'), findsOneWidget);

      // VERIFICACIÓN CRÍTICA: Los datos ingresados se preservaron intactos
      expect(find.text('Dra. Carmen'), findsOneWidget);
      expect(find.text('Ortiz'), findsOneWidget);
      expect(find.text('67890'), findsOneWidget);
      expect(find.text('Clínica Dental del Norte'), findsOneWidget);

      // VERIFICACIÓN CRÍTICA: Abrir/cerrar términos NO marcó automáticamente el checkbox
      checkboxWidget = tester.widget<Checkbox>(checkboxFinder);
      expect(checkboxWidget.value, isFalse);

      // Probar navegación y regreso mediante el botón inferior 'Entendido y Volver al Registro'
      await tester.tap(termsTextFinder);
      await tester.pumpAndSettle();
      expect(find.text('Política de Privacidad'), findsOneWidget);

      final acceptBottomButton = find.byKey(const Key('p032_accept_button'));
      expect(acceptBottomButton, findsOneWidget);
      await tester.ensureVisible(acceptBottomButton);
      await tester.pumpAndSettle();
      await tester.tap(acceptBottomButton);
      await tester.pumpAndSettle();

      // Volvimos y el checkbox sigue desmarcado
      checkboxWidget = tester.widget<Checkbox>(checkboxFinder);
      expect(checkboxWidget.value, isFalse);

      // VERIFICACIÓN CRÍTICA: Solo se marca cuando se pulsa explícitamente el checkbox
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();
      checkboxWidget = tester.widget<Checkbox>(checkboxFinder);
      expect(checkboxWidget.value, isTrue);

      // Si se vuelve a pulsar, se desmarca
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();
      checkboxWidget = tester.widget<Checkbox>(checkboxFinder);
      expect(checkboxWidget.value, isFalse);
    });

    testWidgets('2. Si el checkbox no está marcado, submitRegistration rechaza el registro con mensaje de Ley 29733', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(registrationControllerProvider.notifier);
      notifier.updateFirstName('Carlos');
      notifier.updateLastName('Mendoza');
      notifier.updateFullName('Carlos Mendoza');
      notifier.updateCopNumber('12345');
      notifier.updateClinicName('Clínica Dental San Juan');
      notifier.updateClinicAddress('Jr. Huallaga 123');
      notifier.confirmLocation(-9.93, -76.24);

      // Sin marcar consent
      final res = await notifier.submitRegistration();
      expect(res['status'], 'error');
      expect(res['field'], 'consent');
      expect(res['message'], contains('Ley N.° 29733'));

      // Marcando consent
      notifier.toggleConsent(true);
      // Ahora ya no debe dar error de consentimiento (pasará al siguiente campo: email/contraseña)
      final res2 = await notifier.submitRegistration();
      expect(res2['field'], isNot('consent'));
    });
  });
}

