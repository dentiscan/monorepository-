import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/auth/presentation/screens/o001_login_screen.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';

class FakeAuthRepository extends AuthRepository {
  final bool shouldFail;
  final bool isPatient;
  final String? clinicName;

  FakeAuthRepository({
    this.shouldFail = false,
    this.isPatient = true,
    this.clinicName,
  });

  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    if (shouldFail) {
      throw Exception('Credenciales inválidas o incorrectas. Intentos fallidos: 1/3.');
    }
    return {
      'access_token': 'fake_encrypted_jwt_token_abc.123.xyz',
      'refresh_token': 'fake_refresh_token_abc',
      'token_type': 'bearer',
      'dashboard_access_allowed': true,
      'user': {
        'id': '22222222-2222-2222-2222-222222222222',
        'email': email,
        'role': isPatient ? 'PATIENT' : 'DENTIST',
        'status': 'ACTIVE',
      },
      'patient': {
        'id': '33333333-3333-3333-3333-333333333333',
        'full_name': 'Anthony Loarte',
        'clinic_id': clinicName != null ? '44444444-4444-4444-4444-444444444444' : null,
        'clinic_name': clinicName,
      },
    };
  }

  @override
  Future<Map<String, dynamic>> getCurrentUser() async {
    return {
      'user': {
        'id': '22222222-2222-2222-2222-222222222222',
        'email': 'anthony@example.com',
        'role': 'PATIENT',
        'status': 'ACTIVE',
      },
      'patient': {
        'id': '33333333-3333-3333-3333-333333333333',
        'full_name': 'Anthony Loarte',
        'clinic_id': clinicName != null ? '44444444-4444-4444-4444-444444444444' : null,
        'clinic_name': clinicName,
      },
    };
  }

  @override
  Future<void> logout() async {}
}

void main() {
  group('HU0003: Patient Login & Dashboard Flutter Tests (P-001 & P-007)', () {
    testWidgets('1. P-001 Login screen renders inputs, buttons, and patient registration link',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O001LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DentiScan'), findsOneWidget);
      expect(find.text('Portal de Gestión DentiScan'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
      expect(find.text('Log In'), findsOneWidget);
      expect(find.text('Paciente Invitado / Código'), findsOneWidget);
      expect(find.text('¿Eres nuevo paciente? Regístrate aquí'), findsOneWidget);
    });

    testWidgets('2. CA2: Invalid credentials display error alert via SnackBar and inline banner',
        (WidgetTester tester) async {
      final fakeRepo = FakeAuthRepository(shouldFail: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            home: O001LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter credentials
      await tester.enterText(
        find.widgetWithText(TextField, 'correo@example.com'),
        'wrong@example.com',
      );
      await tester.enterText(
        find.byType(TextField).last,
        'WrongPassword!',
      );

      // Tap Log In
      await tester.tap(find.widgetWithText(ElevatedButton, 'Log In'));
      await tester.pumpAndSettle();

      // Verify alert with error appears (CA2)
      expect(find.textContaining('Credenciales inválidas o incorrectas'), findsWidgets);
    });


    testWidgets('3. CA1: P-007 Patient Dashboard renders greeting, health status, and action cards',
        (WidgetTester tester) async {
      final fakeRepo = FakeAuthRepository(shouldFail: false, isPatient: true);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Hola,'), findsOneWidget);
      expect(find.text('Salud Bucal: 85% Óptima'), findsOneWidget);
      expect(find.text('ACCIÓN REQUERIDA'), findsOneWidget);
      expect(find.text('Evaluación Inicial (Paso 1)'), findsOneWidget);
      expect(find.text('Ver Presupuesto S/ 150'), findsOneWidget);
      expect(find.text('Próxima Cita'), findsOneWidget);
      expect(find.text('SIN VINCULAR'), findsOneWidget);
      expect(find.text('Sin clínica vinculada'), findsOneWidget);
      expect(find.text('Mis Escaneos'), findsOneWidget);
      expect(find.text('Chat con Odontólogo General'), findsOneWidget);
      expect(find.text('Progreso de Tratamiento'), findsOneWidget);
      expect(find.text('33% Completo'), findsOneWidget);
      expect(find.text('Inicio'), findsOneWidget);
      expect(find.text('Escaneos'), findsOneWidget);
      expect(find.text('3D'), findsOneWidget);
      expect(find.text('Pagos'), findsOneWidget);
      expect(find.text('Ajustes'), findsOneWidget);
    });

    testWidgets('4. FASE 3: Tapping Mis Escaneos in P-007 shows modal indicating AI models are deferred',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Mis Escaneos
      await tester.tap(find.text('Mis Escaneos'));
      await tester.pumpAndSettle();

      // Modal appears explaining AI models deferred
      expect(find.text('Inteligencia Artificial'), findsOneWidget);
      expect(find.textContaining('YOLO / EfficientNet'), findsOneWidget);
      expect(find.text('Entendido'), findsOneWidget);

      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(find.text('Inteligencia Artificial'), findsNothing);
    });

    testWidgets('5. P-007 Patient Dashboard renders confirmed appointment when clinic is linked',
        (WidgetTester tester) async {
      final fakeRepo = FakeAuthRepository(
        shouldFail: false,
        isPatient: true,
        clinicName: 'Clínica Dental San Marcos',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('CONFIRMADA'), findsOneWidget);
      expect(find.text('Clínica Dental San Marcos'), findsOneWidget);
    });
  });
}
