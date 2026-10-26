enum GeocodingPrecision {
  exact,
  street,
  neighbourhood,
  district,
  gps,
  approximate,
}

class GeocodingResult {
  final String displayName;
  final double latitude;
  final double longitude;
  final String? type;
  final String? placeClass;
  final double? importance;
  final GeocodingPrecision precision;

  const GeocodingResult({
    required this.displayName,
    required this.latitude,
    required this.longitude,
    this.type,
    this.placeClass,
    this.importance,
    this.precision = GeocodingPrecision.approximate,
  });

  factory GeocodingResult.fromJson(Map<String, dynamic> json, {GeocodingPrecision? overridePrecision}) {
    final typeStr = json['type'] as String?;
    final classStr = json['class'] as String?;
    final addressType = json['addresstype'] as String?;

    GeocodingPrecision inferred = overridePrecision ?? GeocodingPrecision.approximate;

    if (overridePrecision == null) {
      if (addressType == 'house' || typeStr == 'house' || classStr == 'building') {
        inferred = GeocodingPrecision.exact;
      } else if (classStr == 'highway' || typeStr == 'street' || typeStr == 'road' || typeStr == 'residential' || typeStr == 'primary' || typeStr == 'secondary') {
        inferred = GeocodingPrecision.street;
      } else if (addressType == 'suburb' || addressType == 'neighbourhood' || typeStr == 'suburb' || typeStr == 'neighbourhood' || typeStr == 'village' || typeStr == 'quarter') {
        inferred = GeocodingPrecision.neighbourhood;
      } else if (classStr == 'boundary' || typeStr == 'administrative' || typeStr == 'city' || addressType == 'city' || addressType == 'town' || addressType == 'municipality') {
        inferred = GeocodingPrecision.district;
      }
    }

    return GeocodingResult(
      displayName: json['display_name'] as String? ?? '',
      latitude: double.tryParse(json['lat']?.toString() ?? '') ?? 0.0,
      longitude: double.tryParse(json['lon']?.toString() ?? '') ?? 0.0,
      type: typeStr,
      placeClass: classStr,
      importance: (json['importance'] as num?)?.toDouble(),
      precision: inferred,
    );
  }

  GeocodingResult copyWith({
    String? displayName,
    double? latitude,
    double? longitude,
    String? type,
    String? placeClass,
    double? importance,
    GeocodingPrecision? precision,
  }) {
    return GeocodingResult(
      displayName: displayName ?? this.displayName,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      type: type ?? this.type,
      placeClass: placeClass ?? this.placeClass,
      importance: importance ?? this.importance,
      precision: precision ?? this.precision,
    );
  }

  String get precisionLabel {
    switch (precision) {
      case GeocodingPrecision.exact:
        return 'Dirección específica';
      case GeocodingPrecision.street:
        return 'Calle o vía';
      case GeocodingPrecision.neighbourhood:
        return 'Barrio / Asentamiento Humano';
      case GeocodingPrecision.district:
        return 'Distrito o localidad';
      case GeocodingPrecision.gps:
        return 'Coordenadas GPS directas';
      case GeocodingPrecision.approximate:
        return 'Ubicación aproximada';
    }
  }
}
