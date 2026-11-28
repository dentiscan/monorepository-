import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p084_patient_register_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p033_patient_welcome_screen.dart';
import 'package:frontend/features/registration_patient/data/patient_registration_repository.dart';


class FakePatientRegistrationRepository implements PatientRegistrationRepository {
  final bool shouldFailDuplicate;

  FakePatientRegistrationRepository({this.shouldFailDuplicate = false});

  @override
  Future<Map<String, dynamic>> registerPatient({
    required String fullName,
    String? firstName,
    String? lastName,
    required String email,
    required String password,
    String? phone,
    String? clinicId,
    String? clinicName,
    required bool consentAccepted,
    String consentVersion = '1.0',
    String? invitationCode,
  }) async {
    if (shouldFailDuplicate) {
      throw Exception('Correo ya registrado');
    }
    return {
      'status': 'success',
      'email': email,
      'role': 'PATIENT',
      'access_token': 'fake_jwt_token_123',
      'refresh_token': 'fake_refresh_token_123',
      'patient': {
        'full_name': fullName,
        'clinic_id': clinicId,
        'clinic_name': clinicName,
        'consent_accepted': true,
      },
      'user': {
        'id': '11111111-1111-1111-1111-111111111111',
        'email': email,
        'role': 'PATIENT',
      },
    };
  }

  @override
  Future<Map<String, dynamic>> validateInvitationCode(String code) async {
    return {
      'valid': true,
      'clinic_id': 'clinic-test-123',
      'clinic_name': 'Clínica Dental San Marcos',
      'code_type': 'SHARED',
    };
  }
}

void main() {
  group('HU0001: Patient Registration Flutter Widget Tests (P-084, P-036, P-033)', () {
    testWidgets('1. P-084 renders title, fields, and disclaimer correctly',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: P084PatientRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Crear mi cuenta'), findsOneWidget);
      expect(find.text('Registro de Paciente · DentiScan'), findsOneWidget);
      expect(find.text('Nombre'), findsOneWidget);
      expect(find.text('Correo'), findsOneWidget);
      expect(find.text('Teléfono'), findsOneWidget);
      expect(find.text('Contraseña'), findsOneWidget);
      expect(find.text('Volver'), findsOneWidget);
      expect(find.text('DentiScan'), findsOneWidget);
      expect(find.text('Ya tengo cuenta'), findsOneWidget);
    });

    testWidgets('2. CA2: Checkbox unchecked -> Register button is disabled with warning banner',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: P084PatientRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Warning banner must be present
      expect(
        find.text('Acepte el consentimiento informado para habilitar el registro.'),
        findsOneWidget,
      );

      // Register button must be disabled
      final buttonFinder = find.widgetWithText(ElevatedButton, 'Crear cuenta');
      expect(buttonFinder, findsOneWidget);
      final elevatedButton = tester.widget<ElevatedButton>(buttonFinder);
      expect(elevatedButton.onPressed, isNull);
    });

    testWidgets('3. CA1: Checking consent enables the register button (P-036 state)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: P084PatientRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Checkbox is initially unchecked
      final checkboxFinder = find.byType(Checkbox);
      expect(checkboxFinder, findsOneWidget);
      expect(tester.widget<Checkbox>(checkboxFinder).value, isFalse);

      // Tap checkbox to accept terms
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();

      // Now checkbox is checked and warning is gone
      expect(tester.widget<Checkbox>(checkboxFinder).value, isTrue);
      expect(
        find.text('Acepte el consentimiento informado para habilitar el registro.'),
        findsNothing,
      );

      // Register button is now enabled
      final buttonFinder = find.widgetWithText(ElevatedButton, 'Crear cuenta');
      final elevatedButton = tester.widget<ElevatedButton>(buttonFinder);
      expect(elevatedButton.onPressed, isNotNull);
    });

    testWidgets('4. CA4: P-033 Welcome Screen renders success badge, patient details and action buttons',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: P033PatientWelcomeScreen(
            patientName: 'Anthony Loarte',
            clinicName: 'Toñodent · Huánuco',
            email: 'anthony@example.com',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bienvenido a DentiScan'), findsOneWidget);
      expect(find.text('DENTISCAN · PACIENTE'), findsOneWidget);
      expect(find.text('Tu cuenta se creó\ncorrectamente'), findsOneWidget);
      expect(find.text('Anthony Loarte'), findsOneWidget);
      expect(find.text('Toñodent · Huánuco'), findsOneWidget);
      expect(find.text('Empezar evaluación'), findsOneWidget);
      expect(find.text('Ir al inicio'), findsOneWidget);
    });

    testWidgets('5. P-033 Welcome Screen shows unlinked status when clinicName is null',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: P033PatientWelcomeScreen(
            patientName: 'Carlos Paciente',
            clinicName: null,
            email: 'carlos@example.com',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Carlos Paciente'), findsOneWidget);
      expect(find.text('Sin clínica vinculada (Pendiente de código o QR)'), findsOneWidget);
    });
  });
}
