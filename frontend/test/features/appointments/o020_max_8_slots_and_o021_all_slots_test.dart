import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/o020_schedule_appointment_screen.dart';
import 'package:frontend/features/appointments/presentation/o021_schedule_calendar_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('es', null);
  });

  group('O-020 Máximo 8 Horarios y O-021 Todos los Horarios', () {
    final fixedClock = DateTime(2026, 11, 10, 8, 0); // Martes 10 de Noviembre de 2026

    // Generador de clínica con 9 horas de atención continua (08:00 a 17:00)
    // Con duración 15 min -> 36 slots posibles
    final testClinic = ClinicDetailModel(
      id: 'clinic-slots-test',
      professionalId: 'prof-slots-test',
      name: 'Clínica Dental Controlada QA',
      address: 'Av. Brasil 1234',
      city: 'Lima',
      district: 'Jesús María',
      latitude: -12.075,
      longitude: -77.045,
      isActive: true,
      schedules: [
        ClinicScheduleItem(dayOfWeek: 1, intervalIndex: 1, openingTime: '08:00:00', closingTime: '17:00:00'),
        ClinicScheduleItem(dayOfWeek: 2, intervalIndex: 1, openingTime: '08:00:00', closingTime: '17:00:00'),
        ClinicScheduleItem(dayOfWeek: 3, intervalIndex: 1, openingTime: '08:00:00', closingTime: '17:00:00'),
        ClinicScheduleItem(dayOfWeek: 4, intervalIndex: 1, openingTime: '08:00:00', closingTime: '17:00:00'),
        ClinicScheduleItem(dayOfWeek: 5, intervalIndex: 1, openingTime: '08:00:00', closingTime: '17:00:00'),
        ClinicScheduleItem(dayOfWeek: 6, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
        ClinicScheduleItem(dayOfWeek: 7, intervalIndex: 1, isClosed: true),
      ],
      specialSchedules: [],
    );

    testWidgets('1 y 2. Con 35 horarios disponibles, O-020 muestra exactamente 8 tarjetas y contador correspondiente', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear 35 slots simulados
      final mockSlots35 = List.generate(35, (i) {
        final startH = 8 + (i * 15) ~/ 60;
        final startM = (i * 15) % 60;
        final endTotalM = startH * 60 + startM + 15;
        final endH = endTotalM ~/ 60;
        final endM = endTotalM % 60;
        final startStr = '${startH.toString().padLeft(2, '0')}:${startM.toString().padLeft(2, '0')}';
        final endStr = '${endH.toString().padLeft(2, '0')}:${endM.toString().padLeft(2, '0')}';
        return {
          'start_time': startStr,
          'end_time': endStr,
          'duration_minutes': 15,
          'display': '$startStr – $endStr',
        };
      });

      final fakeRepo = _MockSlotsRepository(clinic: testClinic, customSlots: mockSlots35);

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            initialPatientId: 'pat-1',
            initialPatientName: 'Paciente Test',
            initialDate: DateTime(2026, 11, 11),
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica contador exacto
      expect(find.text('8 horarios mostrados de 35 disponibles'), findsOneWidget);

      // Verifica que se muestren exactamente 8 tarjetas de horario
      final slotCardsFinder = find.byWidgetPredicate((widget) {
        if (widget.key is ValueKey<String>) {
          return (widget.key! as ValueKey<String>).value.startsWith('slot_option_');
        }
        return false;
      });
      expect(slotCardsFinder, findsNWidgets(8));

      // Verifica que NO aparezca el botón de ver todos los horarios
      expect(find.byKey(const Key('o020_view_all_slots_btn')), findsNothing);
      expect(find.textContaining('Ver todos los horarios'), findsNothing);
    });

    testWidgets('3. Con 6 horarios disponibles, muestra exactamente 6 tarjetas y contador "6 opciones disponibles"', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockSlots6 = List.generate(6, (i) {
        final startH = 8 + i;
        final startStr = '${startH.toString().padLeft(2, '0')}:00';
        final endStr = '${(startH + 1).toString().padLeft(2, '0')}:00';
        return {
          'start_time': startStr,
          'end_time': endStr,
          'duration_minutes': 60,
          'display': '$startStr – $endStr',
        };
      });

      final fakeRepo = _MockSlotsRepository(clinic: testClinic, customSlots: mockSlots6);

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            initialPatientId: 'pat-1',
            initialPatientName: 'Paciente Test',
            initialDate: DateTime(2026, 11, 11),
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('6 horarios mostrados de 6 disponibles'), findsOneWidget);

      final slotCardsFinder = find.byWidgetPredicate((widget) {
        if (widget.key is ValueKey<String>) {
          return (widget.key! as ValueKey<String>).value.startsWith('slot_option_');
        }
        return false;
      });
      expect(slotCardsFinder, findsNWidgets(6));

      // No debe mostrar botón de ver más porque no excede 8
      expect(find.byKey(const Key('o020_view_all_slots_btn')), findsNothing);
    });

    testWidgets('4. Con 0 horarios disponibles, muestra el estado vacío correspondiente', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _MockSlotsRepository(clinic: testClinic, customSlots: []);

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            initialPatientId: 'pat-1',
            initialPatientName: 'Paciente Test',
            initialDate: DateTime(2026, 11, 11),
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('0 horarios mostrados de 0 disponibles'), findsOneWidget);
      expect(find.text('No hay horarios disponibles para la fecha y duración seleccionadas.'), findsOneWidget);
      expect(find.text('Ver Calendario'), findsOneWidget);
    });

    testWidgets('5, 8, 9, 10 y 11. Seleccionar horario posterior al 8º desde O-021 (ej. 15:00) y volver a O-020 con banner dedicado', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear 20 slots de 30 minutos: desde 08:00 hasta 18:00
      // Los primeros 8 van de 08:00 a 11:30.
      // El slot de las 15:00 es el slot #15 (posterior al 8º).
      final mockSlots20 = List.generate(20, (i) {
        final startTotalM = 8 * 60 + i * 30;
        final startH = startTotalM ~/ 60;
        final startM = startTotalM % 60;
        final endTotalM = startTotalM + 30;
        final endH = endTotalM ~/ 60;
        final endM = endTotalM % 60;
        final startStr = '${startH.toString().padLeft(2, '0')}:${startM.toString().padLeft(2, '0')}';
        final endStr = '${endH.toString().padLeft(2, '0')}:${endM.toString().padLeft(2, '0')}';
        return {
          'start_time': startStr,
          'end_time': endStr,
          'duration_minutes': 30,
          'display': '$startStr – $endStr',
        };
      });

      final fakeRepo = _MockSlotsRepository(clinic: testClinic, customSlots: mockSlots20);

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            initialPatientId: 'pat-1',
            initialPatientName: 'Paciente Test',
            initialDate: DateTime(2026, 11, 11),
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Inicialmente se muestran 8 horarios y NO aparece el botón para ver todos
      expect(find.text('8 horarios mostrados de 20 disponibles'), findsOneWidget);
      expect(find.byKey(const Key('o020_view_all_slots_btn')), findsNothing);

      // Abrir O-021 pulsando el selector de mes/calendario
      await tester.tap(find.byKey(const Key('o020_open_calendar_month_btn')));
      await tester.pumpAndSettle();

      // Ahora estamos en O-021: comprobamos que muestra todos los slots
      expect(find.text('Calendario de Horarios'), findsOneWidget);

      // En O-021 buscamos el slot 15:00 (que no estaba en los 8 primeros de O-020)
      final slot1500 = find.byKey(const Key('slot_15:00'));
      expect(slot1500, findsOneWidget);

      // Seleccionamos las 15:00 en O-021
      await tester.tap(slot1500);
      await tester.pumpAndSettle();

      // Pulsamos Confirmar Fecha y Hora en O-021
      await tester.tap(find.byKey(const Key('confirm_date_time_btn')));
      await tester.pumpAndSettle();

      // Regresamos a O-020
      expect(find.text('Agendar Nueva Cita'), findsOneWidget);

      // Comprobamos que aparece la tarjeta destacada para el horario externo
      expect(find.byKey(const Key('o020_external_selected_slot_card')), findsOneWidget);
      expect(find.textContaining('Horario seleccionado desde el calendario completo'), findsOneWidget);
      expect(find.textContaining('15:00 – 15:30 (30 min)'), findsOneWidget);

      // El botón inferior Agendar Cita debe estar activo (no nulo)
      final submitBtn = tester.widget<ElevatedButton>(find.byKey(const Key('o020_submit_appointment_btn')));
      expect(submitBtn.onPressed, isNotNull);
    });

    testWidgets('6 y 7. O-021 muestra todos los horarios de la jornada y conserva ocupados en rojo', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _MockSlotsRepository(
        clinic: testClinic,
        appointments: [
          AppointmentModel(
            id: 'appt-busy-1',
            patientId: 'pat-busy',
            patientName: 'Paciente Ocupado',
            clinicId: testClinic.id,
            appointmentDate: '2026-11-11',
            startTime: '10:00:00',
            endTime: '11:00:00',
            appointmentType: 'PRESENCIAL',
            status: 'CONFIRMADA',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 11),
            clockNow: fixedClock,
            durationMinutes: 60,
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // En jornada de 08:00 a 17:00 con 60 min -> 9 intervalos:
      // 08:00, 09:00, 10:00 (ocupado), 11:00, 12:00, 13:00, 14:00, 15:00, 16:00
      expect(find.byKey(const Key('slot_08:00')), findsOneWidget);
      expect(find.byKey(const Key('slot_10:00')), findsOneWidget); // Ocupado
      expect(find.byKey(const Key('slot_16:00')), findsOneWidget); // Último turno disponible

      // Slot 10:00 contiene texto OCUPADO
      expect(find.descendant(of: find.byKey(const Key('slot_10:00')), matching: find.text('OCUPADO')), findsOneWidget);
      // Slot 08:00 contiene texto LIBRE
      expect(find.descendant(of: find.byKey(const Key('slot_08:00')), matching: find.text('LIBRE')), findsOneWidget);

      // Indicador informativo de horarios disponibles en O-021
      expect(find.byKey(const Key('o021_available_slots_badge')), findsOneWidget);
      expect(find.text('14 disponibles'), findsOneWidget);
    });

    testWidgets('14. O-021: Indicador de disponibilidad cambia dinámicamente y muestra "0 disponibles" en día cerrado', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _MockSlotsRepository(clinic: testClinic);

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 11), // Miércoles (abierto)
            clockNow: fixedClock,
            durationMinutes: 60,
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // En miércoles abierto de 08:00 a 17:00 con 60 min -> 17 intervalos disponibles
      expect(find.byKey(const Key('o021_available_slots_badge')), findsOneWidget);
      expect(find.text('17 disponibles'), findsOneWidget);

      // Tocar el domingo 15 de Noviembre (cerrado)
      await tester.tap(find.text('15').first);
      await tester.pumpAndSettle();

      // Debe mostrar 0 disponibles en día cerrado
      expect(find.byKey(const Key('o021_available_slots_badge')), findsOneWidget);
      expect(find.text('0 disponibles'), findsOneWidget);
    });

    testWidgets('12 y 13. Sincronización de duración (45 min) y recálculo al cambiar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _MockSlotsRepository(clinic: testClinic);

      await tester.pumpWidget(
        MaterialApp(
          home: O020ScheduleAppointmentScreen(
            initialPatientId: 'pat-1',
            initialPatientName: 'Paciente Test',
            initialDate: DateTime(2026, 11, 11),
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir selector de duración en O-020 y cambiar a 45 minutos
      await tester.tap(find.byKey(const Key('o020_duration_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('45 minutos').last);
      await tester.pumpAndSettle();

      // Verificar que los slots de O-020 indican 45 min
      expect(find.text('45 min'), findsWidgets);

      // Al abrir O-021, la duración debe ser de 45 min
      await tester.tap(find.byKey(const Key('o020_open_calendar_month_btn')));
      await tester.pumpAndSettle();

      expect(find.text('45 min / cita'), findsOneWidget);
    });
  });
}

class _MockSlotsRepository extends AppointmentRepository {
  final ClinicDetailModel clinic;
  final List<Map<String, dynamic>>? customSlots;
  final List<AppointmentModel> appointments;

  _MockSlotsRepository({
    required this.clinic,
    this.customSlots,
    this.appointments = const [],
  });

  @override
  Future<ClinicDetailModel> getMyClinic() async => clinic;

  @override
  Future<List<AppointmentModel>> getAppointments({
    String? appointmentDate,
    String? startDate,
    String? endDate,
    String? patientId,
    String? status,
    String? appointmentType,
    String? timeBlock,
  }) async {
    return appointments;
  }

  @override
  Future<List<Map<String, dynamic>>> getAvailableSlots({
    required String appointmentDate,
    required int durationMinutes,
    String? excludeAppointmentId,
    ClinicDetailModel? clinic,
  }) async {
    if (customSlots != null) {
      return customSlots!;
    }
    return super.getAvailableSlots(
      appointmentDate: appointmentDate,
      durationMinutes: durationMinutes,
      excludeAppointmentId: excludeAppointmentId,
      clinic: this.clinic,
    );
  }
}
