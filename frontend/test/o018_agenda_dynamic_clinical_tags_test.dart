import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/o018_appointments_agenda_screen.dart';

class MockAppointmentRepositoryForTags extends AppointmentRepository {
  final List<AppointmentModel> customAppointments;

  MockAppointmentRepositoryForTags(this.customAppointments) : super(isTest: true);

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
    var filtered = List<AppointmentModel>.from(customAppointments);
    if (appointmentDate != null) {
      filtered = filtered.where((a) => a.appointmentDate == appointmentDate).toList();
    }
    if (status != null && status.isNotEmpty) {
      filtered = filtered.where((a) => a.status.toUpperCase() == status.toUpperCase()).toList();
    }
    if (appointmentType != null && appointmentType.isNotEmpty) {
      final at = appointmentType.toUpperCase().trim();
      filtered = filtered.where((a) {
        final cat = a.displayCategory;
        if (at == 'FIRST_CONSULTATION' || at == 'PRIMERA_CONSULTA' || at == 'PRIMERA CONSULTA') {
          return cat == 'FIRST_CONSULTATION';
        } else if (at == 'XRAY_DIAGNOSIS' || at == 'REVISION_XRAY_DIAGNOSTICO') {
          return cat == 'XRAY_DIAGNOSIS';
        } else if (at == 'PROCEDURES' || at == 'PROCEDIMIENTOS') {
          return cat == 'PROCEDURES';
        } else if (at == 'MAINTENANCE_CLEANING' || at == 'MANTENIMIENTO_LIMPIEZA') {
          return cat == 'MAINTENANCE_CLEANING';
        }
        return a.appointmentType.toUpperCase() == at;
      }).toList();
    }
    if (timeBlock != null && timeBlock.isNotEmpty) {
      final tb = timeBlock.toUpperCase();
      if (tb == 'MANANA') {
        filtered = filtered.where((a) => a.startTime.compareTo('13:00:00') < 0).toList();
      } else if (tb == 'TARDE') {
        filtered = filtered.where((a) => a.startTime.compareTo('13:00:00') >= 0 && a.startTime.compareTo('19:00:00') < 0).toList();
      } else if (tb == 'NOCHE') {
        filtered = filtered.where((a) => a.startTime.compareTo('19:00:00') >= 0).toList();
      }
    }
    return filtered;
  }
}

