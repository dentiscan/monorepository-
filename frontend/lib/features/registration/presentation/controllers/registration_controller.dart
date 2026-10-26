import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:frontend/features/registration/data/geocoding_service.dart';
import 'package:frontend/features/registration/data/registration_repository.dart';
import 'package:frontend/features/registration/domain/geocoding_result.dart';
import 'package:frontend/features/registration/domain/registration_state.dart';

final geocodingServiceProvider = Provider<GeocodingService>((ref) {
  return GeocodingService();
});

final registrationRepositoryProvider = Provider<RegistrationRepository>((ref) {
  return RegistrationRepository();
});

final registrationControllerProvider =
    NotifierProvider<RegistrationController, RegistrationState>(
        RegistrationController.new);

class RegistrationController extends Notifier<RegistrationState> {
  RegistrationRepository get _repository =>
      ref.read(registrationRepositoryProvider);
  GeocodingService get _geocodingService =>
      ref.read(geocodingServiceProvider);

  @override
  RegistrationState build() {
    return RegistrationState.initial(const Uuid().v4());
  }

  void resetForm() {
    state = RegistrationState.initial(const Uuid().v4());
  }

  void updateFirstName(String val) => state = state.copyWith(firstName: val, nameError: null);
  void updateLastName(String val) => state = state.copyWith(lastName: val, nameError: null);
  void updateFullName(String val) => state = state.copyWith(fullName: val, nameError: null);
  void updateCopNumber(String val) => state = state.copyWith(copNumber: val, copError: null);
  void updateClinicName(String val) => state = state.copyWith(clinicName: val, clinicError: null);

  /// Al editar la dirección en O-015, si el usuario ya había confirmado el mapa
  /// y modifica sustancialmente el texto, se invalida la confirmación para evitar inconsistencias.
  void updateClinicAddress(String val) {
    final changedSubstantially = state.locationConfirmed &&
        state.lastConfirmedAddress != null &&
        val.trim().toLowerCase() != state.lastConfirmedAddress!.trim().toLowerCase();

    state = state.copyWith(
      clinicAddress: val,
      clinicError: null,
      locationConfirmed: changedSubstantially ? false : state.locationConfirmed,
      geocodingNotice: changedSubstantially
          ? 'Dirección modificada. Por favor, vuelve a confirmar la ubicación en el mapa.'
          : state.geocodingNotice,
    );
  }

  void updateEmail(String val) => state = state.copyWith(email: val, emailError: null);
  void updatePassword(String val) => state = state.copyWith(password: val, passwordError: null);
  void updatePhone(String val) => state = state.copyWith(phone: val);
  void toggleConsent(bool val) => state = state.copyWith(consentAccepted: val);

