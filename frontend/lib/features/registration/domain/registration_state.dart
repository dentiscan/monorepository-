import 'dart:typed_data';
import 'package:frontend/features/registration/domain/geocoding_result.dart';

class ScheduleItem {
  final int dayOfWeek; // 1 = Monday, ..., 7 = Sunday
  final String dayName;
  final bool isClosed;
  final String? openingTime;
  final String? closingTime;

  const ScheduleItem({
    required this.dayOfWeek,
    required this.dayName,
    this.isClosed = false,
    this.openingTime,
    this.closingTime,
  });

  ScheduleItem copyWith({
    int? dayOfWeek,
    String? dayName,
    bool? isClosed,
    String? openingTime,
    String? closingTime,
  }) {
    return ScheduleItem(
      dayOfWeek: dayOfWeek ?? this.dayOfWeek,
      dayName: dayName ?? this.dayName,
      isClosed: isClosed ?? this.isClosed,
      openingTime: openingTime ?? this.openingTime,
      closingTime: closingTime ?? this.closingTime,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'day_of_week': dayOfWeek,
      'interval_index': 1,
      'opening_time': isClosed ? null : openingTime,
      'closing_time': isClosed ? null : closingTime,
      'is_closed': isClosed,
    };
  }
}

class SpecialDateItem {
  final String dateStr;
  final String isoDate;
  final String label;
  final String badgeText;
  final bool isClosed;
  final String? hours;
  final String? openingTime;
  final String? closingTime;

  const SpecialDateItem({
    required this.dateStr,
    required this.isoDate,
    required this.label,
    required this.badgeText,
    this.isClosed = false,
    this.hours,
    this.openingTime,
    this.closingTime,
  });

  SpecialDateItem copyWith({
    String? dateStr,
    String? isoDate,
    String? label,
    String? badgeText,
    bool? isClosed,
    String? hours,
    String? openingTime,
    String? closingTime,
  }) {
    return SpecialDateItem(
      dateStr: dateStr ?? this.dateStr,
      isoDate: isoDate ?? this.isoDate,
      label: label ?? this.label,
      badgeText: badgeText ?? this.badgeText,
      isClosed: isClosed ?? this.isClosed,
      hours: hours ?? this.hours,
      openingTime: openingTime ?? this.openingTime,
      closingTime: closingTime ?? this.closingTime,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'specific_date': isoDate,
      'date': isoDate,
      'opening_time': isClosed ? null : openingTime,
      'closing_time': isClosed ? null : closingTime,
      'is_closed': isClosed,
      'reason': label,
    };
  }
}

class RegistrationState {
  final String idempotencyKey;
  final String firstName;
  final String lastName;
  final String _fullName;
  String get fullName => (firstName.isNotEmpty || lastName.isNotEmpty)
      ? '$firstName $lastName'.trim()
      : _fullName;
  final String copNumber;
  final String clinicName;

  // Ubicación y mapa gestionados por separado según especificación HU0002
  final String clinicAddress; // Dirección escrita por el odontólogo en O-015
  final String clinicCity;
  final String clinicDistrict;
  final String? clinicReference;

  final double? geocodedLatitude; // Coordenada lat aproximada de la búsqueda
  final double? geocodedLongitude; // Coordenada lng aproximada de la búsqueda
  final String? geocodedAddressDisplay; // Texto devuelto por geocodificador
  final double selectedLatitude; // Coordenada lat confirmada/ajustada por el usuario
  final double selectedLongitude; // Coordenada lng confirmada/ajustada por el usuario
  final bool locationConfirmed; // Indicador de confirmación explícita
  final String? lastConfirmedAddress; // Dirección al momento de la confirmación
  final bool isGeocoding; // Indicador de búsqueda en progreso
  final List<GeocodingResult> geocodingCandidates; // Resultados múltiples para desambiguar
  final String? geocodingNotice; // Aviso discreto (ej. no encontrado o advertencia)

  // Compatibilidad con repositorios y endpoints que esperan clinicLatitude / clinicLongitude
  double get clinicLatitude => selectedLatitude;
  double get clinicLongitude => selectedLongitude;

  final List<ScheduleItem> schedules;
  final bool schedulesConfigured; // Verdadero únicamente tras guardar horarios deliberadamente
  final List<SpecialDateItem> specialSchedules;
  final String email;
  final String password;
  final String? phone;
  final bool consentAccepted;

  // Credential File
  final String? credentialFileName;
  final String? credentialFilePath;
  final Uint8List? credentialFileBytes;

  // UI & Network Status
  final bool isLoading;
  final String? generalError;
  final String? nameError;
  final String? copError;
  final String? clinicError;
  final String? emailError;
  final String? passwordError;
  final String? lastSubmittedFingerprint;
  final bool isCompleted;
  final int trialMonths;

