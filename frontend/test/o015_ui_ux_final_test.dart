import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/registration/domain/registration_state.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';
import 'package:frontend/features/registration/presentation/screens/o015_register_clinic_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o015_schedules_screen.dart';

void main() {
  group('HU0002 UI/UX - Horarios de Atención Summary Rules', () {
    test('Caso A: Sin horarios configurados (schedulesConfigured = false)', () {
      final state = RegistrationState.initial('test-key');
      expect(state.schedulesConfigured, isFalse);
      expect(state.scheduleSummaryText, 'Seleccionar días y horarios');
    });

    test('Caso A2: schedulesConfigured = true pero todos cerrados', () {
      final allClosed = List.generate(
        7,
        (i) => ScheduleItem(dayOfWeek: i + 1, dayName: 'Día ${i + 1}', isClosed: true),
      );
      final state = RegistrationState.initial('test-key').copyWith(
        schedulesConfigured: true,
        schedules: allClosed,
      );
      expect(state.scheduleSummaryText, 'Seleccionar días y horarios');
    });

    test('Caso B: Lunes a viernes con mismo horario', () {
      final monToFri = [
        const ScheduleItem(dayOfWeek: 1, dayName: 'Lunes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 2, dayName: 'Martes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 3, dayName: 'Miércoles', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 4, dayName: 'Jueves', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 5, dayName: 'Viernes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', isClosed: true),
        const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true),
      ];
      final state = RegistrationState.initial('test-key').copyWith(
        schedulesConfigured: true,
        schedules: monToFri,
      );
      expect(state.scheduleSummaryText, 'Lun a Vie · 08:00 AM - 06:00 PM');
    });

    test('Caso B (variación): Solo lunes a jueves con mismo horario', () {
      final monToThu = [
        const ScheduleItem(dayOfWeek: 1, dayName: 'Lunes', openingTime: '09:00', closingTime: '17:00'),
        const ScheduleItem(dayOfWeek: 2, dayName: 'Martes', openingTime: '09:00', closingTime: '17:00'),
        const ScheduleItem(dayOfWeek: 3, dayName: 'Miércoles', openingTime: '09:00', closingTime: '17:00'),
        const ScheduleItem(dayOfWeek: 4, dayName: 'Jueves', openingTime: '09:00', closingTime: '17:00'),
        const ScheduleItem(dayOfWeek: 5, dayName: 'Viernes', isClosed: true),
        const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', isClosed: true),
        const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true),
      ];
      final state = RegistrationState.initial('test-key').copyWith(
        schedulesConfigured: true,
        schedules: monToThu,
      );
      expect(state.scheduleSummaryText, 'Lun a Jue · 09:00 AM - 05:00 PM');
    });

    test('Caso C: Lunes a domingo con mismo horario', () {
      final allWeek = [
        const ScheduleItem(dayOfWeek: 1, dayName: 'Lunes', openingTime: '09:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 2, dayName: 'Martes', openingTime: '09:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 3, dayName: 'Miércoles', openingTime: '09:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 4, dayName: 'Jueves', openingTime: '09:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 5, dayName: 'Viernes', openingTime: '09:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', openingTime: '09:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', openingTime: '09:00', closingTime: '18:00'),
      ];
      final state = RegistrationState.initial('test-key').copyWith(
        schedulesConfigured: true,
        schedules: allWeek,
      );
      expect(state.scheduleSummaryText, 'Lun a Dom · 09:00 AM - 06:00 PM');
    });

    test('Caso D: Lunes a viernes con horarios distintos', () {
      final diffTimes = [
        const ScheduleItem(dayOfWeek: 1, dayName: 'Lunes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 2, dayName: 'Martes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 3, dayName: 'Miércoles', openingTime: '08:00', closingTime: '14:00'),
        const ScheduleItem(dayOfWeek: 4, dayName: 'Jueves', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 5, dayName: 'Viernes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', isClosed: true),
        const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true),
      ];
      final state = RegistrationState.initial('test-key').copyWith(
        schedulesConfigured: true,
        schedules: diffTimes,
      );
      expect(state.scheduleSummaryText, '5 días configurados');
    });

    test('Caso D2: Lunes a domingo con horarios distintos', () {
      final diffTimes7 = [
        const ScheduleItem(dayOfWeek: 1, dayName: 'Lunes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 2, dayName: 'Martes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 3, dayName: 'Miércoles', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 4, dayName: 'Jueves', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 5, dayName: 'Viernes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', openingTime: '09:00', closingTime: '13:00'),
        const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', openingTime: '10:00', closingTime: '14:00'),
      ];
      final state = RegistrationState.initial('test-key').copyWith(
        schedulesConfigured: true,
        schedules: diffTimes7,
      );
      expect(state.scheduleSummaryText, '7 días configurados');
    });

    test('Caso E: Días no consecutivos (Lun, Mar, Jue, Vie, Dom)', () {
      final nonConsecutive = [
        const ScheduleItem(dayOfWeek: 1, dayName: 'Lunes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 2, dayName: 'Martes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 3, dayName: 'Miércoles', isClosed: true),
        const ScheduleItem(dayOfWeek: 4, dayName: 'Jueves', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 5, dayName: 'Viernes', openingTime: '08:00', closingTime: '18:00'),
        const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', isClosed: true),
        const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', openingTime: '08:00', closingTime: '18:00'),
      ];
      final state = RegistrationState.initial('test-key').copyWith(
        schedulesConfigured: true,
        schedules: nonConsecutive,
      );
      expect(state.scheduleSummaryText, '5 días configurados');
    });
  });

  group('HU0002 UI/UX - Feriados y Excepciones Management', () {
    testWidgets('Agregar excepción cerrada y especial, y eliminar con icono papelera', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: O015SchedulesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que inicialmente existen los botones de eliminar para los defaults
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
      expect(find.text('CERRADO'), findsNWidgets(2));

      // Agregar una nueva excepción especial usando notifier
      container.read(registrationControllerProvider.notifier).addSpecialSchedule(
            dateStr: '15 ago 2026',
            isoDate: '2026-08-15',
            label: 'Aniversario de Huánuco',
            badgeText: 'ESPECIAL',
            isClosed: false,
            hours: '08:00 hrs - 13:00 hrs',
            openingTime: '08:00',
            closingTime: '13:00',
          );
      await tester.pumpAndSettle();

      // Debe haber ahora 3 excepciones con sus botones de eliminar
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(3));
      expect(find.text('ESPECIAL'), findsOneWidget);
      expect(find.text('Aniversario de Huánuco'), findsOneWidget);

      // Eliminar el último elemento pulsando el botón de papelera
      final deleteButtons = find.byIcon(Icons.delete_outline);
      await tester.tap(deleteButtons.last);
      await tester.pumpAndSettle();

      // Vuelve a 2 excepciones
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
      expect(find.text('Aniversario de Huánuco'), findsNothing);
    });
  });

  group('HU0002 UI/UX - Placeholders y Mensajes de Ubicación O-015', () {
    testWidgets('Verificar placeholders correctos según especificación final', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: O015RegisterClinicScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Placeholders verificados en las decoraciones de los TextField
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej. María'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej. Pérez López'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej. 12345'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej. Clínica Dental Sonrisa'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej. Jr. Dos de Mayo 450, Huánuco'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Ej. nombre@correo.com'),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Crear una contraseña'),
        findsOneWidget,
      );

      // Resumen de horarios por defecto
      expect(find.text('Seleccionar días y horarios'), findsOneWidget);
    });

    testWidgets('Estado 1: Ubicación sin confirmar muestra mensaje de guía', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: O015RegisterClinicScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ubicación pendiente'), findsOneWidget);
      expect(
        find.text('Ingresa la dirección y pulsa «Seleccionar en Mapa» para verificar y confirmar la ubicación exacta de la clínica.'),
        findsOneWidget,
      );
    });

    testWidgets('Estado 2: Ubicación confirmada muestra mensaje positivo y badge verde', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(registrationControllerProvider.notifier).updateClinicAddress('Jr. Dos de Mayo 450, Huánuco');
      container.read(registrationControllerProvider.notifier).confirmLocation(-9.9306, -76.2422);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: O015RegisterClinicScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ubicación confirmada'), findsOneWidget);
      expect(
        find.textContaining('Ubicación confirmada en el mapa (-9.9306, -76.2422)'),
        findsOneWidget,
      );
      // No debe existir el mensaje naranja
      expect(find.textContaining('Has modificado la dirección escrita'), findsNothing);
    });

    testWidgets('Estado 3: Dirección modificada tras confirmación muestra advertencia de reconfirmar', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // Confirmar con una dirección inicial
      container.read(registrationControllerProvider.notifier).updateClinicAddress('Jr. Dos de Mayo 450, Huánuco');
      container.read(registrationControllerProvider.notifier).confirmLocation(-9.9306, -76.2422);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: O015RegisterClinicScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Ubicación confirmada'), findsOneWidget);

      // Modificar el campo de dirección (índice 4 en O-015 tras separar nombres y apellidos)
      final addressField = find.byType(TextField).at(4);
      await tester.enterText(addressField, 'Av. Universitaria 120, Cayhuayna, Huánuco');
      await tester.pumpAndSettle();

      // Debe aparecer el badge y mensaje de reconfirmar
      expect(find.text('Reconfirmar'), findsOneWidget);
      expect(
        find.text('Has modificado la dirección escrita. Pulsa «Seleccionar en Mapa» para reconfirmar la ubicación exacta.'),
        findsOneWidget,
      );
    });
  });
}
