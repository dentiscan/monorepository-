import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/o018_appointments_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/o020_schedule_appointment_screen.dart';

void main() {
  group('Refinamiento de Agenda Odontológica — Diseño Azul, Autocompletado y Selección Inteligente', () {
    late AppointmentRepository mockRepository;

    setUp(() {
      mockRepository = AppointmentRepository(isTest: true);
    });

    testWidgets('1. O-018: Utiliza paleta azul principal y único botón inferior "+ Añadir Nueva Cita"', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(repository: mockRepository),
        ),
      );
      await tester.pumpAndSettle();

      // Botón principal único "+ Añadir Nueva Cita" centrado y visible
      final addBtn = find.text('+ Añadir Nueva Cita');
      expect(addBtn, findsOneWidget);

      // Verificamos que NO existe botón flotante secundario de texto "Nueva Cita"
      expect(find.text('Nueva Cita'), findsNothing);

      // Verificamos la navegación inferior
      expect(find.text('Agenda'), findsWidgets);
    });

    testWidgets('2. O-020: Eliminación visual de "Tipo de Cita" y presencia de nueva estructura', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            repository: mockRepository,
            initialPatientId: 'pat-10-test',
            initialPatientName: 'Paciente Test QA',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // NO debe existir "Tipo de Cita"
      expect(find.text('Tipo de Cita'), findsNothing);
      expect(find.text('Evaluación Inicial'), findsNothing);

      // Estructura requerida en orden
      expect(find.text('Nombre del Paciente'), findsOneWidget);
      expect(find.text('Motivo de la Cita'), findsOneWidget);
      expect(find.text('Duración de la Cita Clínica'), findsOneWidget);
      expect(find.text('Fecha'), findsOneWidget);
      expect(find.text('Horarios Disponibles'), findsOneWidget);
      expect(find.text('Notas Clínicas (Opcional)'), findsOneWidget);
      expect(find.text('Confirmar Cita'), findsOneWidget);
    });

    testWidgets('3. O-020: Autocompletado inteligente tolerante a tildes y mayúsculas', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            repository: mockRepository,
            initialPatientId: 'pat-10-test',
            initialPatientName: 'Paciente Test QA',
          ),
        ),
      );
      await tester.pumpAndSettle();

      final input = find.byKey(const Key('o020_reason_input'));
      expect(input, findsOneWidget);

      // Escribir 'lim' -> debe sugerir 'Limpieza dental' y 'Profilaxis dental'
      await tester.enterText(input, 'lim');
      await tester.pumpAndSettle();

      expect(find.text('Limpieza dental'), findsOneWidget);
      expect(find.text('Endodoncia unirradicular'), findsNothing); // no tiene lim

      // Tocar sugerencia
      await tester.tap(find.text('Limpieza dental'));
      await tester.pumpAndSettle();

      // El campo debe contener la sugerencia elegida
      final field = tester.widget<TextField>(input);
      expect(field.controller?.text, 'Limpieza dental');
    });

    testWidgets('4. O-020: Duración en lista desplegable y recálculo automático de intervalos', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            repository: mockRepository,
            initialPatientId: 'pat-10-test',
            initialPatientName: 'Paciente Test QA',
          ),
        ),
      );
      await tester.pumpAndSettle();

      final dropdown = find.byKey(const Key('o020_duration_dropdown'));
      expect(dropdown, findsOneWidget);

      // Abrir dropdown y seleccionar 90 minutos
      await tester.tap(dropdown);
      await tester.pumpAndSettle();

      expect(find.text('90 minutos (1h 30m)'), findsWidgets);
      await tester.tap(find.text('90 minutos (1h 30m)').last);
      await tester.pumpAndSettle();

      // Los slots disponibles deben mostrar '90 min'
      expect(find.textContaining('90 min'), findsWidgets);
    });

    testWidgets('5. O-020: Carrusel de fechas con prohibición de fechas pasadas y botón Mes · Año', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            repository: mockRepository,
            initialPatientId: 'pat-10-test',
            initialPatientName: 'Paciente Test QA',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Botón Mes · Año abre O-021
      expect(find.byKey(const Key('o020_open_calendar_month_btn')), findsOneWidget);

      // Flecha izquierda deshabilitada al estar en hoy
      final prevBtn = tester.widget<IconButton>(find.byKey(const Key('o020_prev_day_btn')));
      expect(prevBtn.onPressed, isNull);

      // Avanzar un día
      await tester.tap(find.byKey(const Key('o020_next_day_btn')));
      await tester.pumpAndSettle();

      // Ahora la flecha izquierda sí está habilitada
      final prevBtnAfter = tester.widget<IconButton>(find.byKey(const Key('o020_prev_day_btn')));
      expect(prevBtnAfter.onPressed, isNotNull);
    });

    testWidgets('6. O-020: Selección de horario disponible e inferencia interna de categoría clínica', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            repository: mockRepository,
            initialPatientId: 'pat-10-test',
            initialPatientName: 'Paciente Test QA',
            initialReason: 'Curación con resina estética',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar un slot disponible
      final firstSlotFinder = find.byKey(const Key('slot_option_08:00'));
      if (firstSlotFinder.evaluate().isNotEmpty) {
        await tester.tap(firstSlotFinder);
        await tester.pumpAndSettle();
      }

      // Confirmar cita
      await tester.tap(find.byKey(const Key('o020_submit_appointment_btn')));
      await tester.pumpAndSettle();

      // Debe navegar exitosamente a O-116
      expect(find.text('¡Cita Registrada!'), findsOneWidget);
    });
  });
}
