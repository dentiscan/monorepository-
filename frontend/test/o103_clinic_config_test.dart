import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/account/presentation/o103_clinic_config_screen.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';

class _TrackingAppointmentRepository extends AppointmentRepository {
  bool updateSettingsCalled = false;
  bool updateSchedulesCalled = false;
  Map<String, dynamic>? lastSettingsPayload;
  List<Map<String, dynamic>>? lastSchedulesPayload;

  _TrackingAppointmentRepository() : super(isTest: true);

  @override
  Future<ClinicDetailModel> getMyClinic() async {
    return ClinicDetailModel(
      id: 'clinic-123',
      professionalId: 'prof-123',
      name: 'Clínica Dental DentiScan Central',
      address: 'Jr. Dos de Mayo 123',
      city: 'Huánuco',
      district: 'Huánuco',
      latitude: -9.9306,
      longitude: -76.2422,
      isActive: true,
      schedules: [
        ClinicScheduleItem(dayOfWeek: 1, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 2, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 3, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 4, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 5, openingTime: '08:00', closingTime: '18:00'),
        ClinicScheduleItem(dayOfWeek: 6, openingTime: '09:00', closingTime: '13:00'),
        ClinicScheduleItem(dayOfWeek: 7, isClosed: true),
      ],
      specialSchedules: [],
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
  group('O-103 Configurar Clínica Tests', () {
    testWidgets('Renderiza elementos clave según mockup O-103 de Figma', (WidgetTester tester) async {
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

      // Título y subtítulo
      expect(find.text('Configurar clínica'), findsOneWidget);
      expect(find.text('Ubicación y horarios de atención'), findsOneWidget);

      // Campos requeridos
      expect(find.text('NOMBRE'), findsOneWidget);
      expect(find.text('Clínica Dental DentiScan Central'), findsOneWidget);

      expect(find.text('DIRECCIÓN'), findsOneWidget);
      expect(find.text('Jr. Dos de Mayo 123'), findsOneWidget);

      expect(find.text('ATENCIÓN'), findsOneWidget);
      expect(find.byKey(const Key('clinic_schedule_summary_text')), findsOneWidget);
      expect(find.textContaining('Lunes a Viernes: 08:00 - 18:00'), findsOneWidget);
      expect(find.textContaining('Sábado: 09:00 - 13:00'), findsOneWidget);
      expect(find.textContaining('Domingo: Cerrado'), findsOneWidget);

      // Botones del flujo
      expect(find.byKey(const Key('select_location_button')), findsOneWidget);
      expect(find.byKey(const Key('edit_schedules_button')), findsOneWidget);
      expect(find.byKey(const Key('save_clinic_config_button')), findsOneWidget);
      expect(find.byKey(const Key('cancel_clinic_config_button')), findsOneWidget);
    });

    testWidgets('Guardar configuración persiste cambios definitivos en backend', (WidgetTester tester) async {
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

      // Modificar nombre y dirección
      await tester.enterText(find.byKey(const Key('clinic_name_field')), 'Clínica Dental Central Modificada');
      await tester.enterText(find.byKey(const Key('clinic_address_field')), 'Av. Universitaria 456');
      await tester.pumpAndSettle();

      // Guardar
      await tester.ensureVisible(find.byKey(const Key('save_clinic_config_button')));
      await tester.tap(find.byKey(const Key('save_clinic_config_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Verifica persistencia
      expect(mockRepo.updateSettingsCalled, isTrue);
      expect(mockRepo.updateSchedulesCalled, isTrue);
      expect(mockRepo.lastSettingsPayload?['name'], 'Clínica Dental Central Modificada');
      expect(mockRepo.lastSettingsPayload?['address'], 'Av. Universitaria 456');
    });

    testWidgets('Cancelar descarta cambios no guardados sin tocar backend', (WidgetTester tester) async {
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

      // Modificar texto
      await tester.enterText(find.byKey(const Key('clinic_name_field')), 'Nombre Que Se Debe Descartar');
      await tester.pumpAndSettle();

      // Cancelar
      await tester.ensureVisible(find.byKey(const Key('cancel_clinic_config_button')));
      await tester.tap(find.byKey(const Key('cancel_clinic_config_button')));
      await tester.pumpAndSettle();

      // Verifica que NO se llamó a la persistencia
      expect(mockRepo.updateSettingsCalled, isFalse);
      expect(mockRepo.updateSchedulesCalled, isFalse);
    });
  });
}
