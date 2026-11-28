import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/intl.dart';
import '../../../../core/config/api_config.dart';

class AppointmentModel {
  final String id;
  final String clinicId;
  final String patientId;
  final String patientName;
  final String? dentistId;
  final String appointmentDate;
  final String startTime;
  final String endTime;
  final String appointmentType;
  final String status;
  final String? reason;
  final String? notes;
  final String? cancellationReason;
  final String? clinicalTag;
  final String? clinicalTagType;
  final String? statusTag;
  final List<String>? procedureNames;
  final String? appointmentCategory;
  final String? createdAt;
  final String? updatedAt;

  AppointmentModel({
    required this.id,
    required this.clinicId,
    required this.patientId,
    required this.patientName,
    this.dentistId,
    required this.appointmentDate,
    required this.startTime,
    required this.endTime,
    required this.appointmentType,
    required this.status,
    this.reason,
    this.notes,
    this.cancellationReason,
    this.clinicalTag,
    this.clinicalTagType,
    this.statusTag,
    this.procedureNames,
    this.appointmentCategory,
    this.createdAt,
    this.updatedAt,
  });

  factory AppointmentModel.fromJson(Map<String, dynamic> json) {
    return AppointmentModel(
      id: json['id']?.toString() ?? '',
      clinicId: json['clinic_id']?.toString() ?? '',
      patientId: json['patient_id']?.toString() ?? '',
      patientName: json['patient_name']?.toString() ?? 'Paciente',
      dentistId: json['dentist_id']?.toString(),
      appointmentDate: json['appointment_date']?.toString() ?? '',
      startTime: json['start_time']?.toString() ?? '09:00',
      endTime: json['end_time']?.toString() ?? '10:00',
      appointmentType: json['appointment_type']?.toString() ?? 'EVALUACION',
      status: json['status']?.toString() ?? 'PROGRAMADA',
      reason: json['reason']?.toString(),
      notes: json['notes']?.toString(),
      cancellationReason: json['cancellation_reason']?.toString(),
      clinicalTag: json['clinical_tag']?.toString(),
      clinicalTagType: json['clinical_tag_type']?.toString(),
      statusTag: json['status_tag']?.toString() ?? json['status']?.toString(),
      procedureNames: json['procedure_names'] is List
          ? (json['procedure_names'] as List).map((e) => e.toString()).toList()
          : null,
      appointmentCategory: json['appointment_category']?.toString(),
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
    );
  }

  String get displayCategory {
    if (appointmentCategory != null && appointmentCategory!.trim().isNotEmpty) {
      return appointmentCategory!.trim().toUpperCase();
    }
    final ctt = (clinicalTagType ?? '').toUpperCase().trim();
    final ct = (clinicalTag ?? '').toUpperCase().trim();
    if (ctt == 'FIRST_CONSULTATION' || ct == 'PRIMERA CONSULTA') {
      return 'FIRST_CONSULTATION';
    }
    if (ctt == 'XRAY_REVIEW' || ctt == 'DIAGNOSIS' || ct.contains('X-RAY') || ct.contains('DIAGNÓSTICO') || ct.contains('DIAGNOSTICO')) {
      return 'XRAY_DIAGNOSIS';
    }
    if (ct == 'LIMPIEZA' || ct == 'PROFILAXIS' || ct == 'MANTENIMIENTO' || ct == 'DESTARTAJE') {
      return 'MAINTENANCE_CLEANING';
    }
    if (ctt == 'PROCEDURES' || ctt == 'TREATMENT') {
      return 'PROCEDURES';
    }
    return 'OTHER';
  }

  String get displayClinicalTag {
    if (clinicalTag != null && clinicalTag!.trim().isNotEmpty) {
      return clinicalTag!.trim().toUpperCase();
    }
    final r = (reason ?? '').toUpperCase().trim();
    if (r.contains('RADIO') || r.contains('RAYOS') || r.contains('X-RAY')) {
      return 'REVISIÓN X-RAY';
    }
    if (r.contains('DIAGNÓSTICO') || r.contains('DIAGNOSTICO')) {
      return 'DIAGNÓSTICO';
    }
    if (r.contains('ENDODONCIA')) {
      return 'ENDODONCIA';
    }
    if (r.contains('LIMPIEZA') || r.contains('PROFILAXIS')) {
      return 'LIMPIEZA';
    }
    if (r.contains('RESINA')) {
      return 'RESINA SIMPLE';
    }
    if (r.contains('EXTRACCI')) {
      return 'EXTRACCIÓN SIMPLE';
    }
    if (r.contains('PROCEDIMIENTO')) {
      return 'PROCEDIMIENTOS';
    }
    return r.isNotEmpty ? r : (appointmentType.isNotEmpty ? appointmentType.toUpperCase() : 'CONSULTA');
  }

  String get displayStatusTag {
    final s = (statusTag ?? status).toUpperCase().trim();
    if (s == 'CONFIRMED') return 'CONFIRMADA';
    if (s == 'CANCELLED') return 'CANCELADA';
    if (s == 'SCHEDULED') return 'PROGRAMADA';
    return s;
  }

