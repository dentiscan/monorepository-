import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/appointments/presentation/o018_appointments_agenda_screen.dart';
import 'package:frontend/features/appointments/presentation/o063_clinic_settings_screen.dart';

void main() {
  group('HU0030, HU0056, HU0063 — Appointments Agenda and Clinic Settings Tests', () {
    testWidgets(
      'HU0030 O-018 Agenda Odontológica renders navigation, chips and appointment cards',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1000, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: O018AppointmentsAgendaScreen(
              currentTimeProvider: () => DateTime(
                DateTime.now().year,
                DateTime.now().month,
                DateTime.now().day,
                8,
                0,
                0,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Verify Header
        expect(find.text('Agenda Odontológica'), findsOneWidget);

        // Verify Quick Time Chips (HU0056 CA3)
        expect(find.text('Todos'), findsOneWidget);
        expect(find.text('Mañana'), findsOneWidget);
        expect(find.text('Tarde'), findsOneWidget);
        expect(find.text('Noche'), findsOneWidget);

        // Verify Loaded Appointments (HU0030 CA2)
        expect(find.text('Carlos Benítez'), findsOneWidget);
        expect(find.text('Elena Rosales'), findsOneWidget);
        expect(find.text('Mauricio Solano'), findsOneWidget);

        // Verify Status Badges
        expect(find.text('PROGRAMADA'), findsNWidgets(2));
        expect(find.text('CONFIRMADA'), findsOneWidget);

        // Verify Single Bottom Full-Width Action Button
        expect(find.text('+ Añadir Nueva Cita'), findsOneWidget);
      },
    );

    testWidgets(
      'HU0056 CA3 Filtrado Rápido por Bloques Horarios (Mañana, Tarde, Noche)',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1000, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: O018AppointmentsAgendaScreen(
              currentTimeProvider: () => DateTime(
                DateTime.now().year,
                DateTime.now().month,
                DateTime.now().day,
                8,
                0,
                0,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap 'Mañana' chip (< 13:00)
        await tester.tap(find.text('Mañana'));
        await tester.pumpAndSettle();

        expect(find.text('Carlos Benítez'), findsOneWidget); // 09:00
        expect(find.text('Elena Rosales'), findsNothing); // 15:00
        expect(find.text('Mauricio Solano'), findsNothing); // 19:30

        // Tap 'Tarde' chip (13:00 - 19:00)
        await tester.tap(find.text('Tarde'));
        await tester.pumpAndSettle();

        expect(find.text('Carlos Benítez'), findsNothing);
        expect(find.text('Elena Rosales'), findsOneWidget);
        expect(find.text('Mauricio Solano'), findsNothing);

        // Tap 'Noche' chip (>= 19:00)
        await tester.tap(find.text('Noche'));
        await tester.pumpAndSettle();

        expect(find.text('Carlos Benítez'), findsNothing);
        expect(find.text('Elena Rosales'), findsNothing);
        expect(find.text('Mauricio Solano'), findsOneWidget);
      },
    );

    testWidgets(
      'HU0030 CA1 Modal Nueva Cita opens and renders required inputs',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1000, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: O018AppointmentsAgendaScreen(
              currentTimeProvider: () => DateTime(
                DateTime.now().year,
                DateTime.now().month,
                DateTime.now().day,
                8,
                0,
                0,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap '+ Añadir Nueva Cita'
        await tester.tap(find.text('+ Añadir Nueva Cita'));
        await tester.pumpAndSettle();

        // Verify Screen O-020 sections (Tipo de Cita eliminada por diseño Figma)
        expect(find.text('Agendar Nueva Cita'), findsOneWidget);
        expect(find.text('Nombre del Paciente'), findsOneWidget);
        expect(find.text('Motivo de la Cita'), findsOneWidget);
        expect(find.text('Duración de la Cita Clínica'), findsOneWidget);
        expect(find.text('Fecha'), findsOneWidget);
        expect(find.text('Horarios Disponibles'), findsOneWidget);
        expect(find.text('Confirmar Cita'), findsOneWidget);

        // Back navigation
        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pumpAndSettle();
        expect(find.text('Agendar Nueva Cita'), findsNothing);
      },
    );

    testWidgets(
      'HU0056 Modal de Filtros Avanzados (O-061) opens and allows applying filters',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1000, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: O018AppointmentsAgendaScreen(
              currentTimeProvider: () => DateTime(
                DateTime.now().year,
                DateTime.now().month,
                DateTime.now().day,
                8,
                0,
                0,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Filter button
        await tester.tap(find.byTooltip('Filtros Avanzados (HU0056)'));
        await tester.pumpAndSettle();

        // Verify Modal
        expect(find.text('Filtros de Agenda'), findsOneWidget);
        expect(find.text('Bloque Horario'), findsOneWidget);
        expect(find.text('Estado de Cita'), findsOneWidget);
        expect(find.text('Tipo de Cita'), findsOneWidget);
        expect(find.text('Aplicar Filtros'), findsOneWidget);

        // Apply Filters
        await tester.tap(find.text('Aplicar Filtros'));
        await tester.pumpAndSettle();
        expect(find.text('Filtros de Agenda'), findsNothing);
      },
    );

    testWidgets(
      'HU0063 O-029 Configuración de Clínica renders location, map and schedules tabs',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1000, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const MaterialApp(home: O063ClinicSettingsScreen()),
        );
        await tester.pumpAndSettle();

        // Verify Tabs
        expect(find.text('Ubicación y Mapa'), findsOneWidget);
        expect(find.text('Horarios de Atención'), findsOneWidget);

        // Verify Location Fields (HU0063 CA1)
        expect(find.text('Nombre Comercial de la Clínica'), findsOneWidget);
        expect(find.text('Dirección Física'), findsOneWidget);
        expect(
          find.text('Coordenadas de Geolocalización (GPS)'),
          findsOneWidget,
        );
        expect(find.text('Guardar Ubicación'), findsOneWidget);

        // Switch to Schedules Tab (HU0063 CA2)
        await tester.tap(find.text('Horarios de Atención'));
        await tester.pumpAndSettle();

        expect(find.text('Horario Regular de Atención'), findsOneWidget);
        expect(find.text('Lunes'), findsOneWidget);
        expect(find.text('Viernes'), findsOneWidget);
        expect(find.text('Domingo'), findsOneWidget);
        expect(find.text('Feriados y Días No Laborables'), findsOneWidget);
        expect(find.text('Guardar Horarios y Excepciones'), findsOneWidget);
      },
    );
  });
}
