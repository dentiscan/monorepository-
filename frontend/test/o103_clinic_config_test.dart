import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/account/presentation/o103_clinic_config_screen.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/registration/presentation/screens/o029_clinic_map_screen.dart';

class _TrackingAppointmentRepository extends AppointmentRepository {
  bool updateSettingsCalled = false;
  bool updateSchedulesCalled = false;
  Map<String, dynamic>? lastSettingsPayload;
  List<Map<String, dynamic>>? lastSchedulesPayload;
  List<ClinicScheduleItem>? customSchedules;

  _TrackingAppointmentRepository({this.customSchedules}) : super(isTest: true);

  @override
  Future<ClinicDetailModel> getMyClinic() async {
    return ClinicDetailModel(
      id: 'clinic-123',
      professionalId: 'prof-123',
      name: 'Clínica Dental Controlada QA',
      address: 'Jr. Dos de Mayo 123',
      city: 'Huánuco',
      district: 'Huánuco',
      latitude: -9.9306,
      longitude: -76.2422,
      isActive: true,
      schedules: customSchedules ?? [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 6, openingTime: '09:00', closingTime: '13:00'),
        ClinicScheduleItem(dayOfWeek: 7, isClosed: true),
      ],
      specialSchedules: [
        ClinicSpecialScheduleItem(
          specificDate: '2026-11-01',
          reason: 'Día de Todos los Santos',
          isClosed: true,
        ),
      ],
    );
  }

  @override
  Future<Map<String, dynamic>> updateMyClinicSettings({
    String? name,
    String? address,
    String? city,
    String? district,
    String? reference,
    double? latitude,
    double? longitude,
  }) async {
    updateSettingsCalled = true;
    lastSettingsPayload = {
      'name': name,
      'address': address,
      'latitude': latitude,
      'longitude': longitude,
    };
    return {'message': 'Configuración de clínica actualizada exitosamente'};
  }

  @override
  Future<ClinicDetailModel> updateMyClinicSchedules({
    required List<Map<String, dynamic>> schedules,
    List<Map<String, dynamic>>? specialSchedules,
  }) async {
    updateSchedulesCalled = true;
    lastSchedulesPayload = schedules;
    return getMyClinic();
  }
}

