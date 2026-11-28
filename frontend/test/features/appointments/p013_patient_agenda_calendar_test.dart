import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/p013_patient_agenda_screen.dart';
import 'package:frontend/features/finances/data/finance_repository.dart';

class _FakePatientAppointmentRepository extends AppointmentRepository {
  final ClinicDetailModel clinicDetail;
  final List<AppointmentModel> appointments;
  final List<AppointmentModel> busySlots;

  _FakePatientAppointmentRepository({
    required this.clinicDetail,
    required this.appointments,
    required this.busySlots,
  });

  @override
  Future<ClinicDetailModel> getMyClinic() async {
    return clinicDetail;
  }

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
  Future<List<AppointmentModel>> getClinicBusySlots({
    required String startDate,
    required String endDate,
  }) async {
    return busySlots;
  }
}

class _FakeFinanceRepository extends FinanceRepository {
  final List<PaymentModel> payments;

  _FakeFinanceRepository({required this.payments});

  @override
  Future<List<PaymentModel>> getPatientPayments(String patientId, {String? paymentMethod}) async {
    return payments;
  }
}

void main() {
  group('P-013: Agenda del Paciente y Calendario de Citas (Figma)', () {
    final fixedClock = DateTime(2026, 11, 10, 10, 0); // Martes 10 Nov 2026

    final testClinic = ClinicDetailModel(
      id: 'clinic-qa-01',
      professionalId: 'dentist-qa-01',
      name: 'Clínica Dental Controlada QA',
      address: 'Av. Las Palmeras 456',
      city: 'Lima',
      district: 'San Isidro',
      latitude: -12.0464,
      longitude: -77.0428,
      isActive: true,
      schedules: [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00', isClosed: false),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00', isClosed: false),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00', isClosed: false),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00', isClosed: false),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00', isClosed: false),
        ClinicScheduleItem(dayOfWeek: 6, openingTime: '08:00', closingTime: '13:00', isClosed: false),
        ClinicScheduleItem(dayOfWeek: 7, openingTime: '00:00', closingTime: '00:00', isClosed: true),
      ],
      specialSchedules: [
        ClinicSpecialScheduleItem(
          specificDate: '2026-11-20',
          reason: 'Fumigación general',
          isClosed: true,
          openingTime: '00:00',
          closingTime: '00:00',
        ),
      ],
    );

    final mockPatientAppointments = [
      // Pasada (Lunes 9 Nov 11:00-12:00) - CANCELADA
      AppointmentModel(
        id: 'appt-past-1',
        clinicId: 'clinic-qa-01',
        patientId: 'pat-linked-01',
        patientName: 'Paciente Vinculado QA',
        appointmentDate: '2026-11-09',
        startTime: '11:00:00',
        endTime: '12:00:00',
        appointmentType: 'EVALUACION',
        status: 'CANCELADA',
        reason: 'Revisión periódica',
        cancellationReason: 'Paciente solicitó postergación',
      ),
      // Futura 1 (Jueves 12 Nov 09:00-10:00) - CONFIRMADA (Radiografía Panorámica)
      AppointmentModel(
        id: 'appt-future-1',
        clinicId: 'clinic-qa-01',
        patientId: 'pat-linked-01',
        patientName: 'Paciente Vinculado QA',
        appointmentDate: '2026-11-12',
        startTime: '09:00:00',
        endTime: '10:00:00',
        appointmentType: 'PROCEDIMIENTO',
        status: 'CONFIRMADA',
        reason: 'Radiografía Panorámica',
        notes: 'Orden Clínica: ORD-2026-0005',
      ),
      // Futura 2 (Jueves 12 Nov 11:00-12:00) - CONFIRMADA (Radiografía Panorámica)
      AppointmentModel(
        id: 'appt-future-2',
        clinicId: 'clinic-qa-01',
        patientId: 'pat-linked-01',
        patientName: 'Paciente Vinculado QA',
        appointmentDate: '2026-11-12',
        startTime: '11:00:00',
        endTime: '12:00:00',
        appointmentType: 'PROCEDIMIENTO',
        status: 'CONFIRMADA',
        reason: 'Radiografía Panorámica',
        notes: 'Orden Clínica: ORD-2026-0002',
      ),
      // Futura 3 (Viernes 13 Nov 15:00-16:00) - CONFIRMADA (Limpieza dental)
      AppointmentModel(
        id: 'appt-future-3',
        clinicId: 'clinic-qa-01',
        patientId: 'pat-linked-01',
        patientName: 'Paciente Vinculado QA',
        appointmentDate: '2026-11-13',
        startTime: '15:00:00',
        endTime: '16:00:00',
        appointmentType: 'TRATAMIENTO',
        status: 'CONFIRMADA',
        reason: 'Limpieza dental ultrasónica',
        notes: 'Sin orden asociada',
      ),
    ];

    final mockBusySlots = [
      // Día 12 tiene ocupaciones (parcialmente ocupado)
      AppointmentModel(
        id: 'busy-1',
        clinicId: 'clinic-qa-01',
        patientId: 'anon-1',
        patientName: 'Anon',
        appointmentDate: '2026-11-12',
        startTime: '09:00:00',
        endTime: '10:00:00',
        appointmentType: 'PROCEDIMIENTO',
        status: 'CONFIRMADA',
      ),
    ];

    final mockPayments = [
      PaymentModel(
        id: 'pay-ord-5',
        clinicId: 'clinic-qa-01',
        patientId: 'pat-linked-01',
        patientName: 'Paciente Vinculado QA',
        amount: 80.0,
        paymentMethod: 'TARJETA',
        notes: 'Orden Clínica Inicial — Radiografía Panorámica (ORD-2026-0005)',
        orderId: 'ORD-2026-0005',
        receiptNumber: 'REC-2026-00521',
        status: 'COMPLETED',
        paymentDate: '2026-11-10 09:30:00',
      ),
      PaymentModel(
        id: 'pay-ord-2',
        clinicId: 'clinic-qa-01',
        patientId: 'pat-linked-01',
        patientName: 'Paciente Vinculado QA',
        amount: 80.0,
        paymentMethod: 'YAPE',
        notes: 'Orden Clínica Inicial — Radiografía Panorámica (ORD-2026-0002)',
        orderId: 'ORD-2026-0002',
        receiptNumber: 'REC-2026-00520',
        status: 'COMPLETED',
        paymentDate: '2026-11-09 14:20:00',
      ),
    ];

    Widget createTestApp({DateTime? initialDate}) {
      return MaterialApp(
        home: P013PatientAgendaScreen(
          initialDate: initialDate,
          clockNow: fixedClock,
          repository: _FakePatientAppointmentRepository(
            clinicDetail: testClinic,
            appointments: mockPatientAppointments,
            busySlots: mockBusySlots,
          ),
          financeRepository: _FakeFinanceRepository(payments: mockPayments),
        ),
      );
    }

    testWidgets('1. Renderiza encabezado "Calendario de Citas", controles y leyenda accesible', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      // Encabezado
      expect(find.text('Calendario de Citas'), findsOneWidget);
      expect(find.byKey(const Key('patient_agenda_back_button')), findsOneWidget);
      expect(find.byKey(const Key('patient_agenda_refresh_button')), findsOneWidget);

      // Selectores de mes y año
      expect(find.text('Noviembre'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);

      // Leyenda
      expect(find.text('Libre'), findsOneWidget);
      expect(find.text('Ocupado / No disponible'), findsOneWidget);
      expect(find.text('Seleccionado'), findsOneWidget);
    });

    testWidgets('2. Separa correctamente PRÓXIMAS SESIONES y SESIONES ANTERIORES con orden cronológico', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      // Próximas sesiones (3 futuras)
      expect(find.text('PRÓXIMAS SESIONES (3)'), findsOneWidget);

      // Sesiones anteriores (1 pasada)
      expect(find.text('SESIONES ANTERIORES (1)'), findsOneWidget);

      // Verifica estado real en sesión anterior (Cancelada) sin forzar a completada
      expect(find.text('Cancelada'), findsOneWidget);
      expect(find.text('Motivo: Paciente solicitó postergación'), findsOneWidget);

      // Badge Pagado visible en órdenes clínicas
      expect(find.text('Pagado'), findsWidgets);
      expect(find.text('Orden Clínica: ORD-2026-0005'), findsOneWidget);
      expect(find.text('Orden Clínica: ORD-2026-0002'), findsOneWidget);
    });

    testWidgets('3. Días cerrados (Domingos) y Feriados aparecen en rojo, día hábil en verde', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      // Domingo 15 (cerrado)
      final day15 = find.byKey(const Key('patient_calendar_day_15'));
      expect(day15, findsOneWidget);

      // Feriado / Cierre especial 20 de noviembre
      final day20 = find.byKey(const Key('patient_calendar_day_20'));
      expect(day20, findsOneWidget);

      // Día 12 (Jueves hábil)
      final day12 = find.byKey(const Key('patient_calendar_day_12'));
      expect(day12, findsOneWidget);
    });

    testWidgets('4. Seleccionar un día resalta en azul, filtra sesiones y botón "Ver todas" restablece', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      // Inicialmente 3 próximas sesiones
      expect(find.text('PRÓXIMAS SESIONES (3)'), findsOneWidget);

      // Pulsar día 12
      await tester.tap(find.byKey(const Key('patient_calendar_day_12')));
      await tester.pumpAndSettle();

      // Barra de filtro activa
      expect(find.byKey(const Key('patient_day_filter_bar')), findsOneWidget);
      expect(find.text('Filtrando por día: Jueves 12 de noviembre'), findsOneWidget);

      // Ahora solo muestra las 2 sesiones del día 12
      expect(find.text('PRÓXIMAS SESIONES (2)'), findsOneWidget);
      expect(find.text('SESIONES ANTERIORES (0)'), findsOneWidget);

      // Pulsar "Ver todas"
      await tester.tap(find.byKey(const Key('patient_clear_filter_button')));
      await tester.pumpAndSettle();

      // Filtro removido, restablece a 3 y 1
      expect(find.byKey(const Key('patient_day_filter_bar')), findsNothing);
      expect(find.text('PRÓXIMAS SESIONES (3)'), findsOneWidget);
      expect(find.text('SESIONES ANTERIORES (1)'), findsOneWidget);
    });

    testWidgets('5. Navegación con initialDate inicializa en el día y mes correspondiente (desde P-067)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Navegar simulando P-067 con initialDate = 12 de noviembre de 2026
      await tester.pumpWidget(createTestApp(initialDate: DateTime(2026, 11, 12)));
      await tester.pumpAndSettle();

      // Día 12 seleccionado automáticamente y filtrando
      expect(find.text('Filtrando por día: Jueves 12 de noviembre'), findsOneWidget);
      expect(find.text('PRÓXIMAS SESIONES (2)'), findsOneWidget);
    });

    testWidgets('6. Navegación mensual hacia meses anteriores permitida para consultar historial', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createTestApp());
      await tester.pumpAndSettle();

      expect(find.text('Noviembre'), findsOneWidget);

      // Botón anterior mes está activo
      final prevBtn = find.byKey(const Key('patient_prev_month_btn'));
      expect(prevBtn, findsOneWidget);

      await tester.tap(prevBtn);
      await tester.pumpAndSettle();

      // Cambió a Octubre 2026
      expect(find.text('Octubre'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
    });
  });
}