  /// Busca la dirección mediante geocodificación tolerante o coordenadas directas
  Future<void> searchAndSyncAddress(String address) async {
    final clean = address.trim();
    if (clean.isEmpty) {
      state = state.copyWith(
        isGeocoding: false,
        geocodedLatitude: null,
        geocodedLongitude: null,
        geocodedAddressDisplay: null,
        geocodingCandidates: const [],
        geocodingNotice: 'Escribe una dirección en O-015 para centrar el mapa.',
      );
      return;
    }

    // 0. Si el usuario ingresó coordenadas directas, aplicarlas sin llamar a Nominatim
    final directGps = GeocodingService.tryParseGpsCoordinates(clean);
    if (directGps != null) {
      final lat = directGps.$1;
      final lng = directGps.$2;
      final isInPeru = GeocodingService.isInPeruEnvelope(lat, lng);
      final notice = isInPeru
          ? 'Coordenadas GPS aplicadas (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}). Confirma en el mapa para fijar la entrada.'
          : 'Coordenadas GPS aplicadas (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}) fuera del rango peruano estándar. Confirma en el mapa.';

      state = state.copyWith(
        isGeocoding: false,
        geocodedLatitude: lat,
        geocodedLongitude: lng,
        geocodedAddressDisplay: 'Coordenadas GPS (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)})',
        selectedLatitude: lat,
        selectedLongitude: lng,
        geocodingCandidates: const [],
        geocodingNotice: notice,
      );
      return;
    }

    state = state.copyWith(isGeocoding: true, geocodingNotice: null);

    try {
      final results = await _geocodingService.searchAddress(clean);
      if (results.isNotEmpty) {
        final top = results.first;
        String noticeText;
        switch (top.precision) {
          case GeocodingPrecision.exact:
            noticeText = 'Dirección específica localizada. Puedes afinar el marcador en la entrada.';
            break;
          case GeocodingPrecision.street:
            noticeText = 'Calle o vía localizada (${top.displayName.split(',').take(2).join(', ')}). Ubica el número exacto.';
            break;
          case GeocodingPrecision.neighbourhood:
            noticeText = 'Barrio / Asentamiento Humano localizado (${top.displayName.split(',').take(2).join(', ')}). Desplaza el mapa y ajusta el marcador.';
            break;
          case GeocodingPrecision.district:
            noticeText = 'Ubicación aproximada por distrito (${top.displayName.split(',').take(2).join(', ')}). Ajusta el marcador en tu clínica.';
            break;
          case GeocodingPrecision.gps:
            noticeText = 'Ubicación centrada por coordenadas GPS.';
            break;
          case GeocodingPrecision.approximate:
            noticeText = 'Ubicación aproximada encontrada (${top.displayName.split(',').take(2).join(', ')}).';
            break;
        }

        if (results.length > 1) {
          noticeText += ' (${results.length} opciones disponibles)';
        }

        state = state.copyWith(
          isGeocoding: false,
          geocodedLatitude: top.latitude,
          geocodedLongitude: top.longitude,
          geocodedAddressDisplay: top.displayName,
          selectedLatitude: top.latitude,
          selectedLongitude: top.longitude,
          geocodingCandidates: results,
          geocodingNotice: noticeText,
        );
      } else {
        // Fallback discreto a Huánuco Centro (-9.9306, -76.2422) o conserva las seleccionadas
        state = state.copyWith(
          isGeocoding: false,
          geocodedLatitude: null,
          geocodedLongitude: null,
          geocodedAddressDisplay: null,
          geocodingCandidates: const [],
          selectedLatitude: state.selectedLatitude != 0.0 ? state.selectedLatitude : -9.9306,
          selectedLongitude: state.selectedLongitude != 0.0 ? state.selectedLongitude : -76.2422,
          geocodingNotice:
              'No se encontró la dirección exacta. Puedes ubicar manualmente la clínica en el mapa.',
        );
      }
    } catch (_) {
      state = state.copyWith(
        isGeocoding: false,
        geocodedLatitude: null,
        geocodedLongitude: null,
        geocodedAddressDisplay: null,
        geocodingCandidates: const [],
        geocodingNotice:
            'Servicio de geocodificación no disponible. Ubica manualmente la clínica en el mapa.',
      );
    }
  }

  /// Permite ingresar directamente coordenadas GPS desde el modal de O-029
  bool applyGpsCoordinates(double lat, double lng) {
    if (lat < -90.0 || lat > 90.0 || lng < -180.0 || lng > 180.0) {
      return false;
    }

    final isInPeru = GeocodingService.isInPeruEnvelope(lat, lng);
    final notice = isInPeru
        ? 'Coordenadas GPS aplicadas (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}). Confirma en el mapa para guardar.'
        : 'Coordenadas GPS (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}) fuera del territorio peruano estándar. Confirma en el mapa.';

    state = state.copyWith(
      selectedLatitude: lat,
      selectedLongitude: lng,
      geocodedLatitude: lat,
      geocodedLongitude: lng,
      geocodedAddressDisplay: 'Coordenadas GPS (${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)})',
      geocodingNotice: notice,
      geocodingCandidates: const [],
    );
    return true;
  }

