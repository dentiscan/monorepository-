import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/account/presentation/p031_patient_edit_profile_screen.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/auth/presentation/screens/p077_session_closed_screen.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/finances/presentation/p025_link_yape_screen.dart';
import 'package:frontend/features/finances/presentation/p026_add_card_screen.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p032_privacy_policy_screen.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';

class MockPatientAuthRepo extends AuthRepository {
  @override
  Future<Map<String, dynamic>> getCurrentUser() async {
    return {
      'user': {
        'id': 'test-user-id',
        'email': 'paciente.demo.2e00@dentiscan.pe',
        'role': 'PATIENT',
        'status': 'ACTIVE',
      },
      'patient': {
        'id': 'test-patient-id',
        'full_name': 'Carlos Mendoza Prado',
        'clinic_id': 'clinic-1',
        'clinic_name': 'Clínica Dental DentiScan Central',
      },
    };
  }

  @override
  Future<Map<String, dynamic>> updatePreferences({
    String? themeMode,
    bool? pushNotifications,
    bool? appointmentReminders,
  }) async {
    return {'status': 'success'};
  }

  @override
  Future<Map<String, dynamic>> resetPreferences() async {
    return {'status': 'success'};
  }
}

void main() {
  group('Flujo de Ajustes del Paciente - 9 Nodos Figma', () {
    setUp(() {
      PatientPaymentRepository.setTestMode(true);
      PatientPaymentRepository.setMockState(
        card: PatientPaymentMethod(
          id: 'card-mock-1',
          type: 'TARJETA',
          brand: 'Visa',
          lastFour: '4242',
          holder: 'Carlos Mendoza Prado',
        ),
        yape: PatientPaymentMethod(
          id: 'yape-mock-1',
          type: 'YAPE',
          phoneNumber: '987 654 321',
          subtype: 'Autopago',
        ),
      );
    });

    testWidgets('1. P-030 Mis Ajustes renders profile, payment methods, switches and icon containers', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final mockRepo = MockPatientAuthRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tap tab 4 (Ajustes)
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      // Verify P-030 header & profile
      expect(find.text('Mis Ajustes'), findsOneWidget);
      expect(find.text('Carlos Mendoza Prado'), findsWidgets);
      expect(find.byKey(const Key('p030_edit_profile_button')), findsOneWidget);

      // Verify Informacion Personal with icons
      expect(find.text('INFORMACIÓN PERSONAL'), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsWidgets);
      expect(find.byIcon(Icons.phone_outlined), findsWidgets);

      // Verify Metodos de pago
      expect(find.text('MÉTODOS DE PAGO'), findsOneWidget);
      expect(find.byKey(const Key('p030_card_payment_tile')), findsOneWidget);
      expect(find.byKey(const Key('p030_yape_payment_tile')), findsOneWidget);
      expect(find.byKey(const Key('p030_add_payment_method_button')), findsOneWidget);

      // Verify Notificaciones
      expect(find.text('NOTIFICACIONES'), findsOneWidget);
      expect(find.byKey(const Key('p030_switch_appointment_reminders')), findsOneWidget);
      expect(find.byKey(const Key('p030_switch_treatment_updates')), findsOneWidget);

      // Verify Apariencia
      expect(find.text('APARIENCIA'), findsOneWidget);
      expect(find.byKey(const Key('p030_switch_dark_mode')), findsOneWidget);
      expect(find.byKey(const Key('p030_privacy_policy_tile')), findsOneWidget);

      // Verify Buttons
      expect(find.byKey(const Key('p030_reset_preferences_button')), findsOneWidget);
      expect(find.byKey(const Key('p007_settings_logout_button')), findsOneWidget);
    });

    testWidgets('2. P-080: Notificaciones desactivadas state updates live', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final mockRepo = MockPatientAuthRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      // Initially reminders are active
      expect(find.text('Recordatorios activos para tus citas'), findsOneWidget);

      // Find switch widget and toggle
      final switchFinder = find.descendant(
        of: find.byKey(const Key('p030_switch_appointment_reminders')),
        matching: find.byType(Switch),
      );
      await tester.ensureVisible(switchFinder);
      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      // Now P-080 state is active
      expect(find.text('Recordatorios desactivados'), findsOneWidget);
    });

    testWidgets('3. P-079: Modo oscuro toggles successfully', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final mockRepo = MockPatientAuthRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      expect(find.text('Tema claro estándar'), findsOneWidget);

      // Find switch widget and toggle
      final darkSwitchFinder = find.descendant(
        of: find.byKey(const Key('p030_switch_dark_mode')),
        matching: find.byType(Switch),
      );
      await tester.ensureVisible(darkSwitchFinder);
      await tester.tap(darkSwitchFinder);
      await tester.pumpAndSettle();

      expect(find.text('Tema oscuro activado'), findsOneWidget);
    });

    testWidgets('4. P-031: Editar Perfil renders form and separates Nombre and Apellido', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 900));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => FakeAuthController(
              AuthState(
                isAuthenticated: true,
                userData: {
                  'patient': {
                    'first_name': 'Alex',
                    'last_name': 'López',
                    'full_name': 'Alex López',
                    'email': 'paciente.demo.2e00@dentiscan.pe',
                    'phone': '+51 987 654 321',
                  },
                },
              ),
            )),
          ],
          child: const MaterialApp(
            home: P031PatientEditProfileScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Editar Perfil'), findsOneWidget);
      expect(find.byKey(const Key('p031_first_name_field')), findsOneWidget);
      expect(find.byKey(const Key('p031_last_name_field')), findsOneWidget);
      expect(find.byKey(const Key('p031_email_field')), findsOneWidget);
      expect(find.byKey(const Key('p031_phone_field')), findsOneWidget);
      expect(find.byKey(const Key('p031_save_button')), findsOneWidget);
      expect(find.byKey(const Key('p031_camera_icon_button')), findsOneWidget);
      expect(find.byKey(const Key('p031_change_photo_button')), findsOneWidget);
    });

    testWidgets('5. P-026: Agregar Tarjeta renders card preview and form', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 900));

      await tester.pumpWidget(
        const MaterialApp(
          home: P026AddCardScreen(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Agregar Tarjeta'), findsOneWidget);
      expect(find.text('VISA'), findsOneWidget);
      expect(find.byKey(const Key('p026_card_holder_field')), findsOneWidget);
      expect(find.byKey(const Key('p026_card_number_field')), findsOneWidget);
      expect(find.byKey(const Key('p026_expiry_field')), findsOneWidget);
      expect(find.byKey(const Key('p026_cvv_field')), findsOneWidget);
      expect(find.byKey(const Key('p026_save_card_button')), findsOneWidget);
    });

    testWidgets('6. P-025: Vincular Yape renders Yape banner, steps and form', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 900));

      await tester.pumpWidget(
        const MaterialApp(
          home: P025LinkYapeScreen(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Vincular Yape'), findsOneWidget);
      expect(find.text('Autopago con Yape'), findsOneWidget);
      expect(find.text('¿CÓMO OBTENGO MI CÓDIGO DE APROBACIÓN?'), findsOneWidget);
      expect(find.byKey(const Key('p025_yape_phone_field')), findsOneWidget);
      expect(find.byKey(const Key('p025_yape_code_field')), findsOneWidget);
      expect(find.byKey(const Key('p025_link_yape_button')), findsOneWidget);
    });

    testWidgets('7. P-032: Política de Privacidad renders Ley 29733 banner', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 900));

      await tester.pumpWidget(
        const MaterialApp(
          home: P032PrivacyPolicyScreen(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Política de Privacidad'), findsOneWidget);
      expect(find.textContaining('Ley N° 29733'), findsWidgets);
    });

    testWidgets('8. P-077: Sesión Cerrada renders Acceso Protegido and login button', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 900));

      await tester.pumpWidget(
        const MaterialApp(
          home: P077SessionClosedScreen(),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Sesión cerrada'), findsOneWidget);
      expect(find.text('Acceso protegido'), findsOneWidget);
      expect(find.byKey(const Key('p077_login_button')), findsOneWidget);
    });

    testWidgets('9. PO Rule: Restablecer preferencias turns ALL THREE switches to OFF (false)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final mockRepo = MockPatientAuthRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      // Ensure Modo Oscuro is toggled ON first so we can verify it turns OFF
      final darkSwitchFinder = find.descendant(
        of: find.byKey(const Key('p030_switch_dark_mode')),
        matching: find.byType(Switch),
      );
      await tester.ensureVisible(darkSwitchFinder);
      if (!tester.widget<Switch>(darkSwitchFinder).value) {
        await tester.tap(darkSwitchFinder);
        await tester.pumpAndSettle();
      }
      expect(tester.widget<Switch>(darkSwitchFinder).value, isTrue);

      // Also ensure appointment reminders and treatment updates are ON
      final apptSwitchFinder = find.descendant(
        of: find.byKey(const Key('p030_switch_appointment_reminders')),
        matching: find.byType(Switch),
      );
      await tester.ensureVisible(apptSwitchFinder);
      if (!tester.widget<Switch>(apptSwitchFinder).value) {
        await tester.tap(apptSwitchFinder);
        await tester.pumpAndSettle();
      }

      final treatSwitchFinder = find.descendant(
        of: find.byKey(const Key('p030_switch_treatment_updates')),
        matching: find.byType(Switch),
      );
      await tester.ensureVisible(treatSwitchFinder);
      if (!tester.widget<Switch>(treatSwitchFinder).value) {
        await tester.tap(treatSwitchFinder);
        await tester.pumpAndSettle();
      }

      // Now tap "Restablecer preferencias"
      final resetBtnFinder = find.byKey(const Key('p030_reset_preferences_button'));
      await tester.ensureVisible(resetBtnFinder);
      await tester.tap(resetBtnFinder);
      await tester.pumpAndSettle();

      // Verify all 3 switches are OFF (false)
      final apptSwitch = tester.widget<Switch>(apptSwitchFinder);
      expect(apptSwitch.value, isFalse);

      final treatSwitch = tester.widget<Switch>(treatSwitchFinder);
      expect(treatSwitch.value, isFalse);

      final darkSwitch = tester.widget<Switch>(darkSwitchFinder);
      expect(darkSwitch.value, isFalse);

      // Verify theme returned to light
      expect(find.text('Tema claro estándar'), findsOneWidget);
    });

    testWidgets('10. Independence: Toggling Recordatorios does not affect Tratamiento and vice versa', (tester) async {
      await tester.binding.setSurfaceSize(const Size(500, 1600));

      final mockRepo = MockPatientAuthRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      final apptSwitchFinder = find.descendant(
        of: find.byKey(const Key('p030_switch_appointment_reminders')),
        matching: find.byType(Switch),
      );
      final treatSwitchFinder = find.descendant(
        of: find.byKey(const Key('p030_switch_treatment_updates')),
        matching: find.byType(Switch),
      );

      // Ensure both are ON initially
      await tester.ensureVisible(apptSwitchFinder);
      if (!tester.widget<Switch>(apptSwitchFinder).value) {
        await tester.tap(apptSwitchFinder);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(treatSwitchFinder);
      if (!tester.widget<Switch>(treatSwitchFinder).value) {
        await tester.tap(treatSwitchFinder);
        await tester.pumpAndSettle();
      }

      // Both initially true
      expect(tester.widget<Switch>(apptSwitchFinder).value, isTrue);
      expect(tester.widget<Switch>(treatSwitchFinder).value, isTrue);

      // Toggle appointment reminders to false
      await tester.ensureVisible(apptSwitchFinder);
      await tester.tap(apptSwitchFinder);
      await tester.pumpAndSettle();

      // Appointment reminders is false, but treatment updates MUST remain true
      expect(tester.widget<Switch>(apptSwitchFinder).value, isFalse);
      expect(tester.widget<Switch>(treatSwitchFinder).value, isTrue);

      // Toggle treatment updates to false
      await tester.ensureVisible(treatSwitchFinder);
      await tester.tap(treatSwitchFinder);
      await tester.pumpAndSettle();

      // Both now false
      expect(tester.widget<Switch>(apptSwitchFinder).value, isFalse);
      expect(tester.widget<Switch>(treatSwitchFinder).value, isFalse);

      // Toggle appointment reminders back to true
      await tester.tap(apptSwitchFinder);
      await tester.pumpAndSettle();

      // Appointment reminders is true, treatment updates remains false
      expect(tester.widget<Switch>(apptSwitchFinder).value, isTrue);
      expect(tester.widget<Switch>(treatSwitchFinder).value, isFalse);
    });
  });
}

class FakeAuthController extends AuthController {
  final AuthState _initialState;
  FakeAuthController(this._initialState);

  @override
  AuthState build() => _initialState;

  @override
  Future<Map<String, dynamic>> updatePatientProfile({
    String? firstName,
    String? lastName,
    String? fullName,
    String? phone,
  }) async {
    final effectiveFull = (firstName != null && lastName != null)
        ? '$firstName $lastName'.trim()
        : (fullName ?? 'Alex López');
    state = state.copyWith(
      userData: {
        'patient': {
          'first_name': firstName ?? 'Alex',
          'last_name': lastName ?? 'López',
          'full_name': effectiveFull,
          'phone': phone ?? '+51 987 654 321',
        },
      },
    );
    return {'success': true};
  }
}