  const RegistrationState({
    required this.idempotencyKey,
    this.firstName = '',
    this.lastName = '',
    String fullName = '',
    this.copNumber = '',
    this.clinicName = '',
    this.clinicAddress = '',
    this.clinicCity = 'Huánuco',
    this.clinicDistrict = 'Huánuco',
    this.clinicReference,
    this.geocodedLatitude,
    this.geocodedLongitude,
    this.geocodedAddressDisplay,
    this.selectedLatitude = -9.9306,
    this.selectedLongitude = -76.2422,
    this.locationConfirmed = false,
    this.lastConfirmedAddress,
    this.isGeocoding = false,
    this.geocodingCandidates = const [],
    this.geocodingNotice,
    this.schedules = const [],
    this.schedulesConfigured = false,
    this.specialSchedules = const [],
    this.email = '',
    this.password = '',
    this.phone = '',
    this.consentAccepted = false,
    this.credentialFileName,
    this.credentialFilePath,
    this.credentialFileBytes,
    this.isLoading = false,
    this.generalError,
    this.nameError,
    this.copError,
    this.clinicError,
    this.emailError,
    this.passwordError,
    this.lastSubmittedFingerprint,
    this.isCompleted = false,
    this.trialMonths = 6,
    // ignore: prefer_initializing_formals
  }) : _fullName = fullName;

  static RegistrationState initial(String initialIdempotencyKey) {
    final defaultSchedules = [
      const ScheduleItem(dayOfWeek: 1, dayName: 'Lunes', openingTime: '08:00', closingTime: '18:00'),
      const ScheduleItem(dayOfWeek: 2, dayName: 'Martes', openingTime: '08:00', closingTime: '18:00'),
      const ScheduleItem(dayOfWeek: 3, dayName: 'Miércoles', openingTime: '08:00', closingTime: '18:00'),
      const ScheduleItem(dayOfWeek: 4, dayName: 'Jueves', openingTime: '08:00', closingTime: '18:00'),
      const ScheduleItem(dayOfWeek: 5, dayName: 'Viernes', openingTime: '08:00', closingTime: '18:00'),
      const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', openingTime: '09:00', closingTime: '13:00'),
      const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true),
    ];

    final defaultSpecial = [
      const SpecialDateItem(
        dateStr: '1 nov 2026',
        isoDate: '2026-11-01',
        label: 'Día de Todos los Santos',
        badgeText: 'CERRADO',
        isClosed: true,
      ),
      const SpecialDateItem(
        dateStr: '25 dic 2026',
        isoDate: '2026-12-25',
        label: 'Navidad',
        badgeText: 'CERRADO',
        isClosed: true,
      ),
    ];