  int get durationMinutes {
    try {
      final sParts = startTime.split(':');
      final eParts = endTime.split(':');
      final sMins = int.parse(sParts[0]) * 60 + int.parse(sParts[1]);
      final eMins = int.parse(eParts[0]) * 60 + int.parse(eParts[1]);
      final diff = eMins - sMins;
      return diff > 0 ? diff : 30;
    } catch (_) {
      return 30;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'clinic_id': clinicId,
      'patient_id': patientId,
      'patient_name': patientName,
      'dentist_id': dentistId,
      'appointment_date': appointmentDate,
      'start_time': startTime,
      'end_time': endTime,
      'appointment_type': appointmentType,
      'status': status,
      'reason': reason,
      'notes': notes,
      'cancellation_reason': cancellationReason,
    };
  }
}

class ClinicScheduleItem {
  final int dayOfWeek;
  final int intervalIndex;
  final String? openingTime;
  final String? closingTime;
  final bool isClosed;

  ClinicScheduleItem({
    required this.dayOfWeek,
    this.intervalIndex = 1,
    this.openingTime,
    this.closingTime,
    this.isClosed = false,
  });

  factory ClinicScheduleItem.fromJson(Map<String, dynamic> json) {
    return ClinicScheduleItem(
      dayOfWeek: (json['day_of_week'] as num?)?.toInt() ?? 1,
      intervalIndex: (json['interval_index'] as num?)?.toInt() ?? 1,
      openingTime: json['opening_time']?.toString(),
      closingTime: json['closing_time']?.toString(),
      isClosed: json['is_closed'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'day_of_week': dayOfWeek,
      'interval_index': intervalIndex,
      'opening_time': openingTime,
      'closing_time': closingTime,
      'is_closed': isClosed,
    };
  }
}

class ClinicSpecialScheduleItem {
  final String specificDate;
  final String? reason;
  final bool isClosed;
  final String? openingTime;
  final String? closingTime;

  ClinicSpecialScheduleItem({
    required this.specificDate,
    this.reason,
    this.isClosed = true,
    this.openingTime,
    this.closingTime,
  });

  factory ClinicSpecialScheduleItem.fromJson(Map<String, dynamic> json) {
    return ClinicSpecialScheduleItem(
      specificDate: json['specific_date']?.toString() ?? json['special_date']?.toString() ?? '',
      reason: json['reason']?.toString(),
      isClosed: json['is_closed'] != false,
      openingTime: json['opening_time']?.toString(),
      closingTime: json['closing_time']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'specific_date': specificDate,
      'reason': reason,
      'is_closed': isClosed,
      'opening_time': openingTime,
      'closing_time': closingTime,
    };
  }
}

class ClinicDetailModel {
  final String id;
  final String professionalId;
  final String name;
  final String address;
  final String city;
  final String district;
  final String? reference;
  final double latitude;
  final double longitude;
  final bool isActive;
  final List<ClinicScheduleItem> schedules;
  final List<ClinicSpecialScheduleItem> specialSchedules;

  ClinicDetailModel({
    required this.id,
    required this.professionalId,
    required this.name,
    required this.address,
    required this.city,
    required this.district,
    this.reference,
    required this.latitude,
    required this.longitude,
    required this.isActive,
    required this.schedules,
    required this.specialSchedules,
  });

