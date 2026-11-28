import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/o021_schedule_calendar_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('es', null);
  });

  group('O-021: Calendario de Horarios — Refinamiento Completo', () {
    final fixedClock = DateTime(2026, 11, 10, 10, 0); // Martes 10 de Noviembre de 2026

    final customClinic = ClinicDetailModel(
      id: 'clinic-test-021',
      professionalId: 'prof-test-021',
      name: 'Clínica Dental Controlada QA',
      address: 'Av. Brasil 1234',
      city: 'Lima',
      district: 'Jesús María',
      latitude: -12.075,
      longitude: -77.045,
      isActive: true,
      schedules: [
        // Lunes a Viernes: 08:00 a 13:00 y 14:00 a 18:00 (almuerzo 13:00 a 14:00)
        ClinicScheduleItem(dayOfWeek: 1, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
        ClinicScheduleItem(dayOfWeek: 1, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
        ClinicScheduleItem(dayOfWeek: 2, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
        ClinicScheduleItem(dayOfWeek: 2, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
        ClinicScheduleItem(dayOfWeek: 3, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
        ClinicScheduleItem(dayOfWeek: 3, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
        ClinicScheduleItem(dayOfWeek: 4, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
        ClinicScheduleItem(dayOfWeek: 4, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
        ClinicScheduleItem(dayOfWeek: 5, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
        ClinicScheduleItem(dayOfWeek: 5, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
        // Sábado: 08:00 a 13:00
        ClinicScheduleItem(dayOfWeek: 6, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
        // Domingo: CERRADO
        ClinicScheduleItem(dayOfWeek: 7, intervalIndex: 1, isClosed: true),
      ],
      specialSchedules: [
        ClinicSpecialScheduleItem(
          specificDate: '2026-11-20',
          reason: 'Mantenimiento de Unidades Dentales',
          isClosed: true,
        ),
      ],
    );

    testWidgets('1. Encabezado de Mes y Año con controles independientes y leyenda completa', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 10),
            clockNow: fixedClock,
            durationMinutes: 45,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica controles independientes de Mes y Año
      expect(find.byKey(const Key('month_picker_btn')), findsOneWidget);
      expect(find.byKey(const Key('year_picker_btn')), findsOneWidget);
      expect(find.text('Noviembre'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);

      // Flecha izquierda debe estar deshabilitada en el mes actual (Nov 2026)
      final prevBtn = tester.widget<IconButton>(find.byKey(const Key('prev_month_btn')));
      expect(prevBtn.onPressed, isNull);

      // Flecha derecha debe estar habilitada
      final nextBtn = tester.widget<IconButton>(find.byKey(const Key('next_month_btn')));
      expect(nextBtn.onPressed, isNotNull);

      // Leyenda completa con los 3 estados y sus etiquetas textuales
      expect(find.text('Libre'), findsOneWidget);
      expect(find.text('Ocupado / No disponible'), findsOneWidget);
      expect(find.text('Seleccionado'), findsOneWidget);

      // Encabezado de duración exacta
      expect(find.text('45 min / cita'), findsOneWidget);
    });

    testWidgets('2. Días cerrados (Domingos) aparecen en rojo y explican el motivo sin permitir agendar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 15), // Domingo 15 de Noviembre
            clockNow: fixedClock,
            durationMinutes: 30,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar el domingo 15
      await tester.tap(find.byKey(const Key('calendar_day_15')));
      await tester.pumpAndSettle();

      // Debe mostrar tarjeta de clínica cerrada
      expect(find.text('Clínica cerrada este día'), findsOneWidget);
      expect(find.textContaining('La clínica no atiende los Domingo'), findsOneWidget);

      // El botón de confirmación debe estar deshabilitado
      final confirmBtn = tester.widget<ElevatedButton>(find.byKey(const Key('confirm_date_time_btn')));
      expect(confirmBtn.onPressed, isNull);
    });

    testWidgets('3. Cambio automático de año: Noviembre 2026 -> Seleccionar Enero cambia a Enero 2027', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 10),
            clockNow: fixedClock,
            durationMinutes: 30,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir selector de mes
      await tester.tap(find.byKey(const Key('month_picker_btn')));
      await tester.pumpAndSettle();

      // Seleccionar Enero (mes 1, anterior a Noviembre 11 en el año actual 2026)
      await tester.tap(find.byKey(const Key('month_option_1')));
      await tester.pumpAndSettle();

      // Debe haber cambiado automáticamente a Enero de 2027
      expect(find.text('Enero'), findsOneWidget);
      expect(find.text('2027'), findsOneWidget);
    });

    testWidgets('4. Selección explícita de año futuro: 2028 y luego Febrero conserva 2028 (año bisiesto 29 días)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 10),
            clockNow: fixedClock,
            durationMinutes: 60,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir selector de año
      await tester.tap(find.byKey(const Key('year_picker_btn')));
      await tester.pumpAndSettle();

      // No debe contener años pasados como 2025
      expect(find.byKey(const Key('year_option_2025')), findsNothing);

      // Seleccionar año 2028
      await tester.tap(find.byKey(const Key('year_option_2028')));
      await tester.pumpAndSettle();
      expect(find.text('2028'), findsOneWidget);

      // Ahora abrir selector de mes y elegir Febrero (mes 2)
      await tester.tap(find.byKey(const Key('month_picker_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('month_option_2')));
      await tester.pumpAndSettle();

      // Debe permanecer en 2028 (Febrero 2028)
      expect(find.text('Febrero'), findsOneWidget);
      expect(find.text('2028'), findsOneWidget);

      // En año bisiesto 2028, Febrero tiene 29 días
      expect(find.byKey(const Key('calendar_day_29')), findsOneWidget);
    });

    testWidgets('5. Duración de 45 minutos: cálculo exacto de hora fin (09:00 -> 09:45) y confirmación a O-020', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _FakeAppointmentRepository(
        clinic: customClinic,
        appointments: [],
      );

      SlotSelectionResult? returnedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                returnedResult = await Navigator.of(context).push<SlotSelectionResult>(
                  MaterialPageRoute(
                    builder: (_) => O021ScheduleCalendarScreen(
                      initialDate: DateTime(2026, 11, 11), // Miércoles 11 de Noviembre
                      clockNow: fixedClock,
                      durationMinutes: 45,
                      repository: fakeRepo,
                    ),
                  ),
                );
              },
              child: const Text('Abrir O-021'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir O-021
      await tester.tap(find.text('Abrir O-021'));
      await tester.pumpAndSettle();

      // Seleccionar el día 11 (Miércoles hábil)
      await tester.tap(find.byKey(const Key('calendar_day_11')));
      await tester.pumpAndSettle();

      // Buscar el slot de las 09:00 y seleccionarlo
      final slot0900 = find.byKey(const Key('slot_09:00'));
      expect(slot0900, findsOneWidget);
      await tester.tap(slot0900);
      await tester.pumpAndSettle();

      // Debe indicar horario elegido 09:00 - 09:45
      expect(find.text('09:00 - 09:45'), findsOneWidget);

      // Pulsar Confirmar Fecha y Hora
      await tester.tap(find.byKey(const Key('confirm_date_time_btn')));
      await tester.pumpAndSettle();

      // Debe haber retornado el resultado con startTime 09:00 y endTime 09:45
      expect(returnedResult, isNotNull);
      expect(returnedResult!.startTime, '09:00');
      expect(returnedResult!.endTime, '09:45');
      expect(returnedResult!.formattedDate, '2026-11-11');
    });

    testWidgets('6. Duración de 90 minutos: inicio a las 12:00 no existe si la clínica cierra a las 13:00', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 12), // Jueves 12 de Noviembre
            clockNow: fixedClock,
            durationMinutes: 90,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 11:30 es el último slot válido de la mañana (11:30 + 90 min = 13:00)
      expect(find.byKey(const Key('slot_11:30')), findsOneWidget);

      // 12:00 terminaría a las 13:30 (después del cierre de almuerzo a las 13:00), por lo que no debe ofrecerse
      expect(find.byKey(const Key('slot_12:00')), findsNothing);
      expect(find.byKey(const Key('slot_12:30')), findsNothing);
    });

    testWidgets('7. Fechas pasadas (ej. 9 de Noviembre) están deshabilitadas y no se pueden pulsar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 10),
            clockNow: fixedClock,
            durationMinutes: 30,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // El día 9 de noviembre es fecha pasada respecto al fixedClock (10 de noviembre)
      final day9 = find.byKey(const Key('calendar_day_9'));
      expect(day9, findsOneWidget);

      // Al pulsar el día 9, no debe seleccionarse (la fecha seleccionada sigue siendo el día 10)
      await tester.tap(day9);
      await tester.pumpAndSettle();

      expect(find.textContaining('10 de noviembre'), findsOneWidget);
    });

    testWidgets('8. Cierre especial / Feriado (20 de Noviembre) muestra motivo y bloquea reservas', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 20), // Día con specialSchedule cerrado
            clockNow: fixedClock,
            durationMinutes: 30,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('calendar_day_20')));
      await tester.pumpAndSettle();

      // Debe explicar el motivo configurado en specialSchedules
      expect(find.text('Clínica cerrada este día'), findsOneWidget);
      expect(find.textContaining('Mantenimiento de Unidades Dentales'), findsOneWidget);

      final confirmBtn = tester.widget<ElevatedButton>(find.byKey(const Key('confirm_date_time_btn')));
      expect(confirmBtn.onPressed, isNull);
    });

    testWidgets('9. Duración de 15 y 120 minutos: cálculo de slots y hora de fin exacta', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _FakeAppointmentRepository(
        clinic: customClinic,
        appointments: [],
      );

      // 15 minutos
      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 11),
            clockNow: fixedClock,
            durationMinutes: 15,
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('15 min / cita'), findsOneWidget);
      await tester.tap(find.byKey(const Key('slot_08:00')));
      await tester.pumpAndSettle();
      expect(find.text('08:00 - 08:15'), findsOneWidget);

      // 120 minutos
      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 11),
            clockNow: fixedClock,
            durationMinutes: 120,
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('120 min / cita'), findsOneWidget);
      await tester.tap(find.byKey(const Key('slot_08:00')));
      await tester.pumpAndSettle();
      expect(find.text('08:00 - 10:00'), findsOneWidget);

      // 120 min terminando a las 13:00 -> último inicio mañana es 11:00
      expect(find.byKey(const Key('slot_11:00')), findsOneWidget);
      expect(find.byKey(const Key('slot_11:30')), findsNothing);
      expect(find.byKey(const Key('slot_12:00')), findsNothing);
    });

    testWidgets('10. Mes posterior (Diciembre) se mantiene en 2026; Mes actual (Noviembre) permanece en 2026', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 10),
            clockNow: fixedClock,
            durationMinutes: 30,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar Diciembre (mes 12 > 11)
      await tester.tap(find.byKey(const Key('month_picker_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('month_option_12')));
      await tester.pumpAndSettle();

      expect(find.text('Diciembre'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);

      // Ahora regresar a Noviembre (mes actual 11)
      await tester.tap(find.byKey(const Key('month_picker_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('month_option_11')));
      await tester.pumpAndSettle();

      expect(find.text('Noviembre'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
    });

    testWidgets('11. Días parcialmente ocupados muestran punto rojo y días totalmente libres muestran punto verde', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _FakeAppointmentRepository(
        clinic: customClinic,
        appointments: [
          AppointmentModel(
            id: 'appt-1',
            patientId: 'pat-1',
            patientName: 'Carlos Test',
            dentistId: 'prof-test-021',
            clinicId: 'clinic-test-021',
            appointmentDate: '2026-11-11',
            startTime: '09:00:00',
            endTime: '10:00:00',
            appointmentType: 'PRESENCIAL',
            status: 'CONFIRMADA',
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 10),
            clockNow: fixedClock,
            durationMinutes: 30,
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Día 11 tiene 1 cita y slots libres -> Semantics indica 'ocupación parcial disponible'
      expect(find.bySemanticsLabel(RegExp(r'Día 11.*ocupación parcial')), findsOneWidget);

      // Día 12 no tiene citas y tiene slots libres -> Semantics indica 'totalmente libre disponible'
      expect(find.bySemanticsLabel(RegExp(r'Día 12.*totalmente libre')), findsOneWidget);

      // Al seleccionar Día 11, se muestra seleccionado conservando el indicador
      await tester.tap(find.byKey(const Key('calendar_day_11')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp(r'Día 11.*seleccionado')), findsOneWidget);
    });

    testWidgets('12. O-021 muestra todos los horarios sin límite de 24 (duración 15 min genera 36 slots)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _FakeAppointmentRepository(
        clinic: customClinic,
        appointments: [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 12),
            clockNow: fixedClock,
            durationMinutes: 15, // En jornada de 9h = 36 slots de 15 min
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Comprueba que los slots van desde 08:00 hasta las 17:45 (más de 24 slots)
      expect(find.byKey(const Key('slot_08:00')), findsOneWidget);
      expect(find.byKey(const Key('slot_12:45')), findsOneWidget);
      expect(find.byKey(const Key('slot_14:00')), findsOneWidget);
      expect(find.byKey(const Key('slot_17:45')), findsOneWidget);

      // Slot 25 en la lista es 14:15, verificamos que existe sin truncamiento a 24
      expect(find.byKey(const Key('slot_14:15')), findsOneWidget);
    });

    testWidgets('13. Prevalencia de SpecialSchedule: Apertura extraordinaria en Domingo con banner explicativo', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final clinicWithSundayOpen = ClinicDetailModel(
        id: customClinic.id,
        professionalId: customClinic.professionalId,
        name: customClinic.name,
        address: customClinic.address,
        city: customClinic.city,
        district: customClinic.district,
        latitude: customClinic.latitude,
        longitude: customClinic.longitude,
        isActive: true,
        schedules: customClinic.schedules, // Domingo cerrado regularmente
        specialSchedules: [
          ClinicSpecialScheduleItem(
            specificDate: '2026-11-22', // Domingo 22 de Noviembre
            reason: 'Jornada Extraordinaria de Campaña',
            isClosed: false,
            openingTime: '09:00:00',
            closingTime: '13:00:00',
          ),
        ],
      );

      final fakeRepo = _FakeAppointmentRepository(
        clinic: clinicWithSundayOpen,
        appointments: [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 22),
            clockNow: fixedClock,
            durationMinutes: 60,
            repository: fakeRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar el banner contextual de horario especial
      expect(find.textContaining('Jornada Extraordinaria de Campaña'), findsOneWidget);
      expect(find.textContaining('09:00 a 13:00'), findsOneWidget);

      // Los slots deben estar disponibles según el horario especial
      expect(find.byKey(const Key('slot_09:00')), findsOneWidget);
      expect(find.byKey(const Key('slot_12:00')), findsOneWidget);
      expect(find.byKey(const Key('slot_08:00')), findsNothing); // Antes de apertura especial
    });

    testWidgets('14. Selector de Año PopupMenuButton dinámico hasta +10 años sin modales flotantes', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: O021ScheduleCalendarScreen(
            initialDate: DateTime(2026, 11, 10),
            clockNow: fixedClock,
            durationMinutes: 30,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('year_picker_btn')));
      await tester.pumpAndSettle();

      // Verifica rango dinámico hasta 2036 (+10 años)
      expect(find.byKey(const Key('year_option_2026')), findsOneWidget);
      expect(find.byKey(const Key('year_option_2030')), findsOneWidget);
      expect(find.byKey(const Key('year_option_2036')), findsOneWidget);
    });
  });
}

class _FakeAppointmentRepository extends AppointmentRepository {
  final ClinicDetailModel clinic;
  final List<AppointmentModel> appointments;

  _FakeAppointmentRepository({
    required this.clinic,
    required this.appointments,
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
}
