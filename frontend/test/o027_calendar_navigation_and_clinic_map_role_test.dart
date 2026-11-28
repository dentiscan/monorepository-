import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/p013_patient_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/widgets/appointment_detail_modal.dart';
import 'package:frontend/features/patients/presentation/screens/p014_clinic_info_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final mockClinic = ClinicDetailModel(
    id: 'clinic-001',
    professionalId: 'dentist-001',
    name: 'Clínica Dental Controlada QA',
    address: 'Av. Las Palmeras 123',
    city: 'Huánuco',
    district: 'Huánuco',
    latitude: -9.9306,
    longitude: -76.2422,
    isActive: true,
    schedules: [],
    specialSchedules: [],
  );

  final mockUpcomingAppt = AppointmentModel(
    id: 'appt-fut-001',
    clinicId: 'clinic-001',
    patientId: 'pat-qa-001',
    patientName: 'Paciente Vinculado QA',
    dentistId: 'dentist-001',
    appointmentDate: '2026-11-20',
    startTime: '10:00:00',
    endTime: '10:30:00',
    appointmentType: 'CONTROL',
    status: 'PROGRAMADA',
    reason: 'Control clínico de evolución',
  );

  final mockPastAppt = AppointmentModel(
    id: 'appt-past-002',
    clinicId: 'clinic-001',
    patientId: 'pat-qa-001',
    patientName: 'Paciente Vinculado QA',
    dentistId: 'dentist-001',
    appointmentDate: '2026-11-09',
    startTime: '11:00:00',
    endTime: '12:00:00',
    appointmentType: 'EVALUACION',
    status: 'CANCELADA',
    reason: 'Revisión periódica',
    cancellationReason: 'Problemas de salud',
  );

  group('Prueba A y B: Información de la clínica según rol (P-014)', () {
    testWidgets('Prueba A: En modo odontólogo (isDentistView: true) oculta Tu odontólogo/a y muestra Cómo llegar', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P014ClinicInfoScreen(
              clinic: mockClinic,
              isDentistView: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('p014_directions_button')), findsOneWidget);
      expect(find.byKey(const Key('p014_view_dentist_button')), findsNothing);
      expect(find.text('Tu odontólogo/a'), findsNothing);
      expect(find.text('Cómo llegar'), findsOneWidget);
    });

    testWidgets('Prueba B: En modo paciente (isDentistView: false) muestra Cómo llegar y Tu odontólogo/a', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: P014ClinicInfoScreen(
              clinic: mockClinic,
              isDentistView: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('p014_directions_button')), findsOneWidget);
      expect(find.byKey(const Key('p014_view_dentist_button')), findsOneWidget);
      expect(find.text('Tu odontólogo/a'), findsOneWidget);
      expect(find.text('Cómo llegar'), findsOneWidget);
    });
  });

  group('Prueba C, D, E, H: Calendario del paciente (P-013) en modo odontólogo', () {
    testWidgets('Prueba C y D: P-013 carga y muestra citas del paciente con encabezado Calendario de Citas', (tester) async {
      final repo = AppointmentRepository(isTest: true);
      await tester.pumpWidget(
        MaterialApp(
          home: P013PatientAgendaScreen(
            repository: repo,
            patientId: 'pat-qa-001',
            patientName: 'Paciente Vinculado QA',
            isDentistView: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Calendario de Citas'), findsOneWidget);
      expect(find.text('Paciente Vinculado QA'), findsOneWidget);
      expect(find.byKey(const Key('patient_agenda_back_button')), findsOneWidget);
    });

    testWidgets('Prueba H: Al abrir cita vigente en modo odontólogo, muestra Reprogramar y Cancelar, NO Confirmar Cita', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppointmentDetailModal(
              appointment: mockUpcomingAppt,
              isPast: false,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('modal_reschedule_btn')), findsOneWidget);
      expect(find.byKey(const Key('modal_cancel_btn')), findsOneWidget);
      expect(find.byKey(const Key('patient_confirm_appointment_btn')), findsNothing);
      expect(find.text('Confirmar Cita'), findsNothing);
    });

    testWidgets('Prueba E: Cita histórica (isPast: true o cancelada) se abre en modo consulta sin Reprogramar ni Cancelar', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppointmentDetailModal(
              appointment: mockPastAppt,
              isPast: true,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('modal_view_clinical_profile_btn')), findsOneWidget);
      expect(find.byKey(const Key('modal_reschedule_btn')), findsNothing);
      expect(find.byKey(const Key('modal_cancel_btn')), findsNothing);
      expect(find.text('Motivo de cancelación: Problemas de salud'), findsOneWidget);
    });
  });
}
