import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:frontend/main.dart' as app;
import 'package:frontend/core/widgets/dentist_bottom_nav_bar.dart';

/// Suite de Integración Nativa en Dispositivo (Android / Web)
/// Ejecución:
///   flutter test integration_test/o005_o016_flow_test.dart -d emulator-5554 \
///     --dart-define=TEST_EMAIL=... --dart-define=TEST_PASSWORD=...
/// Cumple con las directrices de seguridad:
///   - Cero credenciales hardcodeadas en código Dart.
///   - Si no se suministran credenciales por entorno, valida la seguridad del formulario de login.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('REPRODUCIBLE INTEGRATION TEST SUITE — O-005 & O-016', () {
    testWidgets('IT-E2E-01: Verificación de seguridad de contraseña y flujo completo en dispositivo', (tester) async {
      app.main();
      await tester.pumpAndSettle(const Duration(seconds: 4));

      // 1. Verificación de Seguridad en Login (O-001)
      final emailInput = find.byType(TextField).at(0);
      final passInput = find.byType(TextField).at(1);
      final passWidget = tester.widget<TextField>(passInput);

      // Aserción de Seguridad: La contraseña NUNCA debe iniciar con texto precargado
      expect(passWidget.controller?.text.isEmpty ?? true, isTrue,
          reason: 'El campo de contraseña debe iniciar estrictamente vacío');

      // 2. Parámetros de entorno dinámicos (inyectados vía --dart-define en testing local)
      // ADVERTENCIA: --dart-define con contraseñas está prohibido en compilaciones para distribución.
      const testEmail = String.fromEnvironment('TEST_EMAIL', defaultValue: '');
      const testPassword = String.fromEnvironment('TEST_PASSWORD', defaultValue: '');

      if (testEmail.isNotEmpty && testPassword.isNotEmpty) {
        // Ingreso de credenciales de prueba
        await tester.enterText(emailInput, testEmail);
        await tester.enterText(passInput, testPassword);
        await tester.pumpAndSettle();

        // Pulsar botón Log In
        final loginButton = find.widgetWithText(ElevatedButton, 'Log In');
        expect(loginButton, findsOneWidget);
        await tester.tap(loginButton);
        await tester.pumpAndSettle(const Duration(seconds: 5));

        // 3. Aserciones en Dashboard (O-005)
        expect(find.text('Casos Entrantes'), findsOneWidget,
            reason: 'El Dashboard O-005 debe montarse tras autenticación exitosa');
        expect(find.text('REV. PENDIENTES'), findsOneWidget);
        expect(find.text('TRA. ACTIVOS'), findsOneWidget);
        expect(find.text('Subir Radiografía Panorámica'), findsOneWidget);
        expect(find.byType(DentistBottomNavBar), findsOneWidget);

        // 4. Navegación a Directorio de Pacientes (O-016) vía Barra Inferior
        final patientsTab = find.text('Pacientes');
        expect(patientsTab, findsOneWidget);
        await tester.tap(patientsTab);
        await tester.pumpAndSettle(const Duration(seconds: 4));

        // 5. Aserciones en Directorio de Pacientes (O-016)
        expect(find.text('Directorio de Pacientes'), findsOneWidget,
            reason: 'La pantalla O-016 debe renderizarse al pulsar Pacientes');
        expect(find.byType(DentistBottomNavBar), findsOneWidget,
            reason: 'La barra inferior de navegación debe ser persistente en O-016');

        // Búsqueda en Directorio
        final searchField = find.byType(TextField).first;
        await tester.enterText(searchField, 'Carlos');
        await tester.pumpAndSettle(const Duration(seconds: 2));

        // Estado vacío ante término inexistente
        await tester.enterText(searchField, 'NonExistentPatientXYZ99');
        await tester.pumpAndSettle(const Duration(seconds: 2));
        expect(find.textContaining('No se encontraron pacientes'), findsOneWidget);

        // Limpiar búsqueda
        await tester.enterText(searchField, '');
        await tester.pumpAndSettle(const Duration(seconds: 2));
      }
    });
  });
}
