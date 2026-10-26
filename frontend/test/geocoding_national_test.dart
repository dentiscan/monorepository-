import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/registration/data/geocoding_service.dart';
import 'package:frontend/features/registration/domain/geocoding_result.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';
import 'package:frontend/features/registration/presentation/screens/o029_clinic_map_screen.dart';

void main() {
  group('HU0002 National Peruvian Geocoding & Address Normalization Tests', () {
    test('1. Normalizes Peruvian abbreviations correctly (A.H., Jr., Av., Urb., Mz., Lt.)', () {
      const input = 'A.H. Bayóvar Zona 2, Jr. 28 de Julio, Av. Javier Prado, Urb. Los Portales, Mz. B Lt. 14';
      final normalized = GeocodingService.normalizePeruvianAbbreviations(input);

      expect(normalized, contains('Asentamiento Humano Bayóvar'));
      expect(normalized, contains('Jirón 28 de Julio'));
      expect(normalized, contains('Avenida Javier Prado'));
      expect(normalized, contains('Urbanización Los Portales'));
      expect(normalized, contains('Manzana B'));
      expect(normalized, contains('Lote 14'));
    });

    test('2. Cleans cadastral noise (Mz, Lt, house numbers) while protecting dates (28 de Julio) and zones (Zona 2)', () {
      const input = 'Asentamiento Humano Bayóvar Zona 2, San Juan de Lurigancho, Lima, Perú';
      final cleaned = GeocodingService.cleanCadastralNoise(input);

      // Zona 2 must be preserved!
      expect(cleaned, contains('Zona 2'));
      expect(cleaned, contains('Bayóvar'));

      const addressWithDates = 'Jirón 28 de Julio 850, Huánuco, Perú';
      final cleanedDate = GeocodingService.cleanCadastralNoise(addressWithDates);
      // '28 de Julio' must be preserved, while '850' is removed!
      expect(cleanedDate, contains('28 de Julio'));
      expect(cleanedDate, isNot(contains('850')));

      const addressWithMzLt = 'Manzana B Lote 14, Urbanización Los Portales, San Borja, Lima';
      final cleanedMzLt = GeocodingService.cleanCadastralNoise(addressWithMzLt);
      expect(cleanedMzLt, isNot(contains('Manzana B')));
      expect(cleanedMzLt, isNot(contains('Lote 14')));
      expect(cleanedMzLt, contains('Urbanización Los Portales'));
    });

    test('3. Detects explicit non-Huánuco localities to avoid unnecessary Huánuco bounding box', () {
      expect(GeocodingService.hasExplicitNonHuanucoLocality('Avenida Javier Prado, Lima'), isTrue);
      expect(GeocodingService.hasExplicitNonHuanucoLocality('Bayóvar, San Juan de Lurigancho, Lima'), isTrue);
      expect(GeocodingService.hasExplicitNonHuanucoLocality('Cayma, Arequipa'), isTrue);
      expect(GeocodingService.hasExplicitNonHuanucoLocality('Plaza de Armas, Huánuco'), isFalse);
      expect(GeocodingService.hasExplicitNonHuanucoLocality('Jr. 28 de Julio 450'), isFalse);
    });

    test('4. Generates search variants for Asentamientos Humanos and Zones', () {
      const cleaned = 'Asentamiento Humano Bayóvar Zona 2, San Juan de Lurigancho, Lima';
      final variants = GeocodingService.generateZoneVariants(cleaned);

      expect(variants, contains(cleaned));
      // Variant without 'Asentamiento Humano'
      expect(variants.any((v) => v.startsWith('Bayóvar')), isTrue);
      // Variant without 'Zona 2'
      expect(variants.any((v) => !v.contains('Zona 2')), isTrue);
    });

    test('5. Validates GPS Coordinates parsing (Valid & Invalid)', () {
      // Valid Peru coordinates
      final validCoords = GeocodingService.tryParseGpsCoordinates('-12.04637, -77.04279');
      expect(validCoords, isNotNull);
      expect(validCoords!.$1, closeTo(-12.04637, 0.0001));
      expect(validCoords.$2, closeTo(-77.04279, 0.0001));
      expect(GeocodingService.isInPeruEnvelope(validCoords.$1, validCoords.$2), isTrue);

      // Space separated
      final spaceCoords = GeocodingService.tryParseGpsCoordinates('-9.9306 -76.2422');
      expect(spaceCoords, isNotNull);
      expect(GeocodingService.isInPeruEnvelope(spaceCoords!.$1, spaceCoords.$2), isTrue);

      // Invalid coordinates (out of range or malformed)
      expect(GeocodingService.tryParseGpsCoordinates('95.123, -77.04279'), isNull);
      expect(GeocodingService.tryParseGpsCoordinates('-12.04637, 195.04279'), isNull);
      expect(GeocodingService.tryParseGpsCoordinates('invalid_text, not_a_number'), isNull);
    });

    test('6. GeocodingService resolves GPS coordinates immediately without HTTP query', () async {
      final service = GeocodingService();
      final results = await service.searchAddress('-11.95956, -76.98743');

      expect(results, hasLength(1));
      expect(results.first.precision, equals(GeocodingPrecision.gps));
      expect(results.first.latitude, closeTo(-11.95956, 0.0001));
      expect(results.first.longitude, closeTo(-76.98743, 0.0001));
      expect(results.first.displayName, contains('Coordenadas GPS'));
    });

    test('7. Mocked progressive search for Bayóvar SJL Lima correctly falls back and returns neighbourhood precision', () async {
      // Mock Dio adapter to test progressive fallback
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpClientAdapter((options) {
        final query = options.queryParameters['q'] as String? ?? '';
        // If query contains 'Bayóvar' and 'San Juan de Lurigancho', return mock item
        if (query.contains('Bayóvar') && query.contains('San Juan de Lurigancho')) {
          return ResponseBody.fromString(
            '''[
              {
                "place_id": 12345,
                "lat": "-11.95956",
                "lon": "-76.98743",
                "display_name": "Bayóvar, San Juan de Lurigancho, Lima, Perú",
                "class": "railway",
                "type": "station",
                "addresstype": "station"
              }
            ]''',
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        } else if (query.contains('Inexistente')) {
          return ResponseBody.fromString('[]', 200, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
        }
        return ResponseBody.fromString('[]', 200, headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
      });

      final service = GeocodingService(dio: dio);

      // Search address with AH and Zona 2
      final results = await service.searchAddress('A.H. Bayóvar Zona 2, San Juan de Lurigancho, Lima, Perú');
      expect(results, isNotEmpty);
      expect(results.first.latitude, closeTo(-11.95956, 0.001));
      expect(results.first.longitude, closeTo(-76.98743, 0.001));
      expect(results.first.displayName, contains('Bayóvar'));

      // Non-existent address returns empty
      final emptyResults = await service.searchAddress('Calle Ficticia Inexistente 999999, LugarImposible, Perú');
      expect(emptyResults, isEmpty);
    });

    test('8. State flow: Approximate location vs Confirmed location vs Modified address', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(registrationControllerProvider.notifier);

      // 1. Initial state
      var state = container.read(registrationControllerProvider);
      expect(state.locationConfirmed, isFalse);

      // 2. Select a candidate (approximate)
      const candidate = GeocodingResult(
        displayName: 'Avenida Javier Prado Este, San Borja, Lima, Perú',
        latitude: -12.0855,
        longitude: -76.9922,
        precision: GeocodingPrecision.street,
      );
      notifier.selectCandidate(candidate);
      state = container.read(registrationControllerProvider);

      // Selecting candidate updates coords, but is still NOT confirmed
      expect(state.selectedLatitude, equals(-12.0855));
      expect(state.selectedLongitude, equals(-76.9922));
      expect(state.locationConfirmed, isFalse);

      // 3. User taps confirm in O-029
      notifier.updateClinicAddress('Av. Javier Prado Este 2450, San Borja, Lima');
      notifier.confirmLocation(-12.0855, -76.9922);
      state = container.read(registrationControllerProvider);
      expect(state.locationConfirmed, isTrue);
      expect(state.lastConfirmedAddress, equals('Av. Javier Prado Este 2450, San Borja, Lima'));

      // 4. User edits address substantially in O-015
      notifier.updateClinicAddress('Calle Los Pinos 120, Miraflores, Lima');
      state = container.read(registrationControllerProvider);
      expect(state.locationConfirmed, isFalse);
      expect(state.geocodingNotice, contains('Dirección modificada'));

      // 5. Direct GPS Application
      final applied = notifier.applyGpsCoordinates(-12.04637, -77.04279);
      expect(applied, isTrue);
      state = container.read(registrationControllerProvider);
      expect(state.selectedLatitude, closeTo(-12.04637, 0.0001));
      expect(state.selectedLongitude, closeTo(-77.04279, 0.0001));
      expect(state.locationConfirmed, isFalse); // Must be confirmed explicitly
    });

    testWidgets('9. O-029 renders GPS input button, opens dialog, and updates coordinates', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: O029ClinicMapScreen(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      final gpsButton = find.byIcon(Icons.edit_location_alt);
      expect(gpsButton, findsOneWidget);

      await tester.tap(gpsButton);
      await tester.pumpAndSettle();

      // Verify modal dialog opened
      expect(find.text('Coordenadas GPS'), findsOneWidget);
      expect(find.text('Latitud'), findsOneWidget);
      expect(find.text('Longitud'), findsOneWidget);
      expect(find.text('Aplicar Coordenadas'), findsOneWidget);

      // Enter valid coordinates
      final textFields = find.byType(TextField);
      expect(textFields, findsNWidgets(2));
      await tester.enterText(textFields.at(0), '-12.04637');
      await tester.enterText(textFields.at(1), '-77.04279');

      await tester.tap(find.text('Aplicar Coordenadas'));
      await tester.pumpAndSettle();

      // Dialog closes and new coordinates appear on the screen
      expect(find.text('Coordenadas GPS'), findsNothing);
      expect(find.textContaining('-12.04637'), findsWidgets);
      expect(find.text('Lat: -12.04637, Lng: -77.04279'), findsOneWidget);
    });

    test('10. submitRegistration rejects unconfirmed map location', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(registrationControllerProvider.notifier);
      notifier.updateFullName('Dr. Anthony Loarte');
      notifier.updateCopNumber('84920');
      notifier.updateClinicName('Consultorio Odontológico');
      notifier.updateClinicAddress('Av. Javier Prado Este 2450, Lima');
      notifier.toggleConsent(true);
      notifier.updateEmail('doctor@dentiscan.pe');
      notifier.updatePassword('password123');

      // Attempt to submit WITHOUT confirming on map
      final res = await notifier.submitRegistration();
      expect(res['status'], equals('clinic_error'));
      expect(res['message'], contains('confirmar la ubicación'));

      // Now confirm location on map
      notifier.confirmLocation(-12.0855, -76.9922);
      expect(container.read(registrationControllerProvider).locationConfirmed, isTrue);
    });
  });
}

class _MockHttpClientAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) _handler;
  _MockHttpClientAdapter(this._handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}