void main() {
  group('O-018 Agenda Odontológica — Etiquetas Clínicas y Estados Dinámicos', () {
    final today = '2026-11-12';
    final testNow = DateTime(2026, 11, 12, 8, 30, 0); // 08:30 AM (before all appointments)

    final List<AppointmentModel> sampleAppointments = [
      AppointmentModel(
        id: 'app-001',
        clinicId: 'clinic-qa',
        patientId: 'pat-001',
        patientName: 'Prueba Uno',
        appointmentDate: today,
        startTime: '09:00:00',
        endTime: '09:30:00',
        appointmentType: 'EVALUACION',
        status: 'PROGRAMADA',
        reason: 'Primera consulta odontológica',
        clinicalTag: 'PRIMERA CONSULTA',
        clinicalTagType: 'FIRST_CONSULTATION',
        statusTag: 'PROGRAMADA',
        appointmentCategory: 'FIRST_CONSULTATION',
      ),
      AppointmentModel(
        id: 'app-002',
        clinicId: 'clinic-qa',
        patientId: 'pat-002',
        patientName: 'Prueba Dos',
        appointmentDate: today,
        startTime: '10:00:00',
        endTime: '11:00:00',
        appointmentType: 'RADIOGRAFIA',
        status: 'CONFIRMADA',
        reason: 'Orden radiográfica panorámica pagada',
        clinicalTag: 'REVISIÓN X-RAY',
        clinicalTagType: 'XRAY_REVIEW',
        statusTag: 'CONFIRMADA',
        appointmentCategory: 'XRAY_DIAGNOSIS',
      ),
      AppointmentModel(
        id: 'app-003',
        clinicId: 'clinic-qa',
        patientId: 'pat-003',
        patientName: 'Prueba Tres',
        appointmentDate: today,
        startTime: '11:30:00',
        endTime: '12:30:00',
        appointmentType: 'TRATAMIENTO',
        status: 'CONFIRMADA',
        reason: 'Endodoncia unirradicular',
        clinicalTag: 'ENDODONCIA',
        clinicalTagType: 'TREATMENT',
        procedureNames: ['Endodoncia Unirradicular'],
        statusTag: 'CONFIRMADA',
        appointmentCategory: 'PROCEDURES',
      ),
      AppointmentModel(
        id: 'app-004',
        clinicId: 'clinic-qa',
        patientId: 'pat-004',
        patientName: 'Prueba Cuatro',
        appointmentDate: today,
        startTime: '14:00:00',
        endTime: '15:00:00',
        appointmentType: 'TRATAMIENTO',
        status: 'PROGRAMADA',
        reason: 'Limpieza y Curación múltiple',
        clinicalTag: 'PROCEDIMIENTOS',
        clinicalTagType: 'PROCEDURES',
        procedureNames: ['Limpieza Dental', 'Curación Resina'],
        statusTag: 'PROGRAMADA',
        appointmentCategory: 'PROCEDURES',
      ),
      AppointmentModel(
        id: 'app-005',
        clinicId: 'clinic-qa',
        patientId: 'pat-005',
        patientName: 'Prueba Cinco',
        appointmentDate: today,
        startTime: '15:30:00',
        endTime: '16:30:00',
        appointmentType: 'EVALUACION',
        status: 'CONFIRMADA',
        reason: 'Interpretación de radiografía registrada',
        clinicalTag: 'DIAGNÓSTICO',
        clinicalTagType: 'DIAGNOSIS',
        statusTag: 'CONFIRMADA',
        appointmentCategory: 'XRAY_DIAGNOSIS',
      ),
      AppointmentModel(
        id: 'app-006',
        clinicId: 'clinic-qa',
        patientId: 'pat-006',
        patientName: 'Prueba Seis',
        appointmentDate: today,
        startTime: '17:00:00',
        endTime: '17:30:00',
        appointmentType: 'TRATAMIENTO',
        status: 'CANCELADA',
        reason: 'Limpieza Dental',
        clinicalTag: 'LIMPIEZA',
        clinicalTagType: 'TREATMENT',
        procedureNames: ['Limpieza Dental'],
        statusTag: 'CANCELADA',
        appointmentCategory: 'MAINTENANCE_CLEANING',
      ),
    ];

    testWidgets('1. Renderiza correctamente las etiquetas clínicas dinámicas (Categoría A)', (tester) async {
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = MockAppointmentRepositoryForTags(sampleAppointments);

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(
            repository: repo,
            currentTimeProvider: () => testNow,
            initialDate: DateTime(2026, 11, 12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que los 6 tipos de etiquetas clínicas existen en pantalla
      expect(find.text('PRIMERA CONSULTA'), findsOneWidget);
      expect(find.text('REVISIÓN X-RAY'), findsOneWidget);
      expect(find.text('ENDODONCIA'), findsOneWidget);
      expect(find.text('PROCEDIMIENTOS'), findsOneWidget);
      expect(find.text('DIAGNÓSTICO'), findsOneWidget);
      expect(find.text('LIMPIEZA'), findsOneWidget);
    });

    testWidgets('2. Renderiza correctamente las etiquetas de estado (Categoría B) para citas activas/futuras', (tester) async {
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = MockAppointmentRepositoryForTags(sampleAppointments);

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(
            repository: repo,
            currentTimeProvider: () => testNow, // 08:30 AM -> todas son futuras
            initialDate: DateTime(2026, 11, 12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Estados: PROGRAMADA (2), CONFIRMADA (3), CANCELADA (1)
      expect(find.text('PROGRAMADA'), findsNWidgets(2));
      expect(find.text('CONFIRMADA'), findsNWidgets(3));
      expect(find.text('CANCELADA'), findsOneWidget);
    });

    testWidgets('3. Oculta el badge de estado en la tarjeta si la cita ya finalizó (isPast == true)', (tester) async {
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = MockAppointmentRepositoryForTags(sampleAppointments);

      // Simular hora a las 11:15 AM:
      // - app-001 (09:00 - 09:30): finalizada -> isPast == true
      // - app-002 (10:00 - 11:00): finalizada -> isPast == true
      // - app-003, 004, 005, 006: activas/futuras -> isPast == false
      final midDayTime = DateTime(2026, 11, 12, 11, 15, 0);

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(
            repository: repo,
            currentTimeProvider: () => midDayTime,
            initialDate: DateTime(2026, 11, 12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // De las 2 PROGRAMADAS: app-001 (09:00) es pasada, app-004 (14:00) es futura -> solo 1 visible
      expect(find.text('PROGRAMADA'), findsOneWidget);
      // De las 3 CONFIRMADAS: app-002 (10:00) es pasada, app-003 (11:30) y app-005 (15:30) son futuras -> 2 visibles
      expect(find.text('CONFIRMADA'), findsNWidgets(2));
      // CANCELADA: app-006 (17:00) es futura -> 1 visible
      expect(find.text('CANCELADA'), findsOneWidget);

      // Sin embargo, las etiquetas clínicas SIEMPRE se conservan para todas las citas
      expect(find.text('PRIMERA CONSULTA'), findsOneWidget);
      expect(find.text('REVISIÓN X-RAY'), findsOneWidget);
    });

    testWidgets('4. Filtros por bloques horarios preservan etiquetas clínicas y estados', (tester) async {
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = MockAppointmentRepositoryForTags(sampleAppointments);

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(
            repository: repo,
            currentTimeProvider: () => testNow,
            initialDate: DateTime(2026, 11, 12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Filtrar por 'Mañana' (< 13:00)
      await tester.tap(find.text('Mañana'));
      await tester.pumpAndSettle();

      expect(find.text('Prueba Uno'), findsOneWidget);
      expect(find.text('PRIMERA CONSULTA'), findsOneWidget);
      expect(find.text('Prueba Dos'), findsOneWidget);
      expect(find.text('REVISIÓN X-RAY'), findsOneWidget);
      expect(find.text('Prueba Tres'), findsOneWidget);
      expect(find.text('ENDODONCIA'), findsOneWidget);

      expect(find.text('Prueba Cuatro'), findsNothing);
      expect(find.text('Prueba Cinco'), findsNothing);
      expect(find.text('Prueba Seis'), findsNothing);

      // Filtrar por 'Tarde' (13:00 a 19:00)
      await tester.tap(find.text('Tarde'));
      await tester.pumpAndSettle();

      expect(find.text('Prueba Uno'), findsNothing);
      expect(find.text('Prueba Cuatro'), findsOneWidget);
      expect(find.text('PROCEDIMIENTOS'), findsOneWidget);
      expect(find.text('Prueba Cinco'), findsOneWidget);
      expect(find.text('DIAGNÓSTICO'), findsOneWidget);
      expect(find.text('Prueba Seis'), findsOneWidget);
      expect(find.text('LIMPIEZA'), findsOneWidget);
    });

    testWidgets('5. Modal de detalle de cita muestra información completa y estados', (tester) async {
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = MockAppointmentRepositoryForTags(sampleAppointments);

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(
            repository: repo,
            currentTimeProvider: () => testNow,
            initialDate: DateTime(2026, 11, 12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir modal de la primera cita pulsando su botón 'Ver'
      final verButtons = find.text('Ver');
      expect(verButtons, findsWidgets);
      await tester.tap(verButtons.first);
      await tester.pumpAndSettle();

      // Verificar contenido del modal
      expect(find.text('ID Clínico: pat-001'), findsOneWidget);
      expect(find.text('Prueba Uno'), findsWidgets);
      expect(find.text('Primera consulta odontológica'), findsOneWidget);
    });

    testWidgets('6. Modal O-061: Filtro por Tipo de Cita según Figma y combinación de criterios', (tester) async {
      tester.view.physicalSize = const Size(1000, 3000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = MockAppointmentRepositoryForTags(sampleAppointments);

      await tester.pumpWidget(
        MaterialApp(
          home: O018AppointmentsAgendaScreen(
            repository: repo,
            currentTimeProvider: () => testNow,
            initialDate: DateTime(2026, 11, 12),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir modal de filtros avanzados O-061
      await tester.tap(find.byTooltip('Filtros Avanzados (HU0056)'));
      await tester.pumpAndSettle();

      // Verificar que la tercera sección se llama "Tipo de Cita" (y no "Tipo de Atención")
      expect(find.text('Tipo de Cita'), findsOneWidget);
      expect(find.text('Tipo de Atención'), findsNothing);

      // Verificar las 5 opciones obligatorias de Figma
      expect(find.text('Todas las Citas'), findsOneWidget);
      expect(find.text('Primera Consulta'), findsOneWidget);
      expect(find.text('Revisión X-Ray / Diagnóstico'), findsOneWidget);
      expect(find.text('Procedimientos (Endodoncia, Resina)'), findsOneWidget);
      expect(find.text('Mantenimiento / Limpieza'), findsOneWidget);

      // 1. Filtrar por 'Revisión X-Ray / Diagnóstico'
      await tester.tap(find.text('Revisión X-Ray / Diagnóstico'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar Filtros'));
      await tester.pumpAndSettle();

      // Debe mostrar únicamente Prueba Dos (Revisión X-Ray) y Prueba Cinco (Diagnóstico)
      expect(find.text('Prueba Dos'), findsOneWidget);
      expect(find.text('Prueba Cinco'), findsOneWidget);
      expect(find.text('Prueba Uno'), findsNothing);
      expect(find.text('Prueba Tres'), findsNothing);
      expect(find.text('Prueba Cuatro'), findsNothing);
      expect(find.text('Prueba Seis'), findsNothing);

      // 2. Reabrir y filtrar por 'Mantenimiento / Limpieza'
      await tester.tap(find.byTooltip('Filtros Avanzados (HU0056)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mantenimiento / Limpieza'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar Filtros'));
      await tester.pumpAndSettle();

      // Debe mostrar únicamente Prueba Seis (Limpieza)
      expect(find.text('Prueba Seis'), findsOneWidget);
      expect(find.text('Prueba Dos'), findsNothing);
      expect(find.text('Prueba Uno'), findsNothing);

      // 3. Probar 'Limpiar Todo'
      await tester.tap(find.byTooltip('Filtros Avanzados (HU0056)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Limpiar Todo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aplicar Filtros'));
      await tester.pumpAndSettle();

      // Se deben restablecer todas las citas
      expect(find.text('Prueba Uno'), findsOneWidget);
      expect(find.text('Prueba Dos'), findsOneWidget);
      expect(find.text('Prueba Tres'), findsOneWidget);
      expect(find.text('Prueba Cuatro'), findsOneWidget);
      expect(find.text('Prueba Cinco'), findsOneWidget);
      expect(find.text('Prueba Seis'), findsOneWidget);
    });
  });
}
