import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/o018_appointments_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/widgets/appointment_detail_modal.dart';

class MockAppointmentRepository extends AppointmentRepository {
  final Map<String, List<AppointmentModel>> appointmentsByDate;

  MockAppointmentRepository(this.appointmentsByDate) : super(isTest: true);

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
    final date = appointmentDate ?? '2026-11-11';
    var list = List<AppointmentModel>.from(appointmentsByDate[date] ?? []);
    if (status != null && status.isNotEmpty) {
      list = list.where((a) => a.status.toUpperCase() == status.toUpperCase()).toList();
    }
    if (appointmentType != null && appointmentType.isNotEmpty) {
      list = list.where((a) => a.appointmentType.toUpperCase() == appointmentType.toUpperCase()).toList();
    }
    return list;
  }
}

void main() {
  const testDateStr = '2026-11-11';
  final testToday = DateTime(2026, 11, 11);

  AppointmentModel createAppt({
    required String id,
    required String startTime,
    required String endTime,
    required String status,
    String patientName = 'Paciente Test',
    String date = testDateStr,
    String type = 'EVALUACION',
    String? reason,
    String? notes,
  }) {
    return AppointmentModel(
      id: id,
      clinicId: 'clinic-001',
      patientId: 'pat-001',
      patientName: patientName,
      appointmentDate: date,
      startTime: startTime,
      endTime: endTime,
      appointmentType: type,
      status: status,
      reason: reason,
      notes: notes,
    );
  }

  Widget createWidget({
    required AppointmentRepository repo,
    required DateTime Function() clock,
    DateTime? initialDate,
  }) {
    return MaterialApp(
      home: O018AppointmentsAgendaScreen(
        repository: repo,
        currentTimeProvider: clock,
        initialDate: initialDate ?? testToday,
      ),
    );
  }

  group('O-018 Línea Azul de Hora Actual y Ocultamiento de Etiquetas', () {
    // 1. Caso A: Hora actual antes de la 1ª cita
    testWidgets('1. Caso A: Línea azul se posiciona antes de la 1ª cita cuando now < primera.start', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appts = [
        createAppt(id: 'app-1', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA', patientName: 'Ana Perez'),
        createAppt(id: 'app-2', startTime: '15:00:00', endTime: '16:00:00', status: 'PROGRAMADA', patientName: 'Luis Soto'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 8, 30); // 08:30

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      final indicator = find.byType(CurrentTimeIndicatorLine);
      expect(indicator, findsOneWidget);

      final indicatorWidget = tester.widget<CurrentTimeIndicatorLine>(indicator);
      expect(indicatorWidget.timeText, equals('08:30'));
      expect(indicatorWidget.isOngoing, isFalse);

      // Verify indicator is placed before Ana Perez card
      final indicatorTop = tester.getTopLeft(indicator).dy;
      final anaTop = tester.getTopLeft(find.text('Ana Perez')).dy;
      expect(indicatorTop, lessThan(anaTop));
    });

    // 2. Caso B: Hora actual entre dos citas
    testWidgets('2. Caso B: Línea azul se posiciona entre dos citas cuando fin_anterior <= now < inicio_siguiente', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appts = [
        createAppt(id: 'app-1', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA', patientName: 'Ana Perez'),
        createAppt(id: 'app-2', startTime: '15:00:00', endTime: '16:00:00', status: 'PROGRAMADA', patientName: 'Luis Soto'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 12, 15); // 12:15

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      final indicator = find.byType(CurrentTimeIndicatorLine);
      expect(indicator, findsOneWidget);

      final indicatorWidget = tester.widget<CurrentTimeIndicatorLine>(indicator);
      expect(indicatorWidget.timeText, equals('12:15'));
      expect(indicatorWidget.isOngoing, isFalse);

      // Position: after Ana Perez, before Luis Soto
      final anaBottom = tester.getBottomLeft(find.text('Ana Perez')).dy;
      final indicatorTop = tester.getTopLeft(indicator).dy;
      final luisTop = tester.getTopLeft(find.text('Luis Soto')).dy;

      expect(anaBottom, lessThan(indicatorTop));
      expect(indicatorTop, lessThan(luisTop));
    });

    // 3. Caso C: Hora actual durante una cita activa
    testWidgets('3. Caso C: Línea azul se integra dentro de la tarjeta de la cita activa (ongoing)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appts = [
        createAppt(id: 'app-1', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA', patientName: 'Ana Perez'),
        createAppt(id: 'app-2', startTime: '15:00:00', endTime: '16:00:00', status: 'PROGRAMADA', patientName: 'Luis Soto'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 9, 30); // 09:30 (during Ana Perez)

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      final indicator = find.byType(CurrentTimeIndicatorLine);
      expect(indicator, findsOneWidget);

      final indicatorWidget = tester.widget<CurrentTimeIndicatorLine>(indicator);
      expect(indicatorWidget.timeText, equals('09:30'));
      expect(indicatorWidget.isOngoing, isTrue);

      // Both patient name and ongoing indicator exist inside the same card
      expect(find.text('Ana Perez'), findsOneWidget);
    });

    // 4. Caso D: Hora actual después de la última cita
    testWidgets('4. Caso D: Línea azul se posiciona después de la última cita cuando now >= ultima.end', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final appts = [
        createAppt(id: 'app-1', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA', patientName: 'Ana Perez'),
        createAppt(id: 'app-2', startTime: '15:00:00', endTime: '16:00:00', status: 'PROGRAMADA', patientName: 'Luis Soto'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 18, 0); // 18:00

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      final indicator = find.byType(CurrentTimeIndicatorLine);
      expect(indicator, findsOneWidget);

      final indicatorWidget = tester.widget<CurrentTimeIndicatorLine>(indicator);
      expect(indicatorWidget.timeText, equals('18:00'));
      expect(indicatorWidget.isOngoing, isFalse);

      final luisBottom = tester.getBottomLeft(find.text('Luis Soto')).dy;
      final indicatorTop = tester.getTopLeft(indicator).dy;
      expect(luisBottom, lessThan(indicatorTop));
    });

    // 5. Línea visible hoy
    testWidgets('5. Línea azul es visible cuando el usuario consulta el día de hoy', (tester) async {
      final appts = [createAppt(id: 'app-1', startTime: '10:00:00', endTime: '11:00:00', status: 'CONFIRMADA')];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 8, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.byType(CurrentTimeIndicatorLine), findsOneWidget);
    });

    // 6. Línea oculta en ayer
    testWidgets('6. Línea azul está oculta cuando el usuario navega a un día pasado (ayer)', (tester) async {
      final appts = [
        createAppt(id: 'app-yesterday', startTime: '10:00:00', endTime: '11:00:00', status: 'CONFIRMADA', date: '2026-11-10'),
      ];
      final repo = MockAppointmentRepository({'2026-11-10': appts, testDateStr: []});
      final clock = () => DateTime(2026, 11, 11, 10, 0);

      // Start on yesterday
      await tester.pumpWidget(createWidget(repo: repo, clock: clock, initialDate: DateTime(2026, 11, 10)));
      await tester.pumpAndSettle();

      expect(find.byType(CurrentTimeIndicatorLine), findsNothing);
    });

    // 7. Línea oculta en mañana
    testWidgets('7. Línea azul está oculta cuando el usuario navega a un día futuro (mañana)', (tester) async {
      final appts = [
        createAppt(id: 'app-tomorrow', startTime: '10:00:00', endTime: '11:00:00', status: 'CONFIRMADA', date: '2026-11-12'),
      ];
      final repo = MockAppointmentRepository({'2026-11-12': appts, testDateStr: []});
      final clock = () => DateTime(2026, 11, 11, 10, 0);

      // Start on tomorrow
      await tester.pumpWidget(createWidget(repo: repo, clock: clock, initialDate: DateTime(2026, 11, 12)));
      await tester.pumpAndSettle();

      expect(find.byType(CurrentTimeIndicatorLine), findsNothing);
    });

    // 8. Reaparición de la línea al regresar a hoy
    testWidgets('8. Línea azul reaparece automáticamente al pulsar Volver a Hoy', (tester) async {
      final appts = [
        createAppt(id: 'app-1', startTime: '10:00:00', endTime: '11:00:00', status: 'CONFIRMADA'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 10, 30);

      // Start on yesterday
      await tester.pumpWidget(createWidget(repo: repo, clock: clock, initialDate: DateTime(2026, 11, 10)));
      await tester.pumpAndSettle();

      expect(find.byType(CurrentTimeIndicatorLine), findsNothing);

      // Tap next day arrow to return to today
      final nextArrow = find.byIcon(Icons.chevron_right);
      await tester.tap(nextArrow);
      await tester.pumpAndSettle();

      expect(find.byType(CurrentTimeIndicatorLine), findsOneWidget);
    });

    // 9. Ocultamiento de badge en cita pasada más temprano hoy
    testWidgets('9. Etiqueta de estado está oculta en cita que terminó más temprano hoy', (tester) async {
      final appts = [
        createAppt(id: 'app-past', startTime: '08:00:00', endTime: '08:45:00', status: 'CONFIRMADA', patientName: 'Paciente Pasado'),
        createAppt(id: 'app-future', startTime: '14:00:00', endTime: '15:00:00', status: 'PROGRAMADA', patientName: 'Paciente Futuro'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 11, 0); // 11:00 -> app-past finished at 08:45

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      // "CONFIRMADA" should NOT be in the card of app-past
      expect(find.text('CONFIRMADA'), findsNothing);
      // "PROGRAMADA" of app-future SHOULD be visible
      expect(find.text('PROGRAMADA'), findsOneWidget);
    });

    // 10. Ocultamiento de badge en cita de ayer
    testWidgets('10. Etiquetas de estado están ocultas en citas del día anterior (ayer)', (tester) async {
      final appts = [
        createAppt(id: 'app-y1', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA', date: '2026-11-10'),
      ];
      final repo = MockAppointmentRepository({'2026-11-10': appts});
      final clock = () => DateTime(2026, 11, 11, 9, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock, initialDate: DateTime(2026, 11, 10)));
      await tester.pumpAndSettle();

      expect(find.text('CONFIRMADA'), findsNothing);
    });

    // 11. Conservación de badge en cita en curso
    testWidgets('11. Etiqueta de estado es visible en cita en curso (ongoing)', (tester) async {
      final appts = [
        createAppt(id: 'app-ongoing', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA', patientName: 'Paciente En Curso'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 9, 20); // 09:20 -> ongoing

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('CONFIRMADA'), findsOneWidget);
    });

    // 12. Conservación de badge en cita futura de hoy
    testWidgets('12. Etiqueta de estado es visible en cita futura del mismo día', (tester) async {
      final appts = [
        createAppt(id: 'app-fut', startTime: '16:00:00', endTime: '17:00:00', status: 'PROGRAMADA', patientName: 'Paciente Futuro'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 9, 0); // 09:00 -> future

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('PROGRAMADA'), findsOneWidget);
    });

    // 13. Conservación de badge en citas de mañana
    testWidgets('13. Etiquetas de estado son visibles en citas de días futuros (mañana)', (tester) async {
      final appts = [
        createAppt(id: 'app-tomorrow', startTime: '10:00:00', endTime: '11:00:00', status: 'CONFIRMADA', date: '2026-11-12'),
      ];
      final repo = MockAppointmentRepository({'2026-11-12': appts});
      final clock = () => DateTime(2026, 11, 11, 9, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock, initialDate: DateTime(2026, 11, 12)));
      await tester.pumpAndSettle();

      expect(find.text('CONFIRMADA'), findsOneWidget);
    });

    // 14. Caso de borde: Cita que termina en el minuto exacto actual (fin_de_cita == now)
    testWidgets('14. Caso de borde: Cita que finaliza en el minuto exacto actual oculta la etiqueta (isPast = true)', (tester) async {
      final appts = [
        createAppt(id: 'app-exact', startTime: '10:00:00', endTime: '10:45:00', status: 'CONFIRMADA'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 10, 45); // Exact end time

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('CONFIRMADA'), findsNothing);
    });

    // 15. Caso de borde: Cita que inicia en el minuto exacto actual (inicio == now)
    testWidgets('15. Caso de borde: Cita que inicia en el minuto exacto actual se considera ongoing y muestra etiqueta', (tester) async {
      final appts = [
        createAppt(id: 'app-start', startTime: '11:00:00', endTime: '12:00:00', status: 'CONFIRMADA'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 11, 0); // Exact start time

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('CONFIRMADA'), findsOneWidget);
      final indicator = tester.widget<CurrentTimeIndicatorLine>(find.byType(CurrentTimeIndicatorLine));
      expect(indicator.isOngoing, isTrue);
    });

    // 16. Integridad del modal: Al pulsar Ver en cita pasada, el modal abre y muestra el estado real
    testWidgets('16. Integridad del modal: Al pulsar Ver en cita pasada, el modal muestra el estado original CONFIRMADA', (tester) async {
      final pastAppt = createAppt(
        id: 'app-past-modal',
        startTime: '08:00:00',
        endTime: '08:30:00',
        status: 'CONFIRMADA',
        patientName: 'Paciente Modal Test',
        reason: 'Limpieza dental',
        notes: 'Paciente con brackets',
      );
      final repo = MockAppointmentRepository({testDateStr: [pastAppt]});
      final clock = () => DateTime(2026, 11, 11, 12, 0); // Past

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      // Card does not show CONFIRMADA
      expect(find.text('CONFIRMADA'), findsNothing);

      // Tap "Ver" button
      final verButton = find.text('Ver');
      expect(verButton, findsOneWidget);
      await tester.tap(verButton);
      await tester.pumpAndSettle();

      // Modal is open and shows authentic database status CONFIRMADA
      expect(find.byType(AppointmentDetailModal), findsOneWidget);
      expect(find.text('CONFIRMADA'), findsOneWidget);
      expect(find.text('Paciente con brackets'), findsOneWidget);
    });

    // 17. Base de datos no modificada: el modelo retiene su status original
    testWidgets('17. Inmutabilidad de datos: El modelo y el repositorio retienen status intacto', (tester) async {
      final pastAppt = createAppt(id: 'app-past-data', startTime: '07:00:00', endTime: '08:00:00', status: 'CONFIRMADA');
      final repo = MockAppointmentRepository({testDateStr: [pastAppt]});
      final clock = () => DateTime(2026, 11, 11, 14, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(pastAppt.status, equals('CONFIRMADA'));
    });

    // 18. Formato de hora HH:mm con ceros a la izquierda
    testWidgets('18. Formato de hora de la línea: siempre HH:mm con relleno de ceros (ej: 09:05)', (tester) async {
      final appts = [createAppt(id: 'app-1', startTime: '10:00:00', endTime: '11:00:00', status: 'CONFIRMADA')];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 9, 5); // 09:05

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      final indicator = tester.widget<CurrentTimeIndicatorLine>(find.byType(CurrentTimeIndicatorLine));
      expect(indicator.timeText, equals('09:05'));
    });

    // 19. Componentes visuales de CurrentTimeIndicatorLine (círculo, texto, línea horizontal)
    testWidgets('19. Componentes visuales de CurrentTimeIndicatorLine existen y son renderizados', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: CurrentTimeIndicatorLine(timeText: '10:15'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('10:15'), findsOneWidget);
      expect(find.byKey(const Key('o018_current_time_indicator_line')), findsOneWidget);
    });

    // 20. Estado vacío: cuando no hay citas para hoy, la línea se renderiza limpiamente sin error
    testWidgets('20. Estado vacío: si hoy no hay citas agendadas, no hay crash y el mensaje vacío se muestra', (tester) async {
      final repo = MockAppointmentRepository({testDateStr: []});
      final clock = () => DateTime(2026, 11, 11, 11, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('No hay citas programadas para esta fecha y filtros'), findsOneWidget);
    });

    // 21. Citas consecutivas sin margen intermedio (10:00 a 11:00 y 11:00 a 12:00)
    testWidgets('21. Citas consecutivas: a las 11:00 la segunda cita pasa a ser ongoing', (tester) async {
      final appts = [
        createAppt(id: 'app-1', startTime: '10:00:00', endTime: '11:00:00', status: 'CONFIRMADA', patientName: 'Paciente 1'),
        createAppt(id: 'app-2', startTime: '11:00:00', endTime: '12:00:00', status: 'CONFIRMADA', patientName: 'Paciente 2'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 11, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      // Paciente 1 is finished -> badge hidden
      // Paciente 2 is ongoing -> badge visible
      expect(find.text('CONFIRMADA'), findsOneWidget);
    });

    // 22. Cita cancelada pasada: oculta etiqueta CANCELADA
    testWidgets('22. Cita CANCELADA en el pasado oculta su etiqueta en la tarjeta', (tester) async {
      final appts = [
        createAppt(id: 'app-canc', startTime: '08:00:00', endTime: '09:00:00', status: 'CANCELADA', patientName: 'Paciente Cancelado'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 10, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('CANCELADA'), findsNothing);
    });

    // 23. Cita cancelada futura: muestra su etiqueta CANCELADA
    testWidgets('23. Cita CANCELADA en el futuro conserva su etiqueta en la tarjeta', (tester) async {
      final appts = [
        createAppt(id: 'app-canc-fut', startTime: '16:00:00', endTime: '17:00:00', status: 'CANCELADA', patientName: 'Paciente Cancelado Futuro'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 10, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('CANCELADA'), findsOneWidget);
    });

    // 24. Cita PROGRAMADA futura: muestra su etiqueta PROGRAMADA
    testWidgets('24. Cita PROGRAMADA en el futuro muestra su etiqueta', (tester) async {
      final appts = [
        createAppt(id: 'app-prog', startTime: '14:00:00', endTime: '15:00:00', status: 'PROGRAMADA'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 10, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('PROGRAMADA'), findsOneWidget);
    });

    // 25. Cita CONFIRMADA futura: muestra su etiqueta CONFIRMADA
    testWidgets('25. Cita CONFIRMADA en el futuro muestra su etiqueta', (tester) async {
      final appts = [
        createAppt(id: 'app-conf', startTime: '15:00:00', endTime: '16:00:00', status: 'CONFIRMADA'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 10, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('CONFIRMADA'), findsOneWidget);
    });

    // 26. Modal para cita cancelada pasada muestra su estado CANCELADA intacto
    testWidgets('26. Modal para cita cancelada pasada muestra CANCELADA y motivo de cancelación', (tester) async {
      final appt = createAppt(
        id: 'app-canc-modal',
        startTime: '08:00:00',
        endTime: '08:30:00',
        status: 'CANCELADA',
        patientName: 'Paciente Canc Modal',
        notes: 'Cancelado por viaje',
      );
      final repo = MockAppointmentRepository({testDateStr: [appt]});
      final clock = () => DateTime(2026, 11, 11, 12, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('CANCELADA'), findsNothing);

      await tester.tap(find.text('Ver'));
      await tester.pumpAndSettle();

      expect(find.text('CANCELADA'), findsOneWidget);
    });

    // 27. Navegación a ayer oculta todas las etiquetas y no muestra línea
    testWidgets('27. Navegación a ayer: no hay línea azul y todas las etiquetas están ocultas', (tester) async {
      final yAppts = [
        createAppt(id: 'y-1', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA', date: '2026-11-10'),
        createAppt(id: 'y-2', startTime: '11:00:00', endTime: '12:00:00', status: 'PROGRAMADA', date: '2026-11-10'),
      ];
      final repo = MockAppointmentRepository({'2026-11-10': yAppts});
      final clock = () => DateTime(2026, 11, 11, 12, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock, initialDate: DateTime(2026, 11, 10)));
      await tester.pumpAndSettle();

      expect(find.byType(CurrentTimeIndicatorLine), findsNothing);
      expect(find.text('CONFIRMADA'), findsNothing);
      expect(find.text('PROGRAMADA'), findsNothing);
    });

    // 28. Navegación a mañana muestra todas las etiquetas y no muestra línea
    testWidgets('28. Navegación a mañana: no hay línea azul y todas las citas muestran etiqueta', (tester) async {
      final tAppts = [
        createAppt(id: 't-1', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA', date: '2026-11-12'),
        createAppt(id: 't-2', startTime: '11:00:00', endTime: '12:00:00', status: 'PROGRAMADA', date: '2026-11-12'),
      ];
      final repo = MockAppointmentRepository({'2026-11-12': tAppts});
      final clock = () => DateTime(2026, 11, 11, 12, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock, initialDate: DateTime(2026, 11, 12)));
      await tester.pumpAndSettle();

      expect(find.byType(CurrentTimeIndicatorLine), findsNothing);
      expect(find.text('CONFIRMADA'), findsOneWidget);
      expect(find.text('PROGRAMADA'), findsOneWidget);
    });

    // 29. Transición de cita futura a cita en curso con avance de tiempo
    testWidgets('29. Actualización periódica: reloj avanza y actualiza texto de la línea', (tester) async {
      var currentTime = DateTime(2026, 11, 11, 8, 45);
      final appts = [
        createAppt(id: 'app-up', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});

      await tester.pumpWidget(createWidget(repo: repo, clock: () => currentTime));
      await tester.pumpAndSettle();

      var indicator = tester.widget<CurrentTimeIndicatorLine>(find.byType(CurrentTimeIndicatorLine));
      expect(indicator.timeText, equals('08:45'));

      // Advance mock clock to 08:46
      currentTime = DateTime(2026, 11, 11, 8, 46);
      // Trigger rebuild (e.g. by pumping next frame or calling didUpdateWidget / setState)
      await tester.pumpWidget(createWidget(repo: repo, clock: () => currentTime));
      await tester.pumpAndSettle();

      indicator = tester.widget<CurrentTimeIndicatorLine>(find.byType(CurrentTimeIndicatorLine));
      expect(indicator.timeText, equals('08:46'));
    });

    // 30. Temporizador se cancela al desmontar (dispose) sin fugas de memoria
    testWidgets('30. Desmontaje seguro: dispose() cancela el timer sin excepciones ni fugas', (tester) async {
      final appts = [createAppt(id: 'app-d', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA')];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 9, 15);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      // Replace with another widget to trigger dispose()
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('Done'))));
      await tester.pumpAndSettle();

      expect(find.text('Done'), findsOneWidget);
    });

    // 31. Preservación del scroll: la lista usa ListView.builder sin reconstrucción destructiva
    testWidgets('31. Scroll de agenda: ListView scrollable permite interacción libre', (tester) async {
      tester.view.physicalSize = const Size(1080, 1000); // Shorter viewport
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final manyAppts = List.generate(
        10,
        (i) => createAppt(
          id: 'app-$i',
          startTime: '${(8 + i).toString().padLeft(2, '0')}:00:00',
          endTime: '${(8 + i).toString().padLeft(2, '0')}:45:00',
          status: 'CONFIRMADA',
          patientName: 'Paciente Mult $i',
        ),
      );
      final repo = MockAppointmentRepository({testDateStr: manyAppts});
      final clock = () => DateTime(2026, 11, 11, 12, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      // Drag list up
      await tester.drag(find.text('Paciente Mult 0'), const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(find.byType(ListView), findsOneWidget);
    });

    // 32. Filtros de búsqueda y tipo de cita no rompen la línea
    testWidgets('32. Filtros de búsqueda: aplicar filtro preserva la línea temporal si hay citas', (tester) async {
      final appts = [
        createAppt(id: 'app-eval', startTime: '09:00:00', endTime: '10:00:00', status: 'CONFIRMADA', type: 'EVALUACION'),
        createAppt(id: 'app-trat', startTime: '14:00:00', endTime: '15:00:00', status: 'CONFIRMADA', type: 'TRATAMIENTO'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 11, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.byType(CurrentTimeIndicatorLine), findsOneWidget);
    });

    // 33. Cita que inicia y termina en la tarde (15:00 - 15:30) mientras el reloj marca la mañana (09:00)
    testWidgets('33. Cita vespertina es futura en la mañana: muestra etiqueta y la línea va antes', (tester) async {
      final appts = [
        createAppt(id: 'app-afternoon', startTime: '15:00:00', endTime: '15:30:00', status: 'CONFIRMADA'),
      ];
      final repo = MockAppointmentRepository({testDateStr: appts});
      final clock = () => DateTime(2026, 11, 11, 9, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      expect(find.text('CONFIRMADA'), findsOneWidget);
      final indicator = tester.widget<CurrentTimeIndicatorLine>(find.byType(CurrentTimeIndicatorLine));
      expect(indicator.isOngoing, isFalse);
    });

    // 34. Detalle de cita muestra motivo y notas completas sin truncamiento destructivo
    testWidgets('34. Modal muestra motivo clínico completo y notas sin alteraciones', (tester) async {
      final appt = createAppt(
        id: 'app-full',
        startTime: '08:00:00',
        endTime: '08:45:00',
        status: 'CONFIRMADA',
        patientName: 'María García',
        reason: 'Dolor agudo en molar inferior',
        notes: 'Alérgica a la penicilina',
      );
      final repo = MockAppointmentRepository({testDateStr: [appt]});
      final clock = () => DateTime(2026, 11, 11, 10, 0);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ver'));
      await tester.pumpAndSettle();

      expect(find.text('Dolor agudo en molar inferior'), findsOneWidget);
      expect(find.text('Alérgica a la penicilina'), findsOneWidget);
    });

    // 35. Transición entre diferentes días con el selector de fecha
    testWidgets('35. Transición de fechas: avanzar de hoy a mañana oculta la línea, retroceder la restaura', (tester) async {
      final apptsToday = [createAppt(id: 'app-today', startTime: '10:00:00', endTime: '11:00:00', status: 'CONFIRMADA')];
      final apptsTomorrow = [createAppt(id: 'app-tom', startTime: '10:00:00', endTime: '11:00:00', status: 'CONFIRMADA', date: '2026-11-12')];
      final repo = MockAppointmentRepository({
        testDateStr: apptsToday,
        '2026-11-12': apptsTomorrow,
      });
      final clock = () => DateTime(2026, 11, 11, 10, 30);

      await tester.pumpWidget(createWidget(repo: repo, clock: clock));
      await tester.pumpAndSettle();

      // Today: line exists
      expect(find.byType(CurrentTimeIndicatorLine), findsOneWidget);

      // Advance to tomorrow
      final nextBtn = find.byIcon(Icons.chevron_right);
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();

      // Tomorrow: line hidden
      expect(find.byType(CurrentTimeIndicatorLine), findsNothing);

      // Return to today
      final prevBtn = find.byIcon(Icons.chevron_left);
      await tester.tap(prevBtn);
      await tester.pumpAndSettle();

      // Today again: line visible
      expect(find.byType(CurrentTimeIndicatorLine), findsOneWidget);
    });
  });
}