    return RegistrationState(
      idempotencyKey: initialIdempotencyKey,
      schedules: defaultSchedules,
      schedulesConfigured: false,
      specialSchedules: defaultSpecial,
    );
  }

  RegistrationState copyWith({
    String? idempotencyKey,
    String? firstName,
    String? lastName,
    String? fullName,
    String? copNumber,
    String? clinicName,
    String? clinicAddress,
    String? clinicCity,
    String? clinicDistrict,
    String? clinicReference,
    double? geocodedLatitude,
    double? geocodedLongitude,
    String? geocodedAddressDisplay,
    double? selectedLatitude,
    double? selectedLongitude,
    bool? locationConfirmed,
    String? lastConfirmedAddress,
    bool? isGeocoding,
    List<GeocodingResult>? geocodingCandidates,
    String? geocodingNotice,
    List<ScheduleItem>? schedules,
    bool? schedulesConfigured,
    List<SpecialDateItem>? specialSchedules,
    String? email,
    String? password,
    String? phone,
    bool? consentAccepted,
    String? credentialFileName,
    String? credentialFilePath,
    Uint8List? credentialFileBytes,
    bool? isLoading,
    String? generalError,
    String? nameError,
    String? copError,
    String? clinicError,
    String? emailError,
    String? passwordError,
    String? lastSubmittedFingerprint,
    bool? isCompleted,
    int? trialMonths,
  }) {
    return RegistrationState(
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      fullName: fullName ?? (firstName != null || lastName != null ? '' : _fullName),
      copNumber: copNumber ?? this.copNumber,
      clinicName: clinicName ?? this.clinicName,
      clinicAddress: clinicAddress ?? this.clinicAddress,
      clinicCity: clinicCity ?? this.clinicCity,
      clinicDistrict: clinicDistrict ?? this.clinicDistrict,
      clinicReference: clinicReference ?? this.clinicReference,
      geocodedLatitude: geocodedLatitude ?? this.geocodedLatitude,
      geocodedLongitude: geocodedLongitude ?? this.geocodedLongitude,
      geocodedAddressDisplay: geocodedAddressDisplay ?? this.geocodedAddressDisplay,
      selectedLatitude: selectedLatitude ?? this.selectedLatitude,
      selectedLongitude: selectedLongitude ?? this.selectedLongitude,
      locationConfirmed: locationConfirmed ?? this.locationConfirmed,
      lastConfirmedAddress: lastConfirmedAddress ?? this.lastConfirmedAddress,
      isGeocoding: isGeocoding ?? this.isGeocoding,
      geocodingCandidates: geocodingCandidates ?? this.geocodingCandidates,
      geocodingNotice: geocodingNotice ?? this.geocodingNotice,
      schedules: schedules ?? this.schedules,
      schedulesConfigured: schedulesConfigured ?? this.schedulesConfigured,
      specialSchedules: specialSchedules ?? this.specialSchedules,
      email: email ?? this.email,
      password: password ?? this.password,
      phone: phone ?? this.phone,
      consentAccepted: consentAccepted ?? this.consentAccepted,
      credentialFileName: credentialFileName ?? this.credentialFileName,
      credentialFilePath: credentialFilePath ?? this.credentialFilePath,
      credentialFileBytes: credentialFileBytes ?? this.credentialFileBytes,
      isLoading: isLoading ?? this.isLoading,
      generalError: generalError,
      nameError: nameError,
      copError: copError,
      clinicError: clinicError,
      emailError: emailError,
      passwordError: passwordError,
      lastSubmittedFingerprint: lastSubmittedFingerprint ?? this.lastSubmittedFingerprint,
      isCompleted: isCompleted ?? this.isCompleted,
      trialMonths: trialMonths ?? this.trialMonths,
    );
  }

  /// Genera un resumen claro y uniforme para el campo "Horario de Atención" en O-015
  String get scheduleSummaryText {
    // Si el usuario aún no ha configurado horarios explícitamente
    if (!schedulesConfigured) {
      return 'Seleccionar días y horarios';
    }

    final active = schedules.where((s) => !s.isClosed).toList()
      ..sort((a, b) => a.dayOfWeek.compareTo(b.dayOfWeek));

    // Caso A: Sin horarios configurados (todos cerrados)
    if (active.isEmpty) {
      return 'Seleccionar días y horarios';
    }

    // Verificar si todos los días activos tienen exactamente el mismo horario
    final firstOpen = active.first.openingTime ?? '08:00';
    final firstClose = active.first.closingTime ?? '18:00';
    final sameSchedule = active.every((s) => s.openingTime == firstOpen && s.closingTime == firstClose);

    // Verificar si los días activos son estrictamente consecutivos
    bool isConsecutive = true;
    for (int i = 0; i < active.length - 1; i++) {
      if (active[i + 1].dayOfWeek != active[i].dayOfWeek + 1) {
        isConsecutive = false;
        break;
      }
    }

    if (sameSchedule && isConsecutive) {
      final timeRange = '${_formatTime12h(firstOpen)} - ${_formatTime12h(firstClose)}';

      // Caso C: Todos los días activos con el mismo horario (Lun a Dom, 1 al 7)
      if (active.length == 7) {
        return 'Lun a Dom · $timeRange';
      }

      // Caso B: Días consecutivos con el mismo horario
      final startDay = _shortDayName(active.first.dayOfWeek);
      final endDay = _shortDayName(active.last.dayOfWeek);
      return '$startDay a $endDay · $timeRange';
    }

    // Casos D y E: Horarios diferentes entre días o días no consecutivos
    return '${active.length} días configurados';
  }

  static String _shortDayName(int dayOfWeek) {
    switch (dayOfWeek) {
      case 1:
        return 'Lun';
      case 2:
        return 'Mar';
      case 3:
        return 'Mié';
      case 4:
        return 'Jue';
      case 5:
        return 'Vie';
      case 6:
        return 'Sáb';
      case 7:
        return 'Dom';
      default:
        return '';
    }
  }

  static String _formatTime12h(String time24) {
    final clean = time24.trim();
    if (clean.toLowerCase().contains('am') || clean.toLowerCase().contains('pm')) {
      return clean;
    }
    final parts = clean.split(':');
    if (parts.length < 2) return clean;
    final hour = int.tryParse(parts[0]);
    final min = parts[1];
    if (hour == null) return clean;
    final isPm = hour >= 12;
    final h12 = (hour % 12 == 0) ? 12 : (hour % 12);
    final hStr = h12.toString().padLeft(2, '0');
    final period = isPm ? 'PM' : 'AM';
    return '$hStr:$min $period';
  }
}