  factory ClinicDetailModel.fromJson(Map<String, dynamic> json) {
    final schList = (json['schedules'] as List<dynamic>?)
            ?.map((e) => ClinicScheduleItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    final specList = (json['special_schedules'] as List<dynamic>?)
            ?.map((e) => ClinicSpecialScheduleItem.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];

    return ClinicDetailModel(
      id: json['id']?.toString() ?? '',
      professionalId: json['professional_id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Clínica Odontológica',
      address: json['address']?.toString() ?? '',
      city: json['city']?.toString() ?? 'Huánuco',
      district: json['district']?.toString() ?? 'Huánuco',
      reference: json['reference']?.toString(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? -9.9306,
      longitude: (json['longitude'] as num?)?.toDouble() ?? -76.2422,
      isActive: json['is_active'] != false,
      schedules: schList,
      specialSchedules: specList,
    );
  }
}

class AppointmentRepository {
  final Dio _dio;
  final FlutterSecureStorage _storage;
  final bool? _overrideTest;

  bool get _isTest => _overrideTest ?? (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'));

  AppointmentRepository({
    Dio? dio,
    FlutterSecureStorage? storage,
    bool? isTest,
  })  : _dio = dio ?? Dio(),
        _storage = storage ?? const FlutterSecureStorage(),
        _overrideTest = isTest;

  // In-memory mock data for widget testing
  static final List<AppointmentModel> _mockAppointments = [
    AppointmentModel(
      id: 'app-001',
      clinicId: 'clinic-001',
      patientId: 'pat-001',
      patientName: 'Carlos Benítez',
      appointmentDate: '2026-10-28',
      startTime: '09:00:00',
      endTime: '10:00:00',
      appointmentType: 'EVALUACION',
      status: 'PROGRAMADA',
      reason: 'Evaluación de dolor leve',
      notes: 'Primera visita diagnóstica',
    ),
    AppointmentModel(
      id: 'app-002',
      clinicId: 'clinic-001',
      patientId: 'pat-002',
      patientName: 'Elena Rosales',
      appointmentDate: '2026-10-28',
      startTime: '15:00:00',
      endTime: '16:00:00',
      appointmentType: 'TRATAMIENTO',
      status: 'CONFIRMADA',
      reason: 'Curación con resina compuesta',
      notes: 'Pieza 16 Oclusal',
    ),
    AppointmentModel(
      id: 'app-003',
      clinicId: 'clinic-001',
      patientId: 'pat-003',
      patientName: 'Mauricio Solano',
      appointmentDate: '2026-10-28',
      startTime: '19:30:00',
      endTime: '20:30:00',
      appointmentType: 'CONTROL',
      status: 'PROGRAMADA',
      reason: 'Control postoperatorio',
    ),
  ];

  static ClinicDetailModel _mockClinic = ClinicDetailModel(
    id: 'clinic-001',
    professionalId: 'prof-001',
    name: 'DentiScan Huánuco Central',
    address: 'Jr. San Martín 450',
    city: 'Huánuco',
    district: 'Huánuco',
    reference: 'Frente a la Plaza de Armas',
    latitude: -9.9306,
    longitude: -76.2422,
    isActive: true,
    schedules: [
      ClinicScheduleItem(dayOfWeek: 1, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
      ClinicScheduleItem(dayOfWeek: 1, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
      ClinicScheduleItem(dayOfWeek: 2, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
      ClinicScheduleItem(dayOfWeek: 2, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
      ClinicScheduleItem(dayOfWeek: 3, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
      ClinicScheduleItem(dayOfWeek: 3, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
      ClinicScheduleItem(dayOfWeek: 4, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
      ClinicScheduleItem(dayOfWeek: 4, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
      ClinicScheduleItem(dayOfWeek: 5, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
      ClinicScheduleItem(dayOfWeek: 5, intervalIndex: 2, openingTime: '14:00:00', closingTime: '18:00:00'),
      ClinicScheduleItem(dayOfWeek: 6, intervalIndex: 1, openingTime: '08:00:00', closingTime: '13:00:00'),
      ClinicScheduleItem(dayOfWeek: 7, intervalIndex: 1, isClosed: true),
    ],
    specialSchedules: [
      ClinicSpecialScheduleItem(specificDate: '2026-11-20', reason: 'Mantenimiento de Unidades Dentales', isClosed: true),
      ClinicSpecialScheduleItem(specificDate: '2026-12-25', reason: 'Navidad', isClosed: true),
    ],
  );

  Future<String?> _getToken() async {
    if (_isTest) return 'mock_test_token';
    try {
      return await _storage.read(key: 'access_token');
    } catch (_) {
      return null;
    }
  }

  Future<List<AppointmentModel>> getAppointments({
    String? appointmentDate,
    String? startDate,
    String? endDate,
    String? patientId,
    String? status,
    String? appointmentType,
    String? timeBlock,
  }) async {
    if (_isTest) {
      final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
      var allMocks = List<AppointmentModel>.from(_mockAppointments);
      if (!allMocks.any((a) => a.appointmentDate == today)) {
        allMocks.addAll([
          AppointmentModel(
            id: 'app-today-001',
            clinicId: 'clinic-001',
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            appointmentDate: today,
            startTime: '09:00:00',
            endTime: '10:00:00',
            appointmentType: 'EVALUACION',
            status: 'PROGRAMADA',
            reason: 'Evaluación de dolor leve',
            notes: 'Primera visita diagnóstica',
            clinicalTag: 'PRIMERA CONSULTA',
            clinicalTagType: 'FIRST_CONSULTATION',
            statusTag: 'PROGRAMADA',
            appointmentCategory: 'FIRST_CONSULTATION',
          ),
          AppointmentModel(
            id: 'app-today-002',
            clinicId: 'clinic-001',
            patientId: 'pat-002',
            patientName: 'Elena Rosales',
            appointmentDate: today,
            startTime: '15:00:00',
            endTime: '16:00:00',
            appointmentType: 'TRATAMIENTO',
            status: 'CONFIRMADA',
            reason: 'Curación con resina compuesta',
            notes: 'Pieza 16 Oclusal',
            clinicalTag: 'RESINA SIMPLE',
            clinicalTagType: 'TREATMENT',
            statusTag: 'CONFIRMADA',
            appointmentCategory: 'PROCEDURES',
          ),
          AppointmentModel(
            id: 'app-today-003',
            clinicId: 'clinic-001',
            patientId: 'pat-003',
            patientName: 'Mauricio Solano',
            appointmentDate: today,
            startTime: '19:30:00',
            endTime: '20:30:00',
            appointmentType: 'CONTROL',
            status: 'PROGRAMADA',
            reason: 'Control semestral',
            clinicalTag: 'CONTROL',
            clinicalTagType: 'REASON',
            statusTag: 'PROGRAMADA',
            appointmentCategory: 'OTHER',
          ),
        ]);
      }
      var filtered = allMocks;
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

    final token = await _getToken();
    final queryParams = <String, dynamic>{};
    if (appointmentDate != null) queryParams['appointment_date'] = appointmentDate;
    if (startDate != null) queryParams['start_date'] = startDate;
    if (endDate != null) queryParams['end_date'] = endDate;
    if (patientId != null) queryParams['patient_id'] = patientId;
    if (status != null && status.isNotEmpty) queryParams['status'] = status;
    if (appointmentType != null && appointmentType.isNotEmpty) queryParams['appointment_type'] = appointmentType;
    if (timeBlock != null && timeBlock.isNotEmpty) queryParams['time_block'] = timeBlock;

    final response = await _dio.get(
      ApiConfig.appointments,
      queryParameters: queryParams,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      final list = response.data as List<dynamic>;
      return list.map((e) => AppointmentModel.fromJson(e as Map<String, dynamic>)).toList();
    }
    throw Exception('Error al cargar agenda de citas: ${response.statusCode}');
  }

  Future<AppointmentModel> createAppointment({
    required String patientId,
    required String patientName,
    required String appointmentDate,
    required String startTime,
    required String endTime,
    required String appointmentType,
    String? reason,
    String? notes,
  }) async {
    if (_isTest) {
      // Validar solapamiento en memoria para tests
      final hasOverlap = _mockAppointments.any((a) =>
          a.appointmentDate == appointmentDate &&
          a.status != 'CANCELADA' &&
          a.startTime.compareTo(endTime) < 0 &&
          a.endTime.compareTo(startTime) > 0);
      if (hasOverlap) {
        throw DioException(
          requestOptions: RequestOptions(path: ApiConfig.appointments),
          response: Response(
            requestOptions: RequestOptions(path: ApiConfig.appointments),
            statusCode: 409,
            data: {'detail': 'Conflicto de horario: Ya existe una cita activa en este intervalo.'},
          ),
        );
      }

      final newApp = AppointmentModel(
        id: 'app-${DateTime.now().millisecondsSinceEpoch}',
        clinicId: 'clinic-001',
        patientId: patientId,
        patientName: patientName,
        appointmentDate: appointmentDate,
        startTime: startTime.length == 5 ? '$startTime:00' : startTime,
        endTime: endTime.length == 5 ? '$endTime:00' : endTime,
        appointmentType: appointmentType,
        status: 'PROGRAMADA',
        reason: reason,
        notes: notes,
      );
      _mockAppointments.add(newApp);
      if (reason != null && reason.trim().isNotEmpty) {
        _mockLearnedReasons.add(reason.trim());
      }
      return newApp;
    }

    final token = await _getToken();
    final response = await _dio.post(
      ApiConfig.appointments,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
      data: {
        'patient_id': patientId,
        'patient_name': patientName,
        'appointment_date': appointmentDate,
        'start_time': startTime,
        'end_time': endTime,
        'appointment_type': appointmentType,
        'reason': reason,
        'notes': notes,
      },
    );

    if (response.statusCode == 201) {
      return AppointmentModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al agendar cita: ${response.statusCode}');
  }

  Future<AppointmentModel> rescheduleAppointment({
    required String appointmentId,
    required String appointmentDate,
    required String startTime,
    required String endTime,
    String? notes,
  }) async {
    if (_isTest) {
      final index = _mockAppointments.indexWhere((a) => a.id == appointmentId);
      if (index == -1) throw Exception('Cita no encontrada');
      final updated = AppointmentModel(
        id: appointmentId,
        clinicId: _mockAppointments[index].clinicId,
        patientId: _mockAppointments[index].patientId,
        patientName: _mockAppointments[index].patientName,
        appointmentDate: appointmentDate,
        startTime: startTime.length == 5 ? '$startTime:00' : startTime,
        endTime: endTime.length == 5 ? '$endTime:00' : endTime,
        appointmentType: _mockAppointments[index].appointmentType,
        status: 'PROGRAMADA',
        reason: _mockAppointments[index].reason,
        notes: notes ?? _mockAppointments[index].notes,
      );
      _mockAppointments[index] = updated;
      return updated;
    }

    final token = await _getToken();
    final response = await _dio.put(
      ApiConfig.appointment(appointmentId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
      data: {
        'appointment_date': appointmentDate,
        'start_time': startTime,
        'end_time': endTime,
        'notes': notes,
      },
    );

    if (response.statusCode == 200) {
      return AppointmentModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al reprogramar cita: ${response.statusCode}');
  }

  Future<AppointmentModel> cancelAppointment({
    required String appointmentId,
    required String cancellationReason,
  }) async {
    if (_isTest) {
      final index = _mockAppointments.indexWhere((a) => a.id == appointmentId);
      if (index == -1) throw Exception('Cita no encontrada');
      final cancelled = AppointmentModel(
        id: appointmentId,
        clinicId: _mockAppointments[index].clinicId,
        patientId: _mockAppointments[index].patientId,
        patientName: _mockAppointments[index].patientName,
        appointmentDate: _mockAppointments[index].appointmentDate,
        startTime: _mockAppointments[index].startTime,
        endTime: _mockAppointments[index].endTime,
        appointmentType: _mockAppointments[index].appointmentType,
        status: 'CANCELADA',
        cancellationReason: cancellationReason,
        reason: _mockAppointments[index].reason,
        notes: _mockAppointments[index].notes,
      );
      _mockAppointments[index] = cancelled;
      return cancelled;
    }

    final token = await _getToken();
    final response = await _dio.patch(
      ApiConfig.appointmentCancel(appointmentId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
      data: {
        'cancellation_reason': cancellationReason,
      },
    );

    if (response.statusCode == 200) {
      return AppointmentModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al cancelar cita: ${response.statusCode}');
  }

  Future<AppointmentModel> updateAppointmentStatus({
    required String appointmentId,
    required String status,
  }) async {
    if (_isTest) {
      final index = _mockAppointments.indexWhere((a) => a.id == appointmentId);
      if (index == -1) throw Exception('Cita no encontrada');
      final updated = AppointmentModel(
        id: appointmentId,
        clinicId: _mockAppointments[index].clinicId,
        patientId: _mockAppointments[index].patientId,
        patientName: _mockAppointments[index].patientName,
        appointmentDate: _mockAppointments[index].appointmentDate,
        startTime: _mockAppointments[index].startTime,
        endTime: _mockAppointments[index].endTime,
        appointmentType: _mockAppointments[index].appointmentType,
        status: status,
        reason: _mockAppointments[index].reason,
        notes: _mockAppointments[index].notes,
      );
      _mockAppointments[index] = updated;
      return updated;
    }

    final token = await _getToken();
    final response = await _dio.patch(
      ApiConfig.appointmentStatus(appointmentId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
      data: {
        'status': status,
      },
    );

    if (response.statusCode == 200) {
      return AppointmentModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al actualizar estado de la cita: ${response.statusCode}');
  }

  Future<AppointmentModel> confirmAppointment({
    required String appointmentId,
  }) async {
    if (_isTest) {
      final index = _mockAppointments.indexWhere((a) => a.id == appointmentId);
      if (index >= 0) {
        final updated = AppointmentModel(
          id: appointmentId,
          clinicId: _mockAppointments[index].clinicId,
          patientId: _mockAppointments[index].patientId,
          patientName: _mockAppointments[index].patientName,
          appointmentDate: _mockAppointments[index].appointmentDate,
          startTime: _mockAppointments[index].startTime,
          endTime: _mockAppointments[index].endTime,
          appointmentType: _mockAppointments[index].appointmentType,
          status: 'CONFIRMADA',
          reason: _mockAppointments[index].reason,
          notes: _mockAppointments[index].notes,
        );
        _mockAppointments[index] = updated;
        return updated;
      } else {
        final updated = AppointmentModel(
          id: appointmentId,
          clinicId: 'clinic-001',
          patientId: 'pat-001',
          patientName: 'Carlos Auditor QA',
          appointmentDate: '2026-11-12',
          startTime: '10:00:00',
          endTime: '10:45:00',
          appointmentType: 'EVALUACION',
          status: 'CONFIRMADA',
          reason: 'Tratamiento restaurador',
        );
        _mockAppointments.add(updated);
        return updated;
      }
    }

    final token = await _getToken();
    final response = await _dio.post(
      ApiConfig.appointmentConfirm(appointmentId),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200 || response.statusCode == 201) {
      return AppointmentModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al confirmar la cita: ${response.statusCode}');
  }

  Future<ClinicDetailModel> getMyClinic() async {
    if (_isTest) {
      return _mockClinic;
    }

    final token = await _getToken();
    final response = await _dio.get(
      ApiConfig.myClinicSettings,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return ClinicDetailModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al cargar datos de clínica: ${response.statusCode}');
  }

  Future<ClinicDetailModel> getClinicById(String clinicId) async {
    if (_isTest) {
      return _mockClinic;
    }

    final token = await _getToken();
    final response = await _dio.get(
      '${ApiConfig.baseUrl}/api/v1/clinics/$clinicId',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    if (response.statusCode == 200) {
      return ClinicDetailModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al cargar datos de clínica: ${response.statusCode}');
  }

  Future<Map<String, dynamic>> updateMyClinicSettings({
    String? name,
    String? address,
    String? city,
    String? district,
    String? reference,
    double? latitude,
    double? longitude,
  }) async {
    if (_isTest) {
      _mockClinic = ClinicDetailModel(
        id: _mockClinic.id,
        professionalId: _mockClinic.professionalId,
        name: name ?? _mockClinic.name,
        address: address ?? _mockClinic.address,
        city: city ?? _mockClinic.city,
        district: district ?? _mockClinic.district,
        reference: reference ?? _mockClinic.reference,
        latitude: latitude ?? _mockClinic.latitude,
        longitude: longitude ?? _mockClinic.longitude,
        isActive: _mockClinic.isActive,
        schedules: _mockClinic.schedules,
        specialSchedules: _mockClinic.specialSchedules,
      );
      return {'message': 'Configuración de clínica actualizada exitosamente'};
    }

    final token = await _getToken();
    final payload = <String, dynamic>{};
    if (name != null) payload['name'] = name;
    if (address != null) payload['address'] = address;
    if (city != null) payload['city'] = city;
    if (district != null) payload['district'] = district;
    if (reference != null) payload['reference'] = reference;
    if (latitude != null) payload['latitude'] = latitude;
    if (longitude != null) payload['longitude'] = longitude;

    final response = await _dio.put(
      ApiConfig.myClinicSettings,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
      data: payload,
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception('Error al actualizar ubicación de la clínica: ${response.statusCode}');
  }

  Future<ClinicDetailModel> updateMyClinicSchedules({
    required List<Map<String, dynamic>> schedules,
    List<Map<String, dynamic>>? specialSchedules,
  }) async {
    if (_isTest) {
      final schItems = schedules.map((e) => ClinicScheduleItem.fromJson(e)).toList();
      final specItems = (specialSchedules ?? []).map((e) => ClinicSpecialScheduleItem.fromJson(e)).toList();
      _mockClinic = ClinicDetailModel(
        id: _mockClinic.id,
        professionalId: _mockClinic.professionalId,
        name: _mockClinic.name,
        address: _mockClinic.address,
        city: _mockClinic.city,
        district: _mockClinic.district,
        reference: _mockClinic.reference,
        latitude: _mockClinic.latitude,
        longitude: _mockClinic.longitude,
        isActive: _mockClinic.isActive,
        schedules: schItems,
        specialSchedules: specItems,
      );
      return _mockClinic;
    }

    final token = await _getToken();
    final response = await _dio.put(
      ApiConfig.myClinicSchedules,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
      data: {
        'schedules': schedules,
        'special_schedules': specialSchedules ?? [],
      },
    );

    if (response.statusCode == 200) {
      return ClinicDetailModel.fromJson(response.data as Map<String, dynamic>);
    }
    throw Exception('Error al actualizar horarios de la clínica: ${response.statusCode}');
  }

  static final List<String> _mockLearnedReasons = [];

  Future<List<String>> getAppointmentReasons({String? query}) async {
    if (_isTest) {
      final combined = <String>[];
      final seen = <String>{};
      for (final r in _mockLearnedReasons) {
        final norm = _normalizeReason(r);
        if (seen.add(norm)) combined.add(r);
      }
      for (final app in _mockAppointments) {
        if (app.reason != null && app.reason!.isNotEmpty) {
          final norm = _normalizeReason(app.reason!);
          if (seen.add(norm)) combined.add(app.reason!);
        }
      }
      for (final base in kBaseDentalReasons) {
        final norm = _normalizeReason(base);
        if (seen.add(norm)) combined.add(base);
      }
      if (query != null && query.trim().isNotEmpty) {
        final qNorm = _normalizeReason(query);
        final exact = combined.where((r) => _normalizeReason(r) == qNorm).toList();
        final prefix = combined.where((r) => _normalizeReason(r).startsWith(qNorm) && !exact.contains(r)).toList();
        final contains = combined.where((r) => _normalizeReason(r).contains(qNorm) && !exact.contains(r) && !prefix.contains(r)).toList();
        return [...exact, ...prefix, ...contains];
      }
      return combined;
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.appointmentReasons,
        queryParameters: query != null && query.isNotEmpty ? {'query': query} : null,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      if (response.statusCode == 200 && response.data is List) {
        return (response.data as List).map((e) => e.toString()).toList();
      }
    } catch (_) {
      // Fallback a catálogo base local si hay error de red
    }

    if (query != null && query.trim().isNotEmpty) {
      final qNorm = _normalizeReason(query);
      return kBaseDentalReasons.where((r) => _normalizeReason(r).contains(qNorm)).toList();
    }
    return kBaseDentalReasons;
  }

  Future<List<Map<String, dynamic>>> getAvailableSlots({
    required String appointmentDate,
    required int durationMinutes,
    String? excludeAppointmentId,
    ClinicDetailModel? clinic,
  }) async {
    final targetClinic = clinic ?? (_isTest ? _mockClinic : null);

    if (_isTest && targetClinic != null) {
      return _computeLocalAvailableSlots(
        targetDateStr: appointmentDate,
        durationMinutes: durationMinutes,
        excludeAppointmentId: excludeAppointmentId,
        clinic: targetClinic,
        appointments: _mockAppointments,
      );
    }

    try {
      final token = await _getToken();
      final queryParams = <String, dynamic>{
        'appointment_date': appointmentDate,
        'duration_minutes': durationMinutes,
      };
      if (excludeAppointmentId != null && excludeAppointmentId.isNotEmpty) {
        queryParams['exclude_appointment_id'] = excludeAppointmentId;
      }
      final response = await _dio.get(
        ApiConfig.appointmentAvailableSlots,
        queryParameters: queryParams,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );

      if (response.statusCode == 200 && response.data is Map) {
        final data = response.data as Map<String, dynamic>;
        final rawSlots = data['available_slots'] as List<dynamic>? ?? [];
        return rawSlots.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {
      // Fallback local
    }

    if (targetClinic != null) {
      return _computeLocalAvailableSlots(
        targetDateStr: appointmentDate,
        durationMinutes: durationMinutes,
        excludeAppointmentId: excludeAppointmentId,
        clinic: targetClinic,
        appointments: _mockAppointments,
      );
    }
    return [];
  }

  Future<List<AppointmentModel>> getClinicBusySlots({
    required String startDate,
    required String endDate,
  }) async {
    if (_isTest) {
      return _mockAppointments.where((a) =>
        a.appointmentDate.compareTo(startDate) >= 0 &&
        a.appointmentDate.compareTo(endDate) <= 0 &&
        a.status != 'CANCELADA'
      ).toList();
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        '${ApiConfig.baseUrl}/api/v1/appointments/clinic-busy-slots',
        queryParameters: {
          'start_date': startDate,
          'end_date': endDate,
        },
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );

      if (response.statusCode == 200 && response.data is List) {
        final list = response.data as List;
        return list.map((e) {
          final m = Map<String, dynamic>.from(e as Map);
          return AppointmentModel(
            id: 'busy_${m['appointment_date']}_${m['start_time']}',
            clinicId: '',
            patientId: '',
            patientName: '',
            dentistId: '',
            appointmentDate: m['appointment_date']?.toString() ?? '',
            startTime: m['start_time']?.toString() ?? '',
            endTime: m['end_time']?.toString() ?? '',
            appointmentType: 'EVALUACION',
            status: 'CONFIRMADA',
          );
        }).toList();
      }
    } catch (_) {}
    return [];
  }

  static List<Map<String, dynamic>> _computeLocalAvailableSlots({
    required String targetDateStr,
    required int durationMinutes,
    String? excludeAppointmentId,
    required ClinicDetailModel clinic,
    required List<AppointmentModel> appointments,
  }) {
    DateTime targetDate;
    try {
      targetDate = DateTime.parse(targetDateStr);
    } catch (_) {
      targetDate = DateTime.now();
    }

    // 1. Feriados / excepciones específicas para esta fecha
    final intervals = <List<int>>[];
    bool isHandledBySpecial = false;

    for (final spec in clinic.specialSchedules) {
      if (spec.specificDate == targetDateStr) {
        isHandledBySpecial = true;
        if (spec.isClosed) {
          return []; // Cierre total
        }
        if (spec.openingTime != null && spec.closingTime != null) {
          final op = _parseTimeToMinutes(spec.openingTime!);
          final cl = _parseTimeToMinutes(spec.closingTime!);
          if (op < cl) intervals.add([op, cl]);
        }
        break;
      }
    }

    // 2. Horarios regulares si no hubo excepción específica para la fecha
    if (!isHandledBySpecial) {
      final dow = targetDate.weekday;
      final daySchedules = clinic.schedules.where((s) => s.dayOfWeek == dow && !s.isClosed).toList();
      if (daySchedules.isEmpty) {
        if (clinic.schedules.isNotEmpty) return [];
        if (dow == 7) return [];
      }

      for (final s in daySchedules) {
        if (s.openingTime != null && s.closingTime != null) {
          final op = _parseTimeToMinutes(s.openingTime!);
          final cl = _parseTimeToMinutes(s.closingTime!);
          if (op < cl) intervals.add([op, cl]);
        }
      }

      if (intervals.isEmpty) {
        if (dow <= 5) {
          intervals.add([8 * 60, 13 * 60]);
          intervals.add([14 * 60, 18 * 60]);
        } else if (dow == 6) {
          intervals.add([8 * 60, 13 * 60]);
        } else {
          return [];
        }
      }
    }

    final dayAppointments = appointments.where((a) =>
      a.appointmentDate == targetDateStr &&
      a.status != 'CANCELADA' &&
      (excludeAppointmentId == null || a.id != excludeAppointmentId)
    ).toList();

    final now = DateTime.now();
    final isToday = targetDate.year == now.year && targetDate.month == now.month && targetDate.day == now.day;
    final nowMins = now.hour * 60 + now.minute;

    final step = (durationMinutes % 30 != 0) ? 15 : 30;
    final slots = <Map<String, dynamic>>[];

    for (final interval in intervals) {
      final openM = interval[0];
      final closeM = interval[1];

      int curStart = openM;
      while (curStart + durationMinutes <= closeM) {
        final curEnd = curStart + durationMinutes;

        if (isToday && curStart <= nowMins) {
          curStart += step;
          continue;
        }

        final startStr = _formatMinutesToTime(curStart);
        final endStr = _formatMinutesToTime(curEnd);

        final hasOverlap = dayAppointments.any((a) {
          final aStart = _parseTimeToMinutes(a.startTime);
          final aEnd = _parseTimeToMinutes(a.endTime);
          return curStart < aEnd && curEnd > aStart;
        });

        if (!hasOverlap) {
          slots.add({
            'start_time': startStr,
            'end_time': endStr,
            'duration_minutes': durationMinutes,
            'display': '$startStr – $endStr',
          });
        }

        curStart += step;
      }
    }

    slots.sort((a, b) => (a['start_time'] as String).compareTo(b['start_time'] as String));
    return slots;
  }

  static int _parseTimeToMinutes(String timeStr) {
    final parts = timeStr.trim().split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return h * 60 + m;
  }

  static String _formatMinutesToTime(int totalMinutes) {
    final h = (totalMinutes ~/ 60).toString().padLeft(2, '0');
    final m = (totalMinutes % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String _normalizeReason(String text) {
    var s = text.trim().toLowerCase();
    s = s
        .replaceAll(RegExp(r'[áàäâ]'), 'a')
        .replaceAll(RegExp(r'[éèëê]'), 'e')
        .replaceAll(RegExp(r'[íìïî]'), 'i')
        .replaceAll(RegExp(r'[óòöô]'), 'o')
        .replaceAll(RegExp(r'[úùüû]'), 'u')
        .replaceAll(RegExp(r'[ñ]'), 'n');
    return s.replaceAll(RegExp(r'\s+'), ' ');
  }
}

const List<String> kBaseDentalReasons = [
  // Evaluación y diagnóstico
  'Primera consulta',
  'Evaluación odontológica general',
  'Diagnóstico dental',
  'Revisión radiográfica',
  'Evaluación panorámica',
  'Evaluación de caries',
  'Consulta de segunda opinión',
  'Control odontológico',
  'Evaluación preventiva',
  // Prevención
  'Profilaxis dental',
  'Limpieza dental',
  'Eliminación de sarro',
  'Aplicación de flúor',
  'Sellantes dentales',
  'Educación de higiene bucal',
  'Mantenimiento preventivo',
  // Operatoria y restauraciones
  'Tratamiento de caries',
  'Resina simple',
  'Resina compuesta',
  'Obturación dental',
  'Cambio de restauración',
  'Reparación de restauración',
  'Incrustación dental',
  'Restauración fracturada',
  // Endodoncia
  'Evaluación endodóntica',
  'Tratamiento de conducto',
  'Endodoncia unirradicular',
  'Endodoncia multirradicular',
  'Retratamiento endodóntico',
  'Control posterior a endodoncia',
  'Dolor posterior a endodoncia',
  // Periodoncia
  'Evaluación periodontal',
  'Gingivitis',
  'Periodontitis',
  'Raspado y alisado radicular',
  'Control periodontal',
  'Mantenimiento periodontal',
  'Sangrado gingival',
  // Cirugía y extracciones
  'Evaluación para extracción',
  'Extracción simple',
  'Extracción quirúrgica',
  'Tercer molar',
  'Control posoperatorio',
  'Retiro de suturas',
  'Cirugía oral',
  // Prótesis y rehabilitación
  'Evaluación protésica',
  'Corona dental',
  'Puente dental',
  'Prótesis removible',
  'Prótesis fija',
  'Ajuste de prótesis',
  'Reparación de prótesis',
  'Rehabilitación oral',
  // Ortodoncia
  'Evaluación de ortodoncia',
  'Instalación de brackets',
  'Control de ortodoncia',
  'Ajuste de brackets',
  'Alineadores',
  'Retención',
  'Revisión de aparato ortodóntico',
  // Implantología
  'Evaluación para implante',
  'Planificación de implantes',
  'Colocación de implante',
  'Control de implante',
  'Rehabilitación sobre implantes',
  // Estética dental
  'Blanqueamiento dental',
  'Carillas dentales',
  'Diseño de sonrisa',
  'Restauración estética',
  'Evaluación estética',
  // Odontopediatría
  'Evaluación odontopediátrica',
  'Prevención infantil',
  'Sellantes en niños',
  'Restauraciones infantiles',
  'Pulpotomía',
  'Pulpectomía',
  'Control de erupción dental',
  // Dolor, urgencias y otras consultas
  'Dolor dental',
  'Sensibilidad dental',
  'Inflamación',
  'Absceso dental',
  'Trauma dental',
  'Fractura dental',
  'Urgencia odontológica',
  'Evaluación de ATM',
  'Bruxismo',
  'Revisión de lesión oral',
  'Control de tratamiento',
];
