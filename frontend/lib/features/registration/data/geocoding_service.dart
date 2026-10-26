import 'dart:async';
import 'package:dio/dio.dart';
import 'package:frontend/features/registration/domain/geocoding_result.dart';

class GeocodingService {
  final Dio _dio;
  DateTime? _lastRequestTime;

  /// Caché en memoria para evitar consultas de red repetidas a Nominatim
  final Map<String, List<GeocodingResult>> _cache = {};

  GeocodingService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 6),
                headers: {
                  'User-Agent':
                      'DentiScan/1.0 (academic-thesis; contact@dentiscan.pe; com.dentiscan.frontend)',
                  'Accept-Language': 'es',
                },
              ),
            );

  /// Límite de cortesía entre peticiones para el cliente (mín. 1050 ms)
  Future<void> _rateLimit() async {
    if (_lastRequestTime != null) {
      final elapsed = DateTime.now().difference(_lastRequestTime!);
      if (elapsed < const Duration(milliseconds: 1050)) {
        final waitDuration = const Duration(milliseconds: 1050) - elapsed;
        await Future.delayed(waitDuration);
      }
    }
    _lastRequestTime = DateTime.now();
  }

  /// Limpia la caché en memoria (útil para pruebas)
  void clearCache() {
    _cache.clear();
  }

  /// Detecta si el texto ingresado corresponde directamente a coordenadas GPS en formato decimal.
  static (double lat, double lng)? tryParseGpsCoordinates(String raw) {
    final clean = raw.trim();
    final regex = RegExp(
      r'^\s*([+-]?\d{1,2}(?:\.\d+)?)\s*[,;\s]\s*([+-]?\d{1,3}(?:\.\d+)?)\s*$',
    );
    final match = regex.firstMatch(clean);
    if (match == null) return null;

    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    if (lat == null || lng == null) return null;

    // Validación de rangos generales de latitud y longitud
    if (lat < -90.0 || lat > 90.0 || lng < -180.0 || lng > 180.0) {
      return null;
    }
    return (lat, lng);
  }

  /// Valida si las coordenadas se encuentran dentro del territorio de Perú
  static bool isInPeruEnvelope(double lat, double lng) {
    return lat >= -18.5 && lat <= 0.2 && lng >= -81.5 && lng <= -68.5;
  }

  /// Verifica si el texto menciona explícitamente una localidad fuera de Huánuco
  static bool hasExplicitNonHuanucoLocality(String text) {
    final lower = text.toLowerCase();
    const nonHuanuco = [
      'lima', 'callao', 'arequipa', 'trujillo', 'cusco', 'cuzco', 'chiclayo',
      'piura', 'ica', 'tacna', 'pucallpa', 'tarapoto', 'chimbote', 'huancayo',
      'loreto', 'iquitos', 'cajamarca', 'ayacucho', 'puno', 'tumbes', 'moquegua',
      'pasco', 'cerro de pasco', 'ancash', 'huaraz', 'lambayeque', 'la libertad',
      'san martín', 'san martin', 'ucayali', 'madre de dios', 'amazonas',
      'san juan de lurigancho', 'san borja', 'miraflores', 'san isidro',
      'surco', 'santiago de surco', 'los olivos', 'comas', 'ate', 'la molina',
      'san miguel', 'magdalena', 'barranco', 'chorrillos', 'villa el salvador',
      'villa maria del triunfo', 'carabayllo', 'puente piedra', 'breña', 'brena',
      'lince', 'jesus maria', 'jesús maría', 'pueblo libre', 'santa anita',
      'el agustino', 'rimac', 'rímac', 'independencia', 'san luis',
      'san juan de miraflores', 'paucarpata', 'cayma', 'yanahuara', 'wanchaq',
      'victor larco', 'la esperanza', 'florencia de mora', 'el tambo', 'chilca',
    ];
    for (final loc in nonHuanuco) {
      if (RegExp(r'\b' + RegExp.escape(loc) + r'\b', caseSensitive: false).hasMatch(lower)) {
        return true;
      }
    }
    return false;
  }

  /// Verifica si el texto menciona explícitamente a Huánuco o sus distritos
  static bool hasHuanucoLocality(String text) {
    final lower = text.toLowerCase();
    return lower.contains('huánuco') ||
        lower.contains('huanuco') ||
        lower.contains('amarilis') ||
        lower.contains('pillco marca') ||
        lower.contains('tingo maría') ||
        lower.contains('tingo maria');
  }

  /// Normaliza abreviaturas comunes peruanas
  static String normalizePeruvianAbbreviations(String text) {
    var s = text;
    // Jr. / Jr -> Jirón
    s = s.replaceAll(RegExp(r'\bJr\.?\s+', caseSensitive: false), 'Jirón ');
    // Av. / Av -> Avenida
    s = s.replaceAll(RegExp(r'\bAv\.?\s+', caseSensitive: false), 'Avenida ');
    // Urb. / Urb -> Urbanización
    s = s.replaceAll(RegExp(r'\bUrb\.?\s+', caseSensitive: false), 'Urbanización ');
    // Mz. / Mz -> Manzana
    s = s.replaceAll(RegExp(r'\bMz\.?\s+', caseSensitive: false), 'Manzana ');
    // Lt. / Lt -> Lote
    s = s.replaceAll(RegExp(r'\bLt\.?\s+', caseSensitive: false), 'Lote ');
    // A.H. / AH / A. H. -> Asentamiento Humano
    s = s.replaceAll(RegExp(r'\bA\.?\s*H\.?\s+', caseSensitive: false), 'Asentamiento Humano ');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Limpia datos catastrales no indexados por OSM (Mz, Lt, número de puerta suelto)
  /// protegiendo nombres legítimos que contienen números ("28 de Julio", "2 de Mayo", "Zona 2").
  static String cleanCadastralNoise(String text) {
    var s = text;

    // 1. Proteger fechas patrias como '28 de Julio' o '2 de Mayo'
    final protectedDates = <String, String>{};
    int dateCounter = 0;
    s = s.replaceAllMapped(
      RegExp(r'\b(\d{1,2}\s+(?:de|del)\s+[A-Za-z]+)\b', caseSensitive: false),
      (match) {
        final key = '__PROTECTED_DATE_${dateCounter++}__';
        protectedDates[key] = match.group(1)!;
        return key;
      },
    );

    // 2. Proteger Zonas / Sectores / Etapas legítimos (ej. "Zona 2", "Sector 3", "Etapa 1")
    final protectedZones = <String, String>{};
    int zoneCounter = 0;
    s = s.replaceAllMapped(
      RegExp(r'\b((?:Zona|Sector|Etapa|Grupo|Bloque)\s+\d+)\b', caseSensitive: false),
      (match) {
        final key = '__PROTECTED_ZONE_${zoneCounter++}__';
        protectedZones[key] = match.group(1)!;
        return key;
      },
    );

    // 3. Remover Manzana y Lote explícitos (ej. "Manzana B", "Mz. 14", "Lote 3", "Lt. 12")
    s = s.replaceAll(RegExp(r'\b(?:Manzana|Mz\.?)\s*[A-Za-z0-9]+\b', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'\b(?:Lote|Lt\.?)\s*[0-9]+\b', caseSensitive: false), '');

    // 4. Remover números de puerta o inmueble prefijados (ej. "N° 850", "Nro. 12", "# 456")
    s = s.replaceAll(RegExp(r'(?:N°|Nro\.?|#)\s*\d+\b', caseSensitive: false), '');

    // 5. Remover números sueltos de puerta al final o tras vía que no hayan sido protegidos
    s = s.replaceAll(RegExp(r'\b\d{1,5}\b'), '');

    // 6. Restaurar Zonas y Fechas protegidas
    protectedZones.forEach((key, val) => s = s.replaceAll(key, val));
    protectedDates.forEach((key, val) => s = s.replaceAll(key, val));

    // Limpieza de comas dobles y espacios redundantes
    s = s.replaceAll(RegExp(r'[,;]+'), ', ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    s = s.replaceAll(RegExp(r'^,\s*|,\s*$'), '');
    return s;
  }

  /// Extrae el distrito y departamento a partir de segmentos separados por comas
  static String? extractDistrictAndCity(String address) {
    final parts = address.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      // Tomar los últimos 2 o 3 componentes (descartando "Perú" si existe al final)
      final withoutPeru = parts.where((p) => !RegExp(r'^(Perú|Peru)$', caseSensitive: false).hasMatch(p)).toList();
      if (withoutPeru.length >= 2) {
        return '${withoutPeru[withoutPeru.length - 2]}, ${withoutPeru.last}';
      } else if (withoutPeru.isNotEmpty) {
        return withoutPeru.last;
      }
    }
    return null;
  }

  /// Genera variantes simplificadas para asentamientos humanos o barrios
  static List<String> generateZoneVariants(String cleanedQuery) {
    final variants = <String>[];
    variants.add(cleanedQuery);

    // Si contiene "Asentamiento Humano [Nombre]", generar variante con solo "[Nombre]"
    if (cleanedQuery.toLowerCase().contains('asentamiento humano')) {
      final strippedAh = cleanedQuery.replaceAll(RegExp(r'\bAsentamiento\s+Humano\s+', caseSensitive: false), '').trim();
      if (strippedAh.isNotEmpty && strippedAh != cleanedQuery) {
        variants.add(strippedAh);
      }
    }

    // Si contiene "Zona \d+", generar variante sin la palabra "Zona \d+"
    if (RegExp(r'\bZona\s+\d+\b', caseSensitive: false).hasMatch(cleanedQuery)) {
      final strippedZona = cleanedQuery.replaceAll(RegExp(r'\bZona\s+\d+\b', caseSensitive: false), '').trim();
      final clean = strippedZona.replaceAll(RegExp(r'[,;]+'), ', ').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (clean.isNotEmpty && !variants.contains(clean)) {
        variants.add(clean);
      }
      // Variante combinada: sin "Asentamiento Humano" y sin "Zona \d+"
      final strippedBoth = clean.replaceAll(RegExp(r'\bAsentamiento\s+Humano\s+', caseSensitive: false), '').trim();
      final cleanBoth = strippedBoth.replaceAll(RegExp(r'[,;]+'), ', ').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (cleanBoth.isNotEmpty && !variants.contains(cleanBoth)) {
        variants.add(cleanBoth);
      }
    }

    return variants;
  }

  /// Busca una dirección en OpenStreetMap Nominatim con normalización peruana
  /// y estrategia de degradación progresiva (Vía/Barrio -> Distrito/Ciudad -> Selección manual).
  Future<List<GeocodingResult>> searchAddress(String rawAddress) async {
    final cleanQuery = rawAddress.trim();
    if (cleanQuery.isEmpty) return [];

    // 0. Si el usuario ingresó directamente coordenadas GPS decimales, resolver sin consultar Nominatim
    final gpsCoords = tryParseGpsCoordinates(cleanQuery);
    if (gpsCoords != null) {
      final result = GeocodingResult(
        displayName: 'Coordenadas GPS (${gpsCoords.$1.toStringAsFixed(5)}, ${gpsCoords.$2.toStringAsFixed(5)})',
        latitude: gpsCoords.$1,
        longitude: gpsCoords.$2,
        precision: GeocodingPrecision.gps,
      );
      return [result];
    }

    // Comprobar caché en memoria
    final cacheKey = cleanQuery.toLowerCase();
    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey]!;
    }

    final isExplicitNonHuanuco = hasExplicitNonHuanucoLocality(cleanQuery);
    final isExplicitHuanuco = hasHuanucoLocality(cleanQuery);

    // Determinar si corresponde acotar geográficamente a Huánuco:
    // Solo si menciona Huánuco explícitamente o no indica ninguna otra localidad.
    final shouldTryHuanucoFirst = !isExplicitNonHuanuco && (isExplicitHuanuco || !cleanQuery.contains(','));

    // =========================================================================
    // ETAPA 1: Búsqueda de vía / zona con normalización de términos
    // =========================================================================
    final normalized = normalizePeruvianAbbreviations(cleanQuery);
    final cleaned = cleanCadastralNoise(normalized);

    // 1.A: Si es Huánuco preferente, intentar en la caja de Huánuco
    if (shouldTryHuanucoFirst) {
      var results = await _executeNominatimQuery(
        query: cleanQuery,
        boundedToHuanuco: true,
      );
      if (results.isNotEmpty) {
        _cache[cacheKey] = results;
        return results;
      }

      if (cleaned.isNotEmpty && cleaned != cleanQuery) {
        results = await _executeNominatimQuery(
          query: '$cleaned, Huánuco',
          boundedToHuanuco: true,
        );
        if (results.isNotEmpty) {
          _cache[cacheKey] = results;
          return results;
        }
      }
    }

    // 1.B: Búsqueda a nivel nacional con la consulta limpia y sus variantes
    final zoneVariants = generateZoneVariants(cleaned);
    for (final variant in zoneVariants) {
      var queryToSend = variant;
      if (!queryToSend.toLowerCase().contains('perú') && !queryToSend.toLowerCase().contains('peru')) {
        queryToSend = '$queryToSend, Perú';
      }

      final results = await _executeNominatimQuery(
        query: queryToSend,
        boundedToHuanuco: false,
      );
      if (results.isNotEmpty) {
        // Asignar precisión basada en la consulta
        final classified = results.map((r) {
          if (r.precision == GeocodingPrecision.approximate) {
            return r.copyWith(precision: GeocodingPrecision.street);
          }
          return r;
        }).toList();
        _cache[cacheKey] = classified;
        return classified;
      }
    }

    // =========================================================================
    // ETAPA 2: Búsqueda progresiva de Distrito y Ciudad / Departamento
    // =========================================================================
    final districtCity = extractDistrictAndCity(cleanQuery);
    if (districtCity != null && districtCity.isNotEmpty) {
      final districtQuery = '$districtCity, Perú';
      final results = await _executeNominatimQuery(
        query: districtQuery,
        boundedToHuanuco: false,
      );
      if (results.isNotEmpty) {
        final districtResults = results.map((r) {
          return r.copyWith(precision: GeocodingPrecision.district);
        }).toList();
        _cache[cacheKey] = districtResults;
        return districtResults;
      }
    }

    // =========================================================================
    // ETAPA 3: Fallo general no bloqueante -> Retornar lista vacía
    // =========================================================================
    _cache[cacheKey] = [];
    return [];
  }

  /// Ejecuta una consulta individual a la API de Nominatim
  Future<List<GeocodingResult>> _executeNominatimQuery({
    required String query,
    required bool boundedToHuanuco,
  }) async {
    try {
      await _rateLimit();

      final queryParams = <String, dynamic>{
        'q': query,
        'format': 'json',
        'addressdetails': 1,
        'limit': 5,
        'countrycodes': 'pe',
      };

      if (boundedToHuanuco) {
        // Bounding box de la ciudad de Huánuco y distritos inmediatos
        queryParams['viewbox'] = '-76.35,-9.85,-76.15,-10.05';
        queryParams['bounded'] = 1;
      }

      final response = await _dio.get<List<dynamic>>(
        'https://nominatim.openstreetmap.org/search',
        queryParameters: queryParams,
      );

      if (response.statusCode == 200 && response.data != null) {
        return response.data!
            .map((item) => GeocodingResult.fromJson(item as Map<String, dynamic>))
            .where((r) => r.latitude != 0.0 && r.longitude != 0.0)
            .toList();
      }
    } catch (_) {
      // Silencioso ante contingencias de red, el llamador gestiona el fallback manual
    }
    return [];
  }
}