void main() {
  group('Algoritmo de Resumen Dinámico de Atención (buildAttentionSummaryDetails)', () {
    test('Caso A: Lunes a viernes habilitados (homogéneo 08:00–18:00, fin de semana cerrado)', () {
      final schedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 6, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 7, isClosed: true),
      ];
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      expect(res.daysLabel, 'Lunes a viernes');
      expect(res.isVariable, isFalse);
      expect(res.primaryText, 'Lunes a viernes · 08:00–18:00');
      expect(res.secondaryText, isNull);
      expect(res.fullText, 'Lunes a viernes · 08:00–18:00');
    });

    test('Caso A: Lunes a viernes habilitados con horario variable (Martes cierra a las 13:00)', () {
      final schedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '13:00'),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 6, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 7, isClosed: true),
      ];
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      expect(res.daysLabel, 'Lunes a viernes');
      expect(res.isVariable, isTrue);
      expect(res.primaryText, 'Lunes a viernes · Horario variable');
      // Apertura: 480*5/5 = 480 min (08:00)
      // Cierre: (1080*4 + 780)/5 = (4320 + 780)/5 = 5100/5 = 1020 min (17:00)
      expect(res.secondaryText, 'Promedio aprox.: 08:00–17:00');
      expect(res.averageRange, '08:00–17:00');
    });

    test('Caso B: Lunes a sábado habilitados (homogéneo 08:00–18:00, domingo cerrado)', () {
      final schedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 6, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 7, isClosed: true),
      ];
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      expect(res.daysLabel, 'Lunes a sábado');
      expect(res.isVariable, isFalse);
      expect(res.primaryText, 'Lunes a sábado · 08:00–18:00');
      expect(res.secondaryText, isNull);
    });

    test('Caso B: Lunes a sábado habilitados con promedio exacto (Ejemplo de requerimiento: LV 08-18, Sáb 10-14)', () {
      final schedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 6, openingTime: '10:00', closingTime: '14:00'),
        ClinicScheduleItem(dayOfWeek: 7, isClosed: true),
      ];
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      expect(res.daysLabel, 'Lunes a sábado');
      expect(res.isVariable, isTrue);
      expect(res.primaryText, 'Lunes a sábado · Horario variable');
      // Apertura: (5 * 480 + 600) / 6 = 3000 / 6 = 500 min = 08:20
      // Cierre: (5 * 1080 + 840) / 6 = 6240 / 6 = 1040 min = 17:20
      expect(res.secondaryText, 'Promedio aprox.: 08:20–17:20');
      expect(res.averageRange, '08:20–17:20');
    });

    test('Caso C: Lunes a domingo todos habilitados (homogéneo 09:00–19:00)', () {
      final schedules = List.generate(
        7,
        (i) => ClinicScheduleItem(dayOfWeek: i + 1, openingTime: '09:00', closingTime: '19:00'),
      );
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      expect(res.daysLabel, 'Lunes a domingo');
      expect(res.isVariable, isFalse);
      expect(res.primaryText, 'Lunes a domingo · 09:00–19:00');
      expect(res.secondaryText, isNull);
    });

    test('Caso C: Lunes a domingo habilitados con horario variable', () {
      final schedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 6, openingTime: '09:00', closingTime: '14:00'),
        ClinicScheduleItem(dayOfWeek: 7, openingTime: '09:00', closingTime: '13:00'),
      ];
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      expect(res.daysLabel, 'Lunes a domingo');
      expect(res.isVariable, isTrue);
      expect(res.primaryText, 'Lunes a domingo · Horario variable');
      expect(res.secondaryText, isNotNull);
    });

    test('Caso D: Días discontinuos (Lunes, Miércoles, Viernes y Domingo)', () {
      final schedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '16:00'),
        ClinicScheduleItem(dayOfWeek: 2, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '16:00'),
        ClinicScheduleItem(dayOfWeek: 4, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '16:00'),
        ClinicScheduleItem(dayOfWeek: 6, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 7, openingTime: '08:00', closingTime: '16:00'),
      ];
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      expect(res.daysLabel, 'Lunes, miércoles, viernes y domingo');
      expect(res.isVariable, isFalse);
      expect(res.primaryText, 'Lunes, miércoles, viernes y domingo · 08:00–16:00');
    });

    test('Caso D2: Dos días discontinuos (Lunes y Sábado)', () {
      final schedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 3, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 4, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 5, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 6, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 7, isClosed: true),
      ];
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      expect(res.daysLabel, 'Lunes y sábado');
      expect(res.isVariable, isFalse);
      expect(res.primaryText, 'Lunes y sábado · 08:00–18:00');
    });

    test('Caso E: Todos los días deshabilitados (isClosed = true)', () {
      final schedules = List.generate(
        7,
        (i) => ClinicScheduleItem(dayOfWeek: i + 1, isClosed: true),
      );
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      expect(res.primaryText, 'Sin horario de atención configurado');
      expect(res.secondaryText, isNull);
      expect(res.daysLabel, 'Sin horario');
    });

    test('Caso E2: Lista vacía', () {
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails([]);
      expect(res.primaryText, 'Sin horario de atención configurado');
      expect(res.secondaryText, isNull);
    });

    test('Caso Un solo día habilitado (Solo Lunes o Solo Sábado)', () {
      final onlyMonday = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 3, isClosed: true),
      ];
      final resMon = O103ClinicConfigScreen.buildAttentionSummaryDetails(onlyMonday);
      expect(resMon.daysLabel, 'Lunes');
      expect(resMon.primaryText, 'Lunes · 08:00–18:00');
      expect(resMon.isVariable, isFalse);

      final onlySat = [
        ClinicScheduleItem(dayOfWeek: 6, openingTime: '09:00', closingTime: '13:00'),
      ];
      final resSat = O103ClinicConfigScreen.buildAttentionSummaryDetails(onlySat);
      expect(resSat.daysLabel, 'Sábado');
      expect(resSat.primaryText, 'Sábado · 09:00–13:00');
      expect(resSat.isVariable, isFalse);
    });

    test('Días cerrados no distorsionan el promedio (se excluyen de la división)', () {
      // Mon-Fri 08:00–18:00, Sat 10:00–14:00, Sun Cerrado
      final schedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 6, openingTime: '10:00', closingTime: '14:00'),
        ClinicScheduleItem(dayOfWeek: 7, isClosed: true),
      ];
      final res = O103ClinicConfigScreen.buildAttentionSummaryDetails(schedules);
      // El divisor debe ser 6, no 7.
      expect(res.secondaryText, 'Promedio aprox.: 08:20–17:20');
    });

    test('buildAttentionSummary retrocompatible retorna primaryText', () {
      final schedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00'),
      ];
      expect(O103ClinicConfigScreen.buildAttentionSummary(schedules), 'Lunes a martes · 08:00–18:00');
    });
  });

  group('O-103 Configurar Clínica Unificada Widget Tests', () {
    testWidgets('Renderiza encabezado, pestañas segmentadas Ubicación y Horarios, y resumen variable con promedio', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockRepo = _TrackingAppointmentRepository();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: O103ClinicConfigScreen(repository: mockRepo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Encabezado y subtítulo
      expect(find.text('Configurar clínica'), findsOneWidget);
      expect(find.text('Ubicación y horario'), findsOneWidget);
      expect(find.byKey(const Key('clinic_config_back_btn')), findsOneWidget);

      // Selector segmentado superior
      expect(find.byKey(const Key('clinic_tab_location')), findsOneWidget);
      expect(find.byKey(const Key('clinic_tab_schedules')), findsOneWidget);

      // Campos de la pestaña Ubicación
      expect(find.text('NOMBRE'), findsOneWidget);
      expect(find.text('Clínica Dental Controlada QA'), findsOneWidget);

      expect(find.text('DIRECCIÓN'), findsOneWidget);
      expect(find.text('Jr. Dos de Mayo 123'), findsOneWidget);

      expect(find.text('ATENCIÓN'), findsOneWidget);
      expect(find.byKey(const Key('clinic_schedule_summary_text')), findsOneWidget);
      // Con sábado abierto (09:00-13:00) y L-V (08:00-18:00), el resumen dinámico muestra:
      expect(find.text('Lunes a sábado · Horario variable'), findsOneWidget);
      expect(find.byKey(const Key('clinic_schedule_average_text')), findsOneWidget);
      expect(find.text('Promedio aprox.: 08:10–17:10'), findsOneWidget);

      // Badge de coordenadas GPS
      expect(find.byKey(const Key('clinic_gps_badge')), findsOneWidget);
      expect(find.textContaining('Coordenadas GPS: -9.930600, -76.242200'), findsOneWidget);

      // Botón principal de acción
      expect(find.byKey(const Key('select_location_button')), findsOneWidget);

      // Ausencia de botones eliminados de O-103
      expect(find.byKey(const Key('edit_schedules_button')), findsNothing);
      expect(find.byKey(const Key('save_clinic_config_button')), findsNothing);
      expect(find.byKey(const Key('cancel_clinic_config_button')), findsNothing);
    });

    testWidgets('Clínica con horario homogéneo muestra solo primaryText sin línea de promedio', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final homogeneousSchedules = [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 6, isClosed: true),
        ClinicScheduleItem(dayOfWeek: 7, isClosed: true),
      ];

      final mockRepo = _TrackingAppointmentRepository(customSchedules: homogeneousSchedules);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: O103ClinicConfigScreen(repository: mockRepo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('clinic_schedule_summary_text')), findsOneWidget);
      expect(find.text('Lunes a viernes · 08:00–18:00'), findsOneWidget);
      expect(find.byKey(const Key('clinic_schedule_average_text')), findsNothing);
    });

    testWidgets('Clínica con todos los días deshabilitados muestra Sin horario de atención configurado', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final closedSchedules = List.generate(
        7,
        (i) => ClinicScheduleItem(dayOfWeek: i + 1, isClosed: true),
      );

      final mockRepo = _TrackingAppointmentRepository(customSchedules: closedSchedules);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: O103ClinicConfigScreen(repository: mockRepo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('clinic_schedule_summary_text')), findsOneWidget);
      expect(find.text('Sin horario de atención configurado'), findsOneWidget);
      expect(find.byKey(const Key('clinic_schedule_average_text')), findsNothing);
    });

    testWidgets('Cambiar al apartado Horarios muestra la pantalla existente y al volver preserva los datos', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockRepo = _TrackingAppointmentRepository();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: O103ClinicConfigScreen(repository: mockRepo),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tocar la pestaña Horarios
      await tester.tap(find.byKey(const Key('clinic_tab_schedules')));
      await tester.pumpAndSettle();

      // Verifica elementos de la pantalla de Horarios de Atención
      expect(find.text('Lunes'), findsOneWidget);
      expect(find.text('Martes'), findsOneWidget);
      expect(find.text('Miércoles'), findsOneWidget);
      expect(find.text('Jueves'), findsOneWidget);
      expect(find.text('Viernes'), findsOneWidget);
      expect(find.text('Fines de Semana'), findsOneWidget);
      expect(find.text('Feriados y Excepciones'), findsOneWidget);
      expect(find.byKey(const Key('save_schedules_btn')), findsOneWidget);

      // Regresar a la pestaña Ubicación
      await tester.tap(find.byKey(const Key('clinic_tab_location')));
      await tester.pumpAndSettle();

      // Datos preservados
      expect(find.text('Clínica Dental Controlada QA'), findsOneWidget);
      expect(find.text('Jr. Dos de Mayo 123'), findsOneWidget);
      expect(find.text('Lunes a sábado · Horario variable'), findsOneWidget);
      expect(find.text('Promedio aprox.: 08:10–17:10'), findsOneWidget);
    });

    testWidgets('O029ClinicMapScreen en modo edición muestra clínica y al confirmar persiste en backend', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockRepo = _TrackingAppointmentRepository();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: O029ClinicMapScreen(
              isEditMode: true,
              clinicName: 'Clínica Dental Controlada QA',
              initialAddress: 'Jr. Dos de Mayo 123',
              initialLatitude: -9.9306,
              initialLongitude: -76.2422,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Verifica datos en la tarjeta inferior
      expect(find.text('Clínica Dental Controlada QA'), findsWidgets);
      expect(find.textContaining('Lat: -9.93060, Lng: -76.24220'), findsOneWidget);
      expect(find.textContaining('Referencia: Jr. Dos de Mayo 123'), findsOneWidget);

      // Confirmar ubicación
      await tester.tap(find.byKey(const Key('confirm_location_button')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      // Comprueba persistencia en backend
      expect(mockRepo.updateSettingsCalled, isTrue);
      expect(mockRepo.lastSettingsPayload?['latitude'], -9.9306);
      expect(mockRepo.lastSettingsPayload?['longitude'], -76.2422);
      expect(mockRepo.lastSettingsPayload?['address'], 'Jr. Dos de Mayo 123');
    });

    testWidgets('Cancelar en el mapa no persiste coordenadas provisionales', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockRepo = _TrackingAppointmentRepository();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: O029ClinicMapScreen(
              isEditMode: true,
              clinicName: 'Clínica Dental Controlada QA',
              initialAddress: 'Jr. Dos de Mayo 123',
              initialLatitude: -9.9306,
              initialLongitude: -76.2422,
              repository: mockRepo,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Tocar botón de volver sin confirmar
      await tester.tap(find.byKey(const Key('clinic_map_back_button')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      // No debe llamar al backend
      expect(mockRepo.updateSettingsCalled, isFalse);
    });
  });
}
