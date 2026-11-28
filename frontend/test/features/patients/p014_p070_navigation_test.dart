import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p014_clinic_info_screen.dart';
import 'package:frontend/features/account/presentation/p070_dentist_public_profile_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testClinic = ClinicDetailModel(
    id: 'clinic-123',
    professionalId: 'prof-456',
    name: 'Clínica Dental Controlada QA',
    address: 'Plaza San Miguel, Lima, Perú',
    city: 'Lima',
    district: 'San Miguel',
    latitude: -12.0768,
    longitude: -77.0937,
    isActive: true,
    schedules: [
      ClinicScheduleItem(dayOfWeek: DateTime.now().weekday, openingTime: '08:00:00', closingTime: '20:00:00', isClosed: false),
    ],
    specialSchedules: [],
  );

  final testProfile = {
    'id': 'prof-456',
    'first_name': 'Valeria',
    'last_name': 'Sánchez',
    'cop_number': '45892',
    'specialty': 'Odontología General',
    'clinic_name': 'Clínica Dental Controlada QA',
    'clinic_city': 'Lima',
    'clinic_district': 'San Miguel',
    'clinic_id': 'clinic-123',
    'phone': '+51 987 654 321',
    'email': 'valeria.sanchez@dentiscan.pe',
    'phone_visible': true,
    'email_visible': true,
    'bio': 'Especialista en prevención y cuidado bucal integral.',
  };

  testWidgets('P-007 Próxima Cita muestra dos flechas independientes para Calendario y Ubicación', (tester) async {
    final router = GoRouter(
      initialLocation: '/patient/dashboard',
      routes: [
        GoRoute(
          path: '/patient/dashboard',
          builder: (context, state) => const P007PatientDashboardScreen(),
        ),
        GoRoute(
          path: '/patient/agenda',
          builder: (context, state) => const Scaffold(body: Text('DESTINO_AGENDA_P013')),
        ),
        GoRoute(
          path: '/patient/clinic-info',
          builder: (context, state) => const Scaffold(body: Text('DESTINO_CLINIC_INFO_P014')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => FakePatientAuthController()),
          patientDashboardControllerProvider.overrideWith(
            () => FakePatientDashboardController(
              const PatientDashboardState(
                appointments: [
                  {
                    'id': 'app-001',
                    'clinic_id': 'clinic-123',
                    'appointment_date': '2026-11-20',
                    'start_time': '10:00:00',
                    'reason': 'Profilaxis y evaluación',
                    'clinic_address': 'Plaza San Miguel, Lima, Perú',
                    'status': 'CONFIRMADA',
                  },
                ],
              ),
            ),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Verificar presencia de tarjeta superior y ambas filas
    expect(find.byKey(const Key('p007_upcoming_appointment_calendar_tap')), findsOneWidget);
    expect(find.byKey(const Key('p007_upcoming_appointment_clinic_tap')), findsOneWidget);

    // 2. Verificar que existan los dos chevrons
    expect(find.byKey(const Key('p007_upcoming_calendar_chevron')), findsOneWidget);
    expect(find.byKey(const Key('p007_upcoming_clinic_chevron')), findsOneWidget);

    // 3. Probar Tap en fila superior -> abre P-013 Agenda
    await tester.tap(find.byKey(const Key('p007_upcoming_appointment_calendar_tap')));
    await tester.pumpAndSettle();
    expect(find.text('DESTINO_AGENDA_P013'), findsOneWidget);
  });

  testWidgets('P-007 Tap en fila de ubicación abre P-014 Información de la Clínica', (tester) async {
    final router = GoRouter(
      initialLocation: '/patient/dashboard',
      routes: [
        GoRoute(
          path: '/patient/dashboard',
          builder: (context, state) => const P007PatientDashboardScreen(),
        ),
        GoRoute(
          path: '/patient/agenda',
          builder: (context, state) => const Scaffold(body: Text('DESTINO_AGENDA_P013')),
        ),
        GoRoute(
          path: '/patient/clinic-info',
          builder: (context, state) => const Scaffold(body: Text('DESTINO_CLINIC_INFO_P014')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => FakePatientAuthController()),
          patientDashboardControllerProvider.overrideWith(
            () => FakePatientDashboardController(
              const PatientDashboardState(
                appointments: [
                  {
                    'id': 'app-001',
                    'clinic_id': 'clinic-123',
                    'appointment_date': '2026-11-20',
                    'start_time': '10:00:00',
                    'reason': 'Profilaxis y evaluación',
                    'clinic_address': 'Plaza San Miguel, Lima, Perú',
                    'status': 'CONFIRMADA',
                  },
                ],
              ),
            ),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Tap en fila de ubicación
    await tester.tap(find.byKey(const Key('p007_upcoming_appointment_clinic_tap')));
    await tester.pumpAndSettle();
    expect(find.text('DESTINO_CLINIC_INFO_P014'), findsOneWidget);
  });

  testWidgets('P-014 muestra detalles de clínica, estado en vivo, y botón Tu odontólogo', (tester) async {
    final router = GoRouter(
      initialLocation: '/patient/clinic-info',
      routes: [
        GoRoute(
          path: '/patient/clinic-info',
          builder: (context, state) => P014ClinicInfoScreen(
            clinic: testClinic,
          ),
        ),
        GoRoute(
          path: '/patient/dentist-profile',
          builder: (context, state) => const Scaffold(body: Text('DESTINO_DENTIST_PROFILE_P070')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => FakePatientAuthController()),
        ],
        child: MaterialApp.router(
          routerConfig: router,
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verificaciones de contenido P-014
    expect(find.text('Información de la clínica'), findsOneWidget);
    expect(find.text('Clínica Dental Controlada QA'), findsOneWidget);
    expect(find.byKey(const Key('p014_clinic_map')), findsOneWidget);
    expect(find.byKey(const Key('p014_status_badge')), findsOneWidget);
    expect(find.byKey(const Key('p014_directions_button')), findsOneWidget);
    expect(find.byKey(const Key('p014_view_dentist_button')), findsOneWidget);

    // Tap en «Tu odontólogo/a» -> P-070
    await tester.tap(find.byKey(const Key('p014_view_dentist_button')));
    await tester.pumpAndSettle();
    expect(find.text('DESTINO_DENTIST_PROFILE_P070'), findsOneWidget);
  });

  testWidgets('P-070 Modo Paciente muestra datos públicos y botones Ver clínica y Abrir chat', (tester) async {
    final router = GoRouter(
      initialLocation: '/patient/dentist-profile',
      routes: [
        GoRoute(
          path: '/patient/dentist-profile',
          builder: (context, state) => P070DentistPublicProfileScreen(
            profileData: testProfile,
            isDentistPreview: false,
          ),
        ),
        GoRoute(
          path: '/patient/clinic-info',
          builder: (context, state) => const Scaffold(body: Text('DESTINO_CLINIC_INFO_P014')),
        ),
        GoRoute(
          path: '/chat/:patientId',
          builder: (context, state) => const Scaffold(body: Text('DESTINO_CHAT_P016')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => FakePatientAuthController()),
        ],
        child: MaterialApp.router(
          routerConfig: router,
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verificaciones P-070
    expect(find.text('Tu odontóloga'), findsOneWidget);
    expect(find.text('Clínica Dental Controlada QA'), findsOneWidget);
    expect(find.text('Dra. Valeria Sánchez'), findsOneWidget);
    expect(find.byKey(const Key('p070_view_clinic_button')), findsOneWidget);
    expect(find.byKey(const Key('p070_open_chat_button')), findsOneWidget);

    // Scroll down to ensure buttons are visible and tap en «Ver clínica»
    await tester.ensureVisible(find.byKey(const Key('p070_view_clinic_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('p070_view_clinic_button')));
    await tester.pumpAndSettle();
    expect(find.text('DESTINO_CLINIC_INFO_P014'), findsOneWidget);
  });

  testWidgets('P-070 Modo Vista Previa Odontólogo muestra banner de vista previa y botón Volver', (tester) async {
    final router = GoRouter(
      initialLocation: '/dentist/public-profile',
      routes: [
        GoRoute(
          path: '/dentist/public-profile',
          builder: (context, state) => P070DentistPublicProfileScreen(
            profileData: testProfile,
            isDentistPreview: true,
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => FakeDentistAuthController()),
        ],
        child: MaterialApp.router(
          routerConfig: router,
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verificaciones modo vista previa
    expect(find.text('Vista previa pública · Perfil verificado'), findsOneWidget);
    expect(find.byKey(const Key('p070_return_to_o127_button')), findsOneWidget);
    expect(find.byKey(const Key('p070_view_clinic_button')), findsNothing);
  });
}

class FakePatientAuthController extends AuthController {
  @override
  AuthState build() {
    return const AuthState(
      isAuthenticated: true,
      userData: {
        'role': 'PATIENT',
        'patient': {
          'id': 'patient-uuid-1',
          'full_name': 'Paciente QA',
          'clinic_id': 'clinic-123',
          'clinic_name': 'Clínica Dental Controlada QA',
        },
      },
    );
  }
}

class FakeDentistAuthController extends AuthController {
  @override
  AuthState build() {
    return const AuthState(
      isAuthenticated: true,
      userData: {
        'role': 'DENTIST',
        'professional': {
          'first_name': 'Carlos',
          'last_name': 'Paredes',
          'cop_number': '68317',
        },
        'clinic': {
          'id': 'clinic-123',
          'name': 'Clínica Dental Controlada QA',
        },
      },
    );
  }
}

class FakePatientDashboardController extends PatientDashboardController {
  final PatientDashboardState _initialState;
  FakePatientDashboardController(this._initialState);

  @override
  PatientDashboardState build() {
    return _initialState;
  }
}
