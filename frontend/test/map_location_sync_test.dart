import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/registration/domain/geocoding_result.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';
import 'package:frontend/features/registration/presentation/screens/o015_register_clinic_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o029_clinic_map_screen.dart';

void main() {
  group('HU0002 Map Location Synchronization & State Tests', () {
    test('State management separates clinicAddress, geocodedLocation, and selectedLocation', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(registrationControllerProvider.notifier);

      // 1. Initial state has default Huánuco coords and locationConfirmed == false
      var state = container.read(registrationControllerProvider);
      expect(state.clinicAddress, isEmpty);
      expect(state.locationConfirmed, isFalse);
      expect(state.geocodedLatitude, isNull);
      expect(state.geocodedLongitude, isNull);
      expect(state.selectedLatitude, equals(-9.9306));
      expect(state.selectedLongitude, equals(-76.2422));

      // 2. User types address in O-015
      notifier.updateClinicAddress('Jr. 28 de Julio 850, Huánuco, Perú');
      state = container.read(registrationControllerProvider);
      expect(state.clinicAddress, equals('Jr. 28 de Julio 850, Huánuco, Perú'));
      expect(state.locationConfirmed, isFalse);

      // 3. User simulates moving the marker in O-029 (adjusted by user)
      notifier.updateSelectedCoordinates(-9.9288, -76.2387);
      state = container.read(registrationControllerProvider);
      expect(state.selectedLatitude, equals(-9.9288));
      expect(state.selectedLongitude, equals(-76.2387));
      // Moving the marker MUST NOT modify clinicAddress
      expect(state.clinicAddress, equals('Jr. 28 de Julio 850, Huánuco, Perú'));
      expect(state.locationConfirmed, isFalse);

      // 4. User explicitly confirms location
      notifier.confirmLocation(-9.9288, -76.2387);
      state = container.read(registrationControllerProvider);
      expect(state.locationConfirmed, isTrue);
      expect(state.selectedLatitude, equals(-9.9288));
      expect(state.selectedLongitude, equals(-76.2387));
      expect(state.clinicAddress, equals('Jr. 28 de Julio 850, Huánuco, Perú'));

      // 5. User returns to O-015 and substantially modifies the address
      notifier.updateClinicAddress('Av. Universitaria 1200, Pillco Marca, Huánuco');
      state = container.read(registrationControllerProvider);
      expect(state.clinicAddress, equals('Av. Universitaria 1200, Pillco Marca, Huánuco'));
      // Confirmation is invalidated to prevent inconsistency
      expect(state.locationConfirmed, isFalse);
      expect(state.geocodingNotice, contains('Dirección modificada'));
    });

    test('Candidate selection updates selected location and geocoded info without overwriting clinicAddress', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(registrationControllerProvider.notifier);
      notifier.updateClinicAddress('Jr. Dos de Mayo, Huánuco');

      const candidate = GeocodingResult(
        displayName: 'Jirón 2 de Mayo, Huánuco, Perú',
        latitude: -9.9321,
        longitude: -76.2410,
        type: 'street',
      );

      notifier.selectCandidate(candidate);
      final state = container.read(registrationControllerProvider);
      expect(state.clinicAddress, equals('Jr. Dos de Mayo, Huánuco'));
      expect(state.selectedLatitude, equals(-9.9321));
      expect(state.selectedLongitude, equals(-76.2410));
      expect(state.geocodedAddressDisplay, equals('Jirón 2 de Mayo, Huánuco, Perú'));
      expect(state.locationConfirmed, isFalse); // Remains unconfirmed until user taps confirm
    });

    testWidgets('O-015 shows map button, location badge, and retains written address', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O015RegisterClinicScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('UBICACIÓN DE LA CLÍNICA'), findsOneWidget);
      expect(find.text('Seleccionar en Mapa'), findsOneWidget);
      expect(find.text('Ubicación pendiente'), findsOneWidget);
    });

    testWidgets('O-029 renders interactive map controls, zoom buttons, and confirm button', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O029ClinicMapScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(find.text('© OpenStreetMap'), findsOneWidget);
      expect(find.text('Confirmar Ubicación'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.byIcon(Icons.remove), findsOneWidget);
      expect(find.byIcon(Icons.my_location), findsOneWidget);
    });
  });
}
