import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/widgets/appointment_detail_modal.dart';
import 'package:frontend/features/appointments/presentation/widgets/patient_appointment_confirm_modal.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final mockProgramada = AppointmentModel(
    id: 'appt-prog-001',
    clinicId: 'clinic-qa-001',
    patientId: 'patient-qa-001',
    patientName: 'Carlos Auditor QA',
    dentistId: 'dentist-qa-001',
    appointmentDate: '2026-11-12',
    startTime: '10:00',
    endTime: '10:45',
    appointmentType: 'EVALUACION',
    status: 'PROGRAMADA',
    reason: 'Tratamiento restaurador',
    notes: 'Clínica Dental Controlada QA',
  );

  final mockConfirmada = AppointmentModel(
    id: 'appt-conf-002',
    clinicId: 'clinic-qa-001',
    patientId: 'patient-qa-001',
    patientName: 'Carlos Auditor QA',
    dentistId: 'dentist-qa-001',
    appointmentDate: '2026-11-12',
    startTime: '11:00',
    endTime: '12:00',
    appointmentType: 'TRATAMIENTO',
    status: 'CONFIRMADA',
    reason: 'Radiografía Panorámica',
    notes: 'Orden Clínica: ORD-2026-0001',
  );

  final mockCancelada = AppointmentModel(
    id: 'appt-canc-003',
    clinicId: 'clinic-qa-001',
    patientId: 'patient-qa-001',
    patientName: 'Carlos Auditor QA',
    appointmentDate: '2026-11-12',
    startTime: '14:00',
    endTime: '14:30',
    appointmentType: 'CONTROL',
    status: 'CANCELADA',
    reason: 'Control rutinario',
    cancellationReason: 'Solicitud del paciente por cruce de horarios',
  );

  group('1. Detalle de Cita del Odontólogo (O-018) — Eliminación de Confirmar Asistencia', () {
    testWidgets('1.1. No muestra el botón Confirmar Asistencia del Paciente en cita PROGRAMADA', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppointmentDetailModal(
              appointment: mockProgramada,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica que los botones clínicos existen
      expect(find.byKey(const Key('modal_view_clinical_profile_btn')), findsOneWidget);
      expect(find.byKey(const Key('modal_reschedule_btn')), findsOneWidget);
      expect(find.byKey(const Key('modal_cancel_btn')), findsOneWidget);

      // VERIFICACIÓN CRÍTICA: NO debe existir el botón de Confirmar Asistencia del Paciente
      expect(find.byKey(const Key('modal_confirm_attendance_btn')), findsNothing);
      expect(find.text('Confirmar Asistencia del Paciente'), findsNothing);
    });

    testWidgets('1.2. Muestra Marcar Consulta como Atendida únicamente en cita CONFIRMADA', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppointmentDetailModal(
              appointment: mockConfirmada,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('modal_mark_attended_btn')), findsOneWidget);
      expect(find.byKey(const Key('modal_confirm_attendance_btn')), findsNothing);
    });
  });

  group('2. Modal de Confirmación del Paciente (PatientAppointmentConfirmModal)', () {
    testWidgets('2.1. Cita PROGRAMADA muestra datos reales, botón Confirmar Cita y Volver', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAppointmentConfirmModal(
              appointment: mockProgramada,
              isPast: false,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Confirmar Cita Odontológica'), findsOneWidget);
      expect(find.text('Tratamiento restaurador'), findsOneWidget);
      expect(find.text('45 minutos'), findsOneWidget);
      expect(find.text('10:00 – 10:45'), findsOneWidget);

      // Botón Confirmar Cita y Volver presentes
      expect(find.byKey(const Key('patient_confirm_appointment_btn')), findsOneWidget);
      expect(find.byKey(const Key('patient_modal_back_btn')), findsOneWidget);
    });

    testWidgets('2.2. Confirmar Cita ejecuta la transición a CONFIRMADA', (tester) async {
      bool onConfirmedCalled = false;
      final repo = AppointmentRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAppointmentConfirmModal(
              appointment: mockProgramada,
              isPast: false,
              repository: repo,
              onConfirmed: () {
                onConfirmedCalled = true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('patient_confirm_appointment_btn')));
      await tester.pumpAndSettle();

      expect(onConfirmedCalled, isTrue);
    });

    testWidgets('2.3. Cita CONFIRMADA muestra estado y NO muestra botón Confirmar Cita', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAppointmentConfirmModal(
              appointment: mockConfirmada,
              isPast: false,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cita Confirmada'), findsOneWidget);
      expect(find.byKey(const Key('patient_confirm_appointment_btn')), findsNothing);
      expect(find.byKey(const Key('patient_modal_back_btn')), findsOneWidget);
    });

    testWidgets('2.4. Cita CANCELADA muestra motivo y NO permite confirmar', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAppointmentConfirmModal(
              appointment: mockCancelada,
              isPast: false,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cita Cancelada'), findsOneWidget);
      expect(find.textContaining('Solicitud del paciente'), findsOneWidget);
      expect(find.byKey(const Key('patient_confirm_appointment_btn')), findsNothing);
      expect(find.byKey(const Key('patient_modal_back_btn')), findsOneWidget);
    });

    testWidgets('2.5. Sesión Anterior (isPast: true) NO permite confirmar cita antigua', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAppointmentConfirmModal(
              appointment: mockProgramada,
              isPast: true,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sesión Anterior'), findsOneWidget);
      expect(find.byKey(const Key('patient_confirm_appointment_btn')), findsNothing);
      expect(find.byKey(const Key('patient_cancel_appointment_btn')), findsNothing);
      expect(find.byKey(const Key('patient_modal_back_btn')), findsOneWidget);
    });

    testWidgets('2.6. Cita cancelable muestra botón Cancelar Cita y abre modal de cancelación', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAppointmentConfirmModal(
              appointment: mockProgramada,
              isPast: false,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final cancelBtn = find.byKey(const Key('patient_cancel_appointment_btn'));
      expect(cancelBtn, findsOneWidget);

      await tester.tap(cancelBtn);
      await tester.pumpAndSettle();

      // Debe abrir el modal inferior de cancelación
      expect(find.byKey(const Key('patient_cancellation_reason_input')), findsOneWidget);
      expect(find.byKey(const Key('confirm_cancel_appointment_btn')), findsOneWidget);
      expect(find.byKey(const Key('patient_cancel_modal_back_btn')), findsOneWidget);
    });

    testWidgets('2.7. Cancelar con motivo vacío es bloqueado por validación obligatoria', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAppointmentConfirmModal(
              appointment: mockProgramada,
              isPast: false,
              repository: AppointmentRepository(isTest: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('patient_cancel_appointment_btn')));
      await tester.pumpAndSettle();

      // Intentar confirmar sin escribir motivo
      await tester.tap(find.byKey(const Key('confirm_cancel_appointment_btn')));
      await tester.pumpAndSettle();

      // Debe mostrar error de validación
      expect(find.byKey(const Key('patient_cancellation_error_text')), findsOneWidget);
      expect(find.textContaining('El motivo de cancelación es obligatorio'), findsOneWidget);
    });

    testWidgets('2.8. Cancelar con chip sugerido o texto libre ejecuta la cancelación', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      bool onCancelledCalled = false;
      final mockAppt = AppointmentModel(
        id: 'app-001',
        clinicId: 'clinic-001',
        patientId: 'pat-001',
        patientName: 'Carlos Benítez',
        appointmentDate: '2026-10-28',
        startTime: '09:00:00',
        endTime: '10:00:00',
        appointmentType: 'EVALUACION',
        status: 'PROGRAMADA',
      );

      final repo = AppointmentRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAppointmentConfirmModal(
              appointment: mockAppt,
              isPast: false,
              repository: repo,
              onCancelled: () {
                onCancelledCalled = true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('patient_cancel_appointment_btn')));
      await tester.pumpAndSettle();

      // Pulsar chip sugerido "No podré asistir"
      final chipFinder = find.byKey(const Key('cancel_suggested_chip_No_podré_asistir'));
      expect(chipFinder, findsOneWidget);
      await tester.tap(chipFinder);
      await tester.pumpAndSettle();

      // Confirmar cancelación
      await tester.tap(find.byKey(const Key('confirm_cancel_appointment_btn')));
      await tester.pumpAndSettle();

      // Debe haberse ejecutado el callback de cancelación
      expect(onCancelledCalled, isTrue);
    });
  });

  group('3. Repositorio AppointmentRepository — confirmAppointment', () {
    test('3.1. confirmAppointment actualiza correctamente el estado en mock/test', () async {
      final repo = AppointmentRepository(isTest: true);
      final updated = await repo.confirmAppointment(appointmentId: 'appt-1');
      expect(updated.status, equals('CONFIRMADA'));
    });
  });
}

