import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/o015_clinic_schedules_screen.dart';
import 'package:frontend/features/appointments/presentation/o020_schedule_appointment_screen.dart';
import 'package:frontend/features/appointments/presentation/o021_schedule_calendar_screen.dart';
import 'package:frontend/features/appointments/presentation/o063_clinic_settings_screen.dart';

void main() {
  group('Feriados y Excepciones - Integración Funcional Agenda (O-020, O-021, O-063, O-015)', () {
    late AppointmentRepository repository;

    setUp(() {
      repository = AppointmentRepository();
    });

    testWidgets('1. Día con feriado cerrado (2026-12-25 Navidad) bloquea slots y muestra motivo exacto en O-020', (tester) async {
      final clinic = await repository.getMyClinic();
      expect(clinic.specialSchedules.any((s) => s.specificDate == '2026-12-25' && s.isClosed), isTrue);

      // Verificamos slots en repository
      final slots = await repository.getAvailableSlots(
        appointmentDate: '2026-12-25',
        durationMinutes: 30,
        clinic: clinic,
      );
      expect(slots, isEmpty);

      // Renderizamos O-020 con fecha 2026-12-25
      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            repository: repository,
            initialDate: DateTime(2026, 12, 25),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar la tarjeta de clínica cerrada con el motivo de Navidad
      expect(find.byKey(const Key('o020_closed_clinic_card')), findsOneWidget);
      expect(find.textContaining('Navidad'), findsOneWidget);
      expect(find.text('0 horarios mostrados de 0 disponibles'), findsOneWidget);
    });

    testWidgets('2. Día con horario especial parcial (10:00 a 13:00) restringe slots y muestra banner en O-020', (tester) async {
      // Configuramos una excepción de horario parcial para 2026-11-28
      final regularSchedules = (await repository.getMyClinic()).schedules.map((s) => s.toJson()).toList();
      await repository.updateMyClinicSchedules(
        schedules: regularSchedules,
        specialSchedules: [
          {
            'specific_date': '2026-11-28',
            'reason': 'Horario Extraordinario Especial',
            'is_closed': false,
            'opening_time': '10:00:00',
            'closing_time': '13:00:00',
          },
        ],
      );

      final updatedClinic = await repository.getMyClinic();

      // Verificamos slots: entre 10:00 y 13:00 con 30 min -> 6 slots exactos (10:00 a 12:30)
      final slots = await repository.getAvailableSlots(
        appointmentDate: '2026-11-28',
        durationMinutes: 30,
        clinic: updatedClinic,
      );
      expect(slots.length, equals(6));
      expect(slots.first['start_time'], equals('10:00'));
      expect(slots.last['start_time'], equals('12:30'));
      expect(slots.last['end_time'], equals('13:00'));

      // Renderizamos O-020 para 2026-11-28
      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            repository: repository,
            initialDate: DateTime(2026, 11, 28),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar el banner de horario especial con apertura y cierre
      expect(find.byKey(const Key('o020_special_schedule_banner')), findsOneWidget);
      expect(find.textContaining('Horario Extraordinario Especial'), findsOneWidget);
      expect(find.textContaining('10:00 a 13:00'), findsOneWidget);
      expect(find.text('6 horarios mostrados de 6 disponibles'), findsOneWidget);
    });

    testWidgets('3. O-021 Calendario de Horarios respeta feriado y muestra motivo del cierre', (tester) async {
      final regularSchedules = (await repository.getMyClinic()).schedules.map((s) => s.toJson()).toList();
      await repository.updateMyClinicSchedules(
        schedules: regularSchedules,
        specialSchedules: [
          {
            'specific_date': '2026-12-25',
            'reason': 'Navidad Oficial',
            'is_closed': true,
          },
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            repository: repository,
            initialDate: DateTime(2026, 12, 25),
            clockNow: DateTime(2026, 11, 10),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar el contenedor de clínica cerrada este día con el motivo
      expect(find.text('Clínica cerrada este día'), findsOneWidget);
      expect(find.textContaining('Navidad Oficial'), findsOneWidget);
    });

    testWidgets('4. Modificación de excepción recalcula slots dinámicamente', (tester) async {
      final regularSchedules = (await repository.getMyClinic()).schedules.map((s) => s.toJson()).toList();

      // 1. Horario inicial de 10:00 a 12:00 (4 slots de 30 min)
      await repository.updateMyClinicSchedules(
        schedules: regularSchedules,
        specialSchedules: [
          {
            'specific_date': '2026-11-29',
            'reason': 'Atención Matutina Reducida',
            'is_closed': false,
            'opening_time': '10:00:00',
            'closing_time': '12:00:00',
          },
        ],
      );
      var clinic = await repository.getMyClinic();
      var slots = await repository.getAvailableSlots(
        appointmentDate: '2026-11-29',
        durationMinutes: 30,
        clinic: clinic,
      );
      expect(slots.length, equals(4));

      // 2. Modificación: ampliación a 08:00 a 12:00 (8 slots de 30 min)
      await repository.updateMyClinicSchedules(
        schedules: regularSchedules,
        specialSchedules: [
          {
            'specific_date': '2026-11-29',
            'reason': 'Atención Ampliada',
            'is_closed': false,
            'opening_time': '08:00:00',
            'closing_time': '12:00:00',
          },
        ],
      );
      clinic = await repository.getMyClinic();
      slots = await repository.getAvailableSlots(
        appointmentDate: '2026-11-29',
        durationMinutes: 30,
        clinic: clinic,
      );
      expect(slots.length, equals(8));
      expect(slots.first['start_time'], equals('08:00'));
      expect(slots.last['end_time'], equals('12:00'));
    });

    testWidgets('5. Eliminación de excepción restaura el horario habitual del día', (tester) async {
      final regularSchedules = (await repository.getMyClinic()).schedules.map((s) => s.toJson()).toList();

      // 1. Configuramos cierre por excepción para un lunes (2026-11-16)
      await repository.updateMyClinicSchedules(
        schedules: regularSchedules,
        specialSchedules: [
          {
            'specific_date': '2026-11-16',
            'reason': 'Cierre Extraordinario',
            'is_closed': true,
          },
        ],
      );
      var clinic = await repository.getMyClinic();
      var slots = await repository.getAvailableSlots(
        appointmentDate: '2026-11-16',
        durationMinutes: 30,
        clinic: clinic,
      );
      expect(slots, isEmpty);

      // 2. Eliminamos la excepción (enviamos specialSchedules vacío)
      await repository.updateMyClinicSchedules(
        schedules: regularSchedules,
        specialSchedules: [],
      );
      clinic = await repository.getMyClinic();
      slots = await repository.getAvailableSlots(
        appointmentDate: '2026-11-16',
        durationMinutes: 30,
        clinic: clinic,
      );
      // El lunes regular atiende de 08:00 a 13:00 y de 14:00 a 18:00 -> 10 + 8 = 18 slots
      expect(slots, isNotEmpty);
      expect(slots.length, greaterThanOrEqualTo(10));
    });

    testWidgets('6. O-063 Horarios de Atención permite acceder a excepciones y feriados', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: O063ClinicSettingsScreen(
            repository: repository,
            initialTabIndex: 1, // Pestaña 1 = Horarios de Atención
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Comprobamos controles esenciales
      expect(find.byKey(const Key('add_special_date_btn')), findsOneWidget);
      expect(find.byKey(const Key('save_schedules_btn')), findsOneWidget);
      expect(find.text('Horario Regular de Atención'), findsOneWidget);
      expect(find.text('Feriados y Días No Laborables'), findsOneWidget);
    });

    testWidgets('7. O-015 Diseño Original Restaurado: renderiza tarjetas, fines de semana con sol y feriados', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Preparamos datos iniciales en el mock/repository
      final regularSchedules = (await repository.getMyClinic()).schedules.map((s) => s.toJson()).toList();
      await repository.updateMyClinicSchedules(
        schedules: regularSchedules,
        specialSchedules: [
          {
            'specific_date': '2026-11-01',
            'reason': 'Día de Todos los Santos',
            'is_closed': true,
          },
          {
            'specific_date': '2026-12-25',
            'reason': 'Navidad',
            'is_closed': true,
          },
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O015ClinicSchedulesScreen(repository: repository),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Título y botón circular de retorno
      expect(find.text('Horarios de Atención'), findsOneWidget);
      expect(find.byKey(const Key('clinic_schedules_back_btn')), findsOneWidget);

      // 2. Tarjetas de días regulares (Lunes a Viernes)
      expect(find.text('Lunes'), findsOneWidget);
      expect(find.text('Martes'), findsOneWidget);
      expect(find.text('Miércoles'), findsOneWidget);
      expect(find.text('Jueves'), findsOneWidget);
      expect(find.text('Viernes'), findsOneWidget);

      // 3. Tarjeta de Fines de Semana con ícono de sol
      expect(find.text('Fines de Semana'), findsOneWidget);
      expect(find.byIcon(Icons.wb_sunny_outlined), findsOneWidget);
      expect(find.text('Sábado'), findsOneWidget);
      expect(find.text('Domingo'), findsOneWidget);

      // 4. Tarjeta Feriados y Excepciones con botón + Agregar Fecha
      expect(find.text('Feriados y Excepciones'), findsOneWidget);
      expect(find.byKey(const Key('add_special_date_btn')), findsOneWidget);
      expect(find.textContaining('Día de Todos los Santos'), findsOneWidget);
      expect(find.textContaining('Navidad'), findsOneWidget);

      // 5. Botón Guardar Horarios y texto informativo
      expect(find.text('Se actualizará la disponibilidad para tus pacientes'), findsOneWidget);
      expect(find.byKey(const Key('save_schedules_btn')), findsOneWidget);
    });

    testWidgets('8. O-015 Añadir nueva excepción preserva los días regulares y las excepciones existentes', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O015ClinicSchedulesScreen(repository: repository),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsamos en + Agregar Fecha
      final addBtn = find.byKey(const Key('add_special_date_btn'));
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      // Verificamos diálogo
      expect(find.text('Añadir Fecha Especial'), findsOneWidget);
      expect(find.byKey(const Key('submit_add_special_date_dialog_btn')), findsOneWidget);

      // Confirmamos adición
      await tester.tap(find.byKey(const Key('submit_add_special_date_dialog_btn')));
      await tester.pumpAndSettle();

      // Guardamos la configuración completa
      final saveBtn = find.byKey(const Key('save_schedules_btn'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Verificamos que el repositorio tiene la nueva excepción además de las anteriores
      final clinic = await repository.getMyClinic();
      expect(clinic.specialSchedules.length, greaterThanOrEqualTo(3));
      expect(clinic.specialSchedules.any((s) => s.reason == 'Feriado Local' || s.reason == 'Día de Todos los Santos'), isTrue);
    });

    testWidgets('9. O-015 Edición y eliminación selectiva de excepciones', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O015ClinicSchedulesScreen(repository: repository),
        ),
      );
      await tester.pumpAndSettle();

      // Verificamos que existen botones de edición y eliminación
      final editBtn = find.byKey(const Key('edit_special_date_0'));
      final deleteBtn = find.byKey(const Key('delete_special_date_0'));
      await tester.ensureVisible(editBtn);

      expect(editBtn, findsOneWidget);
      expect(deleteBtn, findsOneWidget);

      // Abrimos el diálogo de edición
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      expect(find.text('Editar Fecha Especial'), findsOneWidget);
      expect(find.byKey(const Key('save_edit_special_date_dialog_btn')), findsOneWidget);

      // Cerramos diálogo
      await tester.tap(find.byKey(const Key('save_edit_special_date_dialog_btn')));
      await tester.pumpAndSettle();

      final countBeforeDelete = find.byType(IconButton).evaluate().length;
      // Eliminamos la primera excepción
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      final countAfterDelete = find.byType(IconButton).evaluate().length;
      expect(countAfterDelete, lessThan(countBeforeDelete));
    });
  });
}