  /// Selecciona uno de los resultados cuando la búsqueda es ambigua
  void selectCandidate(GeocodingResult candidate) {
    state = state.copyWith(
      selectedLatitude: candidate.latitude,
      selectedLongitude: candidate.longitude,
      geocodedLatitude: candidate.latitude,
      geocodedLongitude: candidate.longitude,
      geocodedAddressDisplay: candidate.displayName,
    );
  }

  /// Mueve el marcador en el mapa. NO modifica clinicAddress.
  void updateSelectedCoordinates(double lat, double lng) {
    state = state.copyWith(
      selectedLatitude: lat,
      selectedLongitude: lng,
    );
  }

  /// Confirma explícitamente la ubicación elegida por el usuario.
  /// NO modifica clinicAddress escrita por el odontólogo.
  void confirmLocation(double lat, double lng) {
    state = state.copyWith(
      selectedLatitude: lat,
      selectedLongitude: lng,
      locationConfirmed: true,
      lastConfirmedAddress: state.clinicAddress,
      geocodingNotice: null,
    );
  }

  /// Método retrocompatible
  void updateCoordinates(double lat, double lng, {String? address}) {
    state = state.copyWith(
      selectedLatitude: lat,
      selectedLongitude: lng,
      clinicAddress: address ?? state.clinicAddress,
      locationConfirmed: true,
      lastConfirmedAddress: address ?? state.clinicAddress,
    );
  }

  void setSchedules(List<ScheduleItem> schedules) {
    state = state.copyWith(schedules: schedules);
  }

  void updateDaySchedule({
    required int dayOfWeek,
    required bool isClosed,
    String? openTime,
    String? closeTime,
  }) {
    final updated = state.schedules.map((item) {
      if (item.dayOfWeek == dayOfWeek) {
        return item.copyWith(
          isClosed: isClosed,
          openingTime: isClosed ? null : (openTime ?? item.openingTime),
          closingTime: isClosed ? null : (closeTime ?? item.closingTime),
        );
      }
      return item;
    }).toList();

    state = state.copyWith(schedules: updated);
  }

  void addSpecialSchedule({
    required String dateStr,
    required String isoDate,
    required String label,
    required String badgeText,
    required bool isClosed,
    String? hours,
    String? openingTime,
    String? closingTime,
  }) {
    final item = SpecialDateItem(
      dateStr: dateStr,
      isoDate: isoDate,
      label: label,
      badgeText: badgeText,
      isClosed: isClosed,
      hours: hours,
      openingTime: openingTime,
      closingTime: closingTime,
    );
    state = state.copyWith(specialSchedules: [...state.specialSchedules, item]);
  }

  void removeSpecialSchedule(int index) {
    if (index >= 0 && index < state.specialSchedules.length) {
      final updated = List<SpecialDateItem>.from(state.specialSchedules)..removeAt(index);
      state = state.copyWith(specialSchedules: updated);
    }
  }

  void markSchedulesConfigured() {
    state = state.copyWith(schedulesConfigured: true);
  }

  void setCredentialFile({
    required String name,
    String? path,
    Uint8List? bytes,
  }) {
    state = state.copyWith(
      credentialFileName: name,
      credentialFilePath: path,
      credentialFileBytes: bytes,
    );
  }

