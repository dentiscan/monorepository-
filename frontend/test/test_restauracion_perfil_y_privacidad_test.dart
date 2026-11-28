import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/router/app_router.dart';
import 'package:frontend/features/account/presentation/p031_patient_edit_profile_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p032_privacy_policy_screen.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';

class MockAuthControllerForRoutes extends AuthController {
  final AuthState _initial;
  String? updatedFirstName;
  String? updatedLastName;
  String? updatedPhone;

  MockAuthControllerForRoutes(this._initial);

  @override
  AuthState build() => _initial;

  @override
  Future<Map<String, dynamic>> updatePatientProfile({
    String? firstName,
    String? lastName,
    String? fullName,
    String? phone,
  }) async {
    updatedFirstName = firstName;
    updatedLastName = lastName;
    updatedPhone = phone;
    final effectiveFull = '$firstName $lastName'.trim();
    state = state.copyWith(
      userData: {
        'user': {'email': 'patient.controlled.qa@dentiscan.pe'},
        'patient': {
          'first_name': firstName,
          'last_name': lastName,
          'full_name': effectiveFull,
          'phone': phone,
        },
      },
    );
    return {'success': true};
  }

  @override
  Future<void> fetchProfile() async {}
}

void main() {
  group('Restauración de Rutas de Perfil y Privacidad del Paciente en DentiScan', () {
    test('Prueba 5: GoRouter resuelve directamente /patient/profile/edit y /patient/privacy-policy', () {
      final routeProfile = appRouter.configuration.routes
          .whereType<GoRoute>()
          .any((r) => r.path == '/patient/profile/edit');
      expect(routeProfile, isTrue, reason: 'Ruta /patient/profile/edit debe estar registrada en appRouter');

      final routePrivacy = appRouter.configuration.routes
          .whereType<GoRoute>()
          .any((r) => r.path == '/patient/privacy-policy');
      expect(routePrivacy, isTrue, reason: 'Ruta /patient/privacy-policy debe estar registrada en appRouter');

      final aliasEdit = appRouter.configuration.routes
          .whereType<GoRoute>()
          .any((r) => r.path == '/patient/edit-profile');
      expect(aliasEdit, isTrue, reason: 'Alias /patient/edit-profile debe estar registrado');

      final aliasPrivacy = appRouter.configuration.routes
          .whereType<GoRoute>()
          .any((r) => r.path == '/privacy-policy');
      expect(aliasPrivacy, isTrue, reason: 'Alias /privacy-policy debe estar registrado');
    });

    testWidgets('Prueba 1 y 4: Navegar a /patient/profile/edit renderiza P031 y el botón atrás regresa a Ajustes', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 900));

      final testRouter = GoRouter(
        initialLocation: '/patient/dashboard',
        routes: [
          GoRoute(
            path: '/patient/dashboard',
            builder: (context, state) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const Key('trigger_edit_profile'),
                  onPressed: () => context.push('/patient/profile/edit'),
                  child: const Text('Editar Perfil'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/patient/profile/edit',
            builder: (context, state) => const P031PatientEditProfileScreen(),
          ),
        ],
      );

      final authState = AuthState(
        isAuthenticated: true,
        userData: {
          'user': {'email': 'patient.controlled.qa@dentiscan.pe'},
          'patient': {
            'first_name': 'Paciente QA',
            'last_name': 'Controlado',
            'full_name': 'Paciente QA Controlado',
            'phone': '+51 987654321',
          },
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => MockAuthControllerForRoutes(authState)),
          ],
          child: MaterialApp.router(
            routerConfig: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Trigger navigation
      await tester.tap(find.byKey(const Key('trigger_edit_profile')));
      await tester.pumpAndSettle();

      // Verificar que se abrió P031 (NO Page Not Found)
      expect(find.byType(P031PatientEditProfileScreen), findsOneWidget);
      expect(find.text('Editar Perfil'), findsOneWidget);
      expect(find.byKey(const Key('p031_first_name_field')), findsOneWidget);
      expect(find.byKey(const Key('p031_last_name_field')), findsOneWidget);
      expect(find.byKey(const Key('p031_phone_field')), findsOneWidget);
      expect(find.byKey(const Key('p031_save_button')), findsOneWidget);

      // Regresar usando el botón de la AppBar
      final backButton = find.byKey(const Key('p031_back_button'));
      expect(backButton, findsOneWidget);
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      // Verificar retorno a la vista anterior
      expect(find.byType(P031PatientEditProfileScreen), findsNothing);
      expect(find.byKey(const Key('trigger_edit_profile')), findsOneWidget);
    });

    testWidgets('Prueba 2: Guardar cambios en P031 persiste los datos y regresa', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 900));

      final mockAuth = MockAuthControllerForRoutes(
        const AuthState(
          isAuthenticated: true,
          userData: {
            'user': {'email': 'patient.controlled.qa@dentiscan.pe'},
            'patient': {
              'first_name': 'Paciente QA',
              'last_name': 'Controlado',
              'full_name': 'Paciente QA Controlado',
              'phone': '+51 987654321',
            },
          },
        ),
      );

      final testRouter = GoRouter(
        initialLocation: '/patient/dashboard',
        routes: [
          GoRoute(
            path: '/patient/dashboard',
            builder: (context, state) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const Key('trigger_edit_profile'),
                  onPressed: () => context.push('/patient/profile/edit'),
                  child: const Text('Editar Perfil'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/patient/profile/edit',
            builder: (context, state) => const P031PatientEditProfileScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => mockAuth),
          ],
          child: MaterialApp.router(
            routerConfig: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('trigger_edit_profile')));
      await tester.pumpAndSettle();

      // Modificar teléfono
      final phoneField = find.byKey(const Key('p031_phone_field'));
      expect(phoneField, findsOneWidget);
      await tester.enterText(phoneField, '+51 999 888 777');
      await tester.pumpAndSettle();

      // Guardar cambios
      final saveButton = find.byKey(const Key('p031_save_button'));
      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      // Verificar que el mock recibió la actualización persistida
      expect(mockAuth.updatedPhone, equals('+51 999 888 777'));

      // Verificar que regresó a Ajustes
      expect(find.byType(P031PatientEditProfileScreen), findsNothing);
      expect(find.byKey(const Key('trigger_edit_profile')), findsOneWidget);
    });

    testWidgets('Prueba 3 y 4: Navegar a /patient/privacy-policy renderiza P032 y regresa con p032_back_button y p032_accept_button', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 900));

      final testRouter = GoRouter(
        initialLocation: '/patient/dashboard',
        routes: [
          GoRoute(
            path: '/patient/dashboard',
            builder: (context, state) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const Key('trigger_privacy'),
                  onPressed: () => context.push('/patient/privacy-policy'),
                  child: const Text('Política de Privacidad'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/patient/privacy-policy',
            builder: (context, state) => const P032PrivacyPolicyScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: testRouter,
        ),
      );
      await tester.pumpAndSettle();

      // Abrir Política de Privacidad
      await tester.tap(find.byKey(const Key('trigger_privacy')));
      await tester.pumpAndSettle();

      // Verificar contenido real de P032
      expect(find.byType(P032PrivacyPolicyScreen), findsOneWidget);
      expect(find.text('Política de Privacidad'), findsOneWidget);
      expect(find.textContaining('Ley N° 29733'), findsWidgets);
      expect(find.textContaining('Confidencialidad y Seguridad'), findsOneWidget);
      expect(find.textContaining('Derechos ARCO'), findsOneWidget);

      // Regresar usando el botón de AppBar
      final backButton = find.byKey(const Key('p032_back_button'));
      await tester.tap(backButton);
      await tester.pumpAndSettle();

      expect(find.byType(P032PrivacyPolicyScreen), findsNothing);
      expect(find.byKey(const Key('trigger_privacy')), findsOneWidget);

      // Abrir de nuevo y probar botón inferior de aceptación/retorno
      await tester.tap(find.byKey(const Key('trigger_privacy')));
      await tester.pumpAndSettle();
      expect(find.byType(P032PrivacyPolicyScreen), findsOneWidget);

      final acceptButton = find.byKey(const Key('p032_accept_button'));
      await tester.ensureVisible(acceptButton);
      await tester.tap(acceptButton);
      await tester.pumpAndSettle();

      expect(find.byType(P032PrivacyPolicyScreen), findsNothing);
      expect(find.byKey(const Key('trigger_privacy')), findsOneWidget);
    });
  });
}
