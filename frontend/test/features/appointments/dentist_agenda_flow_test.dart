import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/o018_appointments_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/o019_agenda_filters_screen.dart';
import 'package:frontend/features/appointments/presentation/o020_schedule_appointment_screen.dart';
import 'package:frontend/features/appointments/presentation/o021_schedule_calendar_screen.dart';
import 'package:frontend/features/appointments/presentation/o077_schedule_conflict_screen.dart';
import 'package:frontend/features/appointments/presentation/o116_appointment_success_screen.dart';
import 'package:frontend/features/appointments/presentation/o117_cancel_appointment_dialog.dart';
import 'package:frontend/features/appointments/presentation/o118_appointment_cancelled_screen.dart';
import 'package:frontend/features/appointments/presentation/widgets/appointment_detail_modal.dart';
import 'package:frontend/core/widgets/dentist_bottom_nav_bar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Agenda del Odontólogo — 12 Diseños Figma O-018 a O-022', () {
    final testDate = DateTime(2026, 10, 28);
    final today = DateTime.now();

    testWidgets('Escenario A1: O-018 renders dynamic date, live hour indicator and bottom nav', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(
            initialDate: today,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica título principal de agenda
      expect(find.text('Agenda Odontológica'), findsOneWidget);

      // Verifica línea de hora actual
      expect(find.textContaining('Hora actual en consultorio'), findsOneWidget);

      // Verifica Bottom Navigation Bar persistente en pestaña Agenda (índice 1)
      expect(find.byType(DentistBottomNavBar), findsOneWidget);

      // Verifica Floating Action Button para nueva cita
      expect(find.byKey(const Key('o018_fab_add_appointment')), findsOneWidget);
    });

    testWidgets('Escenario A2: O-018 renders appointment cards and date navigation', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(
            initialDate: testDate,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Botón Volver a Hoy aparece porque testDate != hoy
      expect(find.text('Volver a Hoy'), findsOneWidget);

      // Pacientes cargados en testDate
      expect(find.text('Carlos Benítez'), findsOneWidget);
      expect(find.text('Elena Rosales'), findsOneWidget);
      expect(find.text('Mauricio Solano'), findsOneWidget);

      // Botones «Ver» en cada tarjeta de cita
      expect(find.text('Ver'), findsNWidgets(3));

      // Navegación de fecha (día siguiente)
      await tester.tap(find.byKey(const Key('o018_next_day_btn')));
      await tester.pumpAndSettle();

      // Vuelve a hoy al pulsar 'Volver a Hoy'
      await tester.tap(find.text('Volver a Hoy'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hora actual en consultorio'), findsOneWidget);
    });

    testWidgets('Escenario B: O-019 Filtros de Agenda en 3 secciones estrictas con limpiar y aplicar', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      AgendaFilters? appliedFilters;

      await tester.pumpWidget(
        MaterialApp(
          home: O019AgendaFiltersScreen(
            initialFilters: AgendaFilters(
              appointmentType: 'TRATAMIENTO',
              status: 'CONFIRMADA',
              timeBlock: 'TARDE',
            ),
            onApply: (filters) => appliedFilters = filters,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 3 Secciones de Figma O-019
      expect(find.text('Tipo de Atención'), findsOneWidget);
      expect(find.text('Estado de Cita'), findsOneWidget);
      expect(find.text('Bloque Horario'), findsOneWidget);

      // Botón Limpiar restablece todo
      await tester.tap(find.byKey(const Key('o019_clear_all_btn')));
      await tester.pumpAndSettle();

      // Aplicar filtros
      await tester.tap(find.byKey(const Key('o019_apply_filters_btn')));
      await tester.pumpAndSettle();

      expect(appliedFilters, isNotNull);
      expect(appliedFilters!.appointmentType, isNull);
      expect(appliedFilters!.status, isNull);
      expect(appliedFilters!.timeBlock, isNull);
    });

    testWidgets('Escenario C: O-020 Agendar Nueva Cita with preselected patient and duration switcher', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            initialPatientId: 'pat-10-linked',
            initialPatientName: 'prueba10 prueba10',
            initialDate: testDate,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica paciente preseleccionado
      expect(find.text('prueba10 prueba10'), findsOneWidget);
      expect(find.text('ID: pat-10-linked'), findsOneWidget);

      // Campo de motivo con autocompletado y búsqueda
      expect(find.byKey(const Key('o020_reason_input')), findsOneWidget);
      expect(find.text('Motivo de la Cita'), findsOneWidget);

      // Escribir motivo 'endo' y comprobar sugerencias
      await tester.enterText(find.byKey(const Key('o020_reason_input')), 'endo');
      await tester.pumpAndSettle();
      expect(find.text('Endodoncia unirradicular'), findsOneWidget);

      // Tocar sugerencia
      await tester.tap(find.text('Endodoncia unirradicular'));
      await tester.pumpAndSettle();
      expect(find.text('Endodoncia unirradicular'), findsOneWidget);

      // Selector de duración clínica en lista desplegable
      expect(find.byKey(const Key('o020_duration_dropdown')), findsOneWidget);
      expect(find.text('30 minutos'), findsWidgets);

      // Carrusel de Fecha y botón Mes · Año
      expect(find.text('Fecha'), findsOneWidget);
      expect(find.byKey(const Key('o020_open_calendar_month_btn')), findsOneWidget);

      // Horarios Disponibles calculados dinámicamente
      expect(find.text('Horarios Disponibles'), findsOneWidget);

      // Botón confirmar cita existe
      expect(find.byKey(const Key('o020_submit_appointment_btn')), findsOneWidget);
    });

    testWidgets('Escenario D: O-021 Calendario de Horarios slots and collision rendering', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: testDate,
            initialStartTime: '11:00',
            initialEndTime: '12:00',
            durationMinutes: 60,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica encabezado de calendario
      expect(find.text('Calendario de Horarios'), findsOneWidget);
      expect(find.textContaining('Horarios'), findsWidgets);

      // Verifica bloques horarios
      expect(find.text('08:00'), findsOneWidget);
      expect(find.text('10:00'), findsOneWidget);
      expect(find.text('Confirmar Fecha y Hora'), findsOneWidget);
    });

    testWidgets('Escenario E: O-077 Horario no disponible conflict screen with reschedule action', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O077ScheduleConflictScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            requestedDate: testDate,
            requestedStartTime: '09:00',
            requestedEndTime: '10:00',
            conflictMessage: 'Conflicto: Ya existe una cita activa en este intervalo',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica mensaje y detalles del conflicto
      expect(find.text('Horario no disponible'), findsOneWidget);
      expect(find.text('Carlos Benítez'), findsOneWidget);
      expect(find.text('09:00 - 10:00'), findsOneWidget);

      // Botones de acción
      expect(find.byKey(const Key('choose_other_time_btn')), findsOneWidget);
      expect(find.byKey(const Key('back_to_form_btn')), findsOneWidget);
    });

    testWidgets('Escenario F: O-116 Cita Registrada displays full confirmation and actions', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final testApp = AppointmentModel(
        id: 'app-999',
        clinicId: 'clinic-001',
        patientId: 'pat-10',
        patientName: 'prueba10 prueba10',
        appointmentDate: '2026-10-28',
        startTime: '10:00:00',
        endTime: '11:00:00',
        appointmentType: 'EVALUACION',
        status: 'PROGRAMADA',
        reason: 'Revisión periódica',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O116AppointmentSuccessScreen(
            appointment: testApp,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pantalla de éxito O-116
      expect(find.text('¡Cita Registrada!'), findsOneWidget);
      expect(find.text('prueba10 prueba10'), findsOneWidget);
      expect(find.text('10:00 - 11:00'), findsOneWidget);
      expect(find.text('PROGRAMADA'), findsOneWidget);

      // Acciones O-116
      expect(find.byKey(const Key('o116_view_agenda_btn')), findsOneWidget);
      expect(find.byKey(const Key('o116_reschedule_btn')), findsOneWidget);
      expect(find.byKey(const Key('o116_cancel_btn')), findsOneWidget);
    });

    testWidgets('Escenario G: Appointment Detail Modal, O-117 Cancel Dialog and O-118 Cancelled Screen', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final testApp = AppointmentModel(
        id: 'app-100',
        clinicId: 'clinic-001',
        patientId: 'pat-10',
        patientName: 'prueba10 prueba10',
        appointmentDate: '2026-10-28',
        startTime: '14:00:00',
        endTime: '15:00:00',
        appointmentType: 'TRATAMIENTO',
        status: 'PROGRAMADA',
        reason: 'Curación de caries',
      );

      // 1. Probar AppointmentDetailModal
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppointmentDetailModal(
              appointment: testApp,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('prueba10 prueba10'), findsOneWidget);
      expect(find.text('Ver Perfil Clínico (O-022)'), findsOneWidget);
      expect(find.byKey(const Key('modal_reschedule_btn')), findsOneWidget);
      expect(find.byKey(const Key('modal_cancel_btn')), findsOneWidget);

      // 2. Probar O-117 Cancel Appointment Dialog
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O117CancelAppointmentDialog(
              appointment: testApp,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('¿Cancelar Cita Médica?'), findsOneWidget);
      expect(find.text('Conservar cita'), findsOneWidget);
      expect(find.text('Sí, cancelar cita'), findsOneWidget);

      // 3. Probar O-118 Cancelled Result Screen
      await tester.pumpWidget(
        MaterialApp(
          home: O118AppointmentCancelledScreen(
            appointment: testApp,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cita Cancelada'), findsOneWidget);
      expect(find.text('Volver a Agenda'), findsOneWidget);
      expect(find.text('Agendar otra cita'), findsOneWidget);
    });

    testWidgets('Escenario H: O-018 tapping card opens AppointmentDetailModal', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(
            initialDate: testDate,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar 'Ver' en la cita de Carlos Benítez
      await tester.tap(find.byKey(const Key('view_appointment_btn_app-001')));
      await tester.pumpAndSettle();

      // Se despliega el modal de detalle
      expect(find.text('Ver Perfil Clínico (O-022)'), findsOneWidget);
      expect(find.byKey(const Key('modal_reschedule_btn')), findsOneWidget);
      expect(find.byKey(const Key('modal_confirm_attendance_btn')), findsOneWidget);
    });
  });
}