  /// Valida los datos y ejecuta el registro contra el API Gateway
  Future<Map<String, dynamic>> submitRegistration() async {
    // 1. Validar Nombres y Apellidos
    if (state.firstName.trim().isEmpty && state.lastName.trim().isEmpty) {
      final nameClean = state.fullName.trim();
      if (nameClean.isEmpty) {
        const msg = 'Los nombres y apellidos son obligatorios.';
        state = state.copyWith(isLoading: false, nameError: msg);
        return {'status': 'error', 'field': 'full_name', 'message': msg};
      }
      final nameParts = nameClean.split(RegExp(r'\s+'));
      if (nameParts.length < 2) {
        const msg = 'Ingrese su nombre y al menos un apellido.';
        state = state.copyWith(isLoading: false, nameError: msg);
        return {'status': 'error', 'field': 'full_name', 'message': msg};
      }
    } else {
      if (state.firstName.trim().isEmpty) {
        const msg = 'El nombre es obligatorio.';
        state = state.copyWith(isLoading: false, nameError: msg);
        return {'status': 'error', 'field': 'first_name', 'message': msg};
      }
      if (state.lastName.trim().isEmpty) {
        const msg = 'El apellido es obligatorio.';
        state = state.copyWith(isLoading: false, nameError: msg);
        return {'status': 'error', 'field': 'last_name', 'message': msg};
      }
    }

    // 2. Validar COP
    final copClean = state.copNumber.trim();
    final copRegex = RegExp(r'^[0-9]{4,6}$');
    if (!copRegex.hasMatch(copClean)) {
      final msg = copClean.isEmpty
          ? 'El número de colegiatura (COP) es obligatorio.'
          : 'El número de colegiatura COP "$copClean" no tiene un formato válido (debe contener entre 4 y 6 dígitos numéricos).';
      state = state.copyWith(
        isLoading: false,
        copError: msg,
      );
      return {'status': 'cop_error', 'field': 'cop', 'message': msg};
    }

    // 3. Validar Datos de Clínica
    if (state.clinicName.trim().isEmpty || state.clinicAddress.trim().isEmpty) {
      const msg = 'Nombre y dirección de la clínica son campos obligatorios.';
      state = state.copyWith(
        isLoading: false,
        clinicError: msg,
      );
      return {'status': 'clinic_error', 'field': 'clinic', 'message': msg};
    }

    // Validar que el odontólogo haya confirmado la ubicación en el mapa
    if (!state.locationConfirmed) {
      const msg = 'Debes seleccionar y confirmar la ubicación exacta de la clínica en el mapa antes de continuar.';
      state = state.copyWith(
        isLoading: false,
        clinicError: msg,
      );
      return {'status': 'clinic_error', 'field': 'clinic', 'message': msg};
    }

    // 4. Validar Consentimiento de Ley 29733
    if (!state.consentAccepted) {
      const msg = 'Debe aceptar los términos y el tratamiento de datos personales (Ley N.° 29733).';
      state = state.copyWith(
        isLoading: false,
        generalError: msg,
      );
      return {'status': 'error', 'field': 'consent', 'message': msg};
    }

    // 5. Validar Correo Electrónico
    final emailClean = state.email.trim();
    final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    if (emailClean.isEmpty || !emailRegex.hasMatch(emailClean)) {
      const msg = 'Ingrese un correo electrónico válido (ej. nombre@correo.com).';
      state = state.copyWith(isLoading: false, emailError: msg);
      return {'status': 'error', 'field': 'email', 'message': msg};
    }

    // 6. Validar Contraseña (mínimo 8 caracteres alineado con Identity Service)
    if (state.password.length < 8) {
      const msg = 'La contraseña debe tener al menos 8 caracteres.';
      state = state.copyWith(isLoading: false, passwordError: msg);
      return {'status': 'error', 'field': 'password', 'message': msg};
    }

    // Manejo seguro de Idempotency-Key: reutiliza la misma clave si los datos son idénticos
    final currentFingerprint = '${state.email.trim()}|${state.password}|${state.fullName.trim()}|${state.copNumber.trim()}|${state.clinicName.trim()}|${state.clinicAddress.trim()}|${state.clinicLatitude}|${state.clinicLongitude}';
    String idempotencyKey = state.idempotencyKey;
    if (idempotencyKey.isEmpty || state.lastSubmittedFingerprint != currentFingerprint) {
      idempotencyKey = const Uuid().v4();
    }

    state = state.copyWith(
      isLoading: true,
      generalError: null,
      nameError: null,
      copError: null,
      clinicError: null,
      emailError: null,
      passwordError: null,
      idempotencyKey: idempotencyKey,
      lastSubmittedFingerprint: currentFingerprint,
    );

    try {
      final result = await _repository.registerDentist(state);

      int months = 6;
      if (result.containsKey('subscription') && result['subscription'] != null) {
        months = result['subscription']['months_remaining'] ?? 6;
      }

      state = state.copyWith(
        isLoading: false,
        isCompleted: true,
        trialMonths: months,
      );

      return {'status': 'success', 'data': result};
    } on DioException catch (e) {
      // Verificar si la Saga ya se completó exitosamente antes de reportar fallo
      try {
        final sagaStatus = await _repository.getSagaStatus(state.idempotencyKey);
        if (sagaStatus['status'] == 'COMPLETED') {
          state = state.copyWith(
            isLoading: false,
            isCompleted: true,
            trialMonths: 6,
          );
          return {'status': 'success', 'data': sagaStatus};
        }
      } catch (_) {
        // Ignorar error al consultar status y procesar respuesta de Dio
      }

      String errMsg = 'No pudimos completar tu registro. Inténtalo nuevamente o verifica tus datos.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        final detail = e.response!.data['detail'];
        if (detail is String && detail.trim().isNotEmpty) {
          errMsg = detail;
        } else if (detail is List) {
          errMsg = detail.map((d) => d is Map && d.containsKey('msg') ? d['msg'].toString() : d.toString()).join('; ');
        }
      } else if (e.type == DioExceptionType.connectionTimeout ||
                 e.type == DioExceptionType.receiveTimeout ||
                 e.type == DioExceptionType.sendTimeout ||
                 e.type == DioExceptionType.connectionError) {
        errMsg = 'No pudimos conectar con el servidor. Verifica tu conexión a internet e inténtalo nuevamente.';
      }

      final lower = errMsg.toLowerCase();
      if (lower.contains('cop') || (e.response?.statusCode == 409 && lower.contains('colegiatura'))) {
        state = state.copyWith(isLoading: false, copError: errMsg);
        return {'status': 'cop_error', 'field': 'cop', 'message': errMsg};
      }
      if (lower.contains('correo') || lower.contains('email') || (e.response?.statusCode == 409 && lower.contains('registrado'))) {
        const emailMsg = 'El correo electrónico ya se encuentra registrado. Inicie sesión o utilice otro correo.';
        state = state.copyWith(isLoading: false, emailError: emailMsg);
        return {'status': 'error', 'field': 'email', 'message': emailMsg};
      }
      if (lower.contains('contraseña') || lower.contains('password')) {
        state = state.copyWith(isLoading: false, passwordError: errMsg);
        return {'status': 'error', 'field': 'password', 'message': errMsg};
      }
      if (lower.contains('nombre') || lower.contains('apellido') || lower.contains('first_name') || lower.contains('last_name')) {
        state = state.copyWith(isLoading: false, nameError: errMsg);
        return {'status': 'error', 'field': 'full_name', 'message': errMsg};
      }
      if (lower.contains('clínica') || lower.contains('clinic') || lower.contains('dirección')) {
        state = state.copyWith(isLoading: false, clinicError: errMsg);
        return {'status': 'clinic_error', 'field': 'clinic', 'message': errMsg};
      }
      if (lower.contains('archivo') || lower.contains('pdf') || lower.contains('colegiatura subido')) {
        state = state.copyWith(isLoading: false, generalError: errMsg);
        return {'status': 'error', 'field': 'file', 'message': errMsg};
      }

      // Si es un error 500 no controlado por el backend, presentar mensaje amigable seguro
      if (e.response?.statusCode != null && e.response!.statusCode! >= 500) {
        errMsg = 'No pudimos completar tu registro. Inténtalo nuevamente o verifica tus datos.';
      }

      state = state.copyWith(
        isLoading: false,
        generalError: errMsg,
      );
      return {'status': 'error', 'message': errMsg};
    } catch (e) {
      const msg = 'No pudimos completar tu registro. Inténtalo nuevamente o verifica tus datos.';
      state = state.copyWith(
        isLoading: false,
        generalError: msg,
      );
      return {'status': 'error', 'message': msg};
    }
  }
}
