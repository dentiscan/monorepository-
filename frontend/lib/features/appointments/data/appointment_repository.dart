import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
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
      createdAt: json['created_at']?.toString(),
      updatedAt: json['updated_at']?.toString(),
    );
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
      ClinicScheduleItem(dayOfWeek: 1, intervalIndex: 2, openingTime: '15:00:00', closingTime: '20:00:00'),
      ClinicScheduleItem(dayOfWeek: 2, intervalIndex: 1, openingTime: '08:00:00', closingTime: '18:00:00'),
      ClinicScheduleItem(dayOfWeek: 7, intervalIndex: 1, isClosed: true),
    ],
    specialSchedules: [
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
      var filtered = List<AppointmentModel>.from(_mockAppointments);
      if (appointmentDate != null) {
        filtered = filtered.where((a) => a.appointmentDate == appointmentDate).toList();
      }
      if (status != null && status.isNotEmpty) {
        filtered = filtered.where((a) => a.status.toUpperCase() == status.toUpperCase()).toList();
      }
      if (appointmentType != null && appointmentType.isNotEmpty) {
        filtered = filtered.where((a) => a.appointmentType.toUpperCase() == appointmentType.toUpperCase()).toList();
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
}
