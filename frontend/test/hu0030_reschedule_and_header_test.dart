import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/o018_appointments_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/o020_schedule_appointment_screen.dart';
import 'package:frontend/features/appointments/presentation/o021_schedule_calendar_screen.dart';
import 'package:frontend/features/appointments/presentation/widgets/appointment_detail_modal.dart';

void main() {
  group('HU0030 — Reschedule Flow & O-018 Clean Header Verification', () {
    testWidgets('1. O-018 header: Settings gear icon is removed and filter button is present', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        const MaterialApp(home: O018AppointmentsAgendaScreen()),
      );
      await tester.pumpAndSettle();

      // Title must be present
      expect(find.text('Agenda Odontológica'), findsOneWidget);

      // Gear icon must NOT exist
      expect(find.byKey(const Key('o018_settings_btn')), findsNothing);

      // Filters button must exist
      expect(find.byKey(const Key('o018_filters_btn')), findsOneWidget);
    });

    testWidgets('2. AppointmentModel calculates durationMinutes accurately (15 min, 45 min, etc.)', (tester) async {
      final appt15 = AppointmentModel(
        id: 'appt-15',
        clinicId: 'clinic-1',
        patientId: 'pat-1',
        patientName: 'Test Patient',
        appointmentDate: '2026-11-10',
        startTime: '08:30:00',
        endTime: '08:45:00',
        appointmentType: 'EVALUACION',
        status: 'CONFIRMADA',
      );
      expect(appt15.durationMinutes, equals(15));

      final appt45 = AppointmentModel(
        id: 'appt-45',
        clinicId: 'clinic-1',
        patientId: 'pat-1',
        patientName: 'Test Patient',
        appointmentDate: '2026-11-10',
        startTime: '09:00:00',
        endTime: '09:45:00',
        appointmentType: 'TRATAMIENTO',
        status: 'CONFIRMADA',
      );
      expect(appt45.durationMinutes, equals(45));
    });

    testWidgets('3. O-020 in Reschedule mode preloads data, locks patient, and displays Guardar Reprogramación', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final testAppt = AppointmentModel(
        id: 'test-appt-uuid-1',
        clinicId: 'clinic-test',
        patientId: 'pat-uuid-1',
        patientName: 'Paciente Pregrabado',
        appointmentDate: '2026-11-11',
        startTime: '10:00:00',
        endTime: '10:15:00',
        appointmentType: 'EVALUACION',
        status: 'CONFIRMADA',
        reason: 'Diagnóstico dental periódico',
        notes: 'Requiere aislamiento relativo',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            isRescheduling: true,
            existingAppointmentId: testAppt.id,
            initialPatientId: testAppt.patientId,
            initialPatientName: testAppt.patientName,
            initialDate: DateTime.parse(testAppt.appointmentDate),
            initialStartTime: testAppt.startTime,
            initialEndTime: testAppt.endTime,
            initialReason: testAppt.reason,
            initialNotes: testAppt.notes,
            initialDurationMinutes: testAppt.durationMinutes,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Title in Reschedule mode
      expect(find.text('Reprogramar Cita'), findsOneWidget);
      expect(find.text('Agendar Nueva Cita'), findsNothing);

      // Patient locked
      expect(find.text('Paciente Pregrabado'), findsOneWidget);
      expect(find.text('Fijo'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);

      // Preloaded reason & notes
      expect(find.text('Diagnóstico dental periódico'), findsOneWidget);
      expect(find.text('Requiere aislamiento relativo'), findsOneWidget);

      // Preloaded duration: 15 min
      expect(find.text('15 minutos'), findsOneWidget);

      // Submit button text: Guardar Reprogramación
      expect(find.text('Guardar Reprogramación'), findsOneWidget);
      expect(find.text('Confirmar Cita'), findsNothing);
    });

    testWidgets('4. O-021 receives durationMinutes from O-020 and displays accurate duration chip', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 11),
            initialStartTime: '08:30:00',
            initialEndTime: '08:45:00',
            durationMinutes: 15,
            isRescheduling: true,
            existingAppointmentId: 'test-appt-uuid-1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify that O-021 explicitly renders "15 min / cita"
      expect(find.text('15 min / cita'), findsOneWidget);
    });

    testWidgets('5. Detail Modal "Reprogramar" navigates to O-020 in reschedule mode, preserving state', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final testAppt = AppointmentModel(
        id: 'test-appt-uuid-99',
        clinicId: 'clinic-test',
        patientId: 'pat-99',
        patientName: 'Rosa Flores',
        appointmentDate: '2026-11-12',
        startTime: '11:00:00',
        endTime: '11:15:00',
        appointmentType: 'EVALUACION',
        status: 'CONFIRMADA',
        reason: 'Revisión preventiva',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () => AppointmentDetailModal.show(ctx, appointment: testAppt),
                  child: const Text('Open Modal'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Modal
      await tester.tap(find.text('Open Modal'));
      await tester.pumpAndSettle();

      expect(find.text('Rosa Flores'), findsOneWidget);
      expect(find.byKey(const Key('modal_reschedule_btn')), findsOneWidget);

      // Tap Reprogramar
      await tester.tap(find.byKey(const Key('modal_reschedule_btn')));
      await tester.pumpAndSettle();

      // O-020 must now be open in Reschedule mode
      expect(find.text('Reprogramar Cita'), findsOneWidget);
      expect(find.text('Rosa Flores'), findsOneWidget);
      expect(find.text('15 minutos'), findsOneWidget);
      expect(find.text('Guardar Reprogramación'), findsOneWidget);
    });

    testWidgets('6. Safe navigation: Popping O-020 (back button) cancels reschedule without side effects', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      bool rescheduled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => Center(
                child: ElevatedButton(
                  onPressed: () async {
                    final res = await Navigator.of(ctx).push<bool>(
                      MaterialPageRoute(
                        builder: (_) => const O020ScheduleAppointmentScreen(
                          isRescheduling: true,
                          existingAppointmentId: 'appt-cancel-test',
                          initialPatientName: 'Paciente Cancel',
                          initialDurationMinutes: 15,
                        ),
                      ),
                    );
                    if (res == true) rescheduled = true;
                  },
                  child: const Text('Launch O020'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Launch screen
      await tester.tap(find.text('Launch O020'));
      await tester.pumpAndSettle();

      expect(find.text('Reprogramar Cita'), findsOneWidget);

      // Tap back button
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      // Back to initial screen, reschedule is still false
      expect(find.text('Launch O020'), findsOneWidget);
      expect(rescheduled, isFalse);
    });
  });
}
