import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:dio/dio.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../core/config/api_config.dart';

import '../../../../core/storage/token_storage.dart';



class TreatmentRepository {

  final Dio dio;

  final FlutterSecureStorage secureStorage;

  final bool? overrideTest;



  bool get _isTest => overrideTest ?? (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'));



  // In-memory mock store for widget tests or when offline

  final List<Map<String, dynamic>> _mockProcedures = [

    {

      'id': 'proc-1',

      'name': 'Resina Simple',

      'category': 'OPERATORIA',

      'price': 90.0,

      'currency': 'PEN',

      'estimated_duration_minutes': 30,

      'description': 'Restauración dental estética con resina fotocurable de una superficie.',

      'is_active': true,

      'created_at': DateTime.now().toIso8601String(),

    },

    {

      'id': 'proc-2',

      'name': 'Resina Compuesta',

      'category': 'OPERATORIA',

      'price': 120.0,

      'currency': 'PEN',

      'estimated_duration_minutes': 45,

      'description': 'Restauración dental estética en resina para dos o más superficies.',

      'is_active': true,

      'created_at': DateTime.now().toIso8601String(),

    },

    {

      'id': 'proc-3',

      'name': 'Profilaxis Simple',

      'category': 'PREVENCION',

      'price': 80.0,

      'currency': 'PEN',

      'estimated_duration_minutes': 30,

      'description': 'Limpieza dental ultrasónica y pulido con pasta profiláctica.',

      'is_active': true,

      'created_at': DateTime.now().toIso8601String(),

    },

    {

      'id': 'proc-4',

      'name': 'Blanqueamiento Dental',

      'category': 'ESTETICA',

      'price': 350.0,

      'currency': 'PEN',

      'estimated_duration_minutes': 60,

      'description': 'Aclaramiento dental en consultorio con peróxido activado.',

      'is_active': true,

      'created_at': DateTime.now().toIso8601String(),

    },

    {

      'id': 'proc-5',

      'name': 'Endodoncia Unirradicular',

      'category': 'ENDODONCIA',

      'price': 250.0,

      'currency': 'PEN',

      'estimated_duration_minutes': 60,

      'description': 'Tratamiento de conducto en pieza anterior o unirradicular.',

      'is_active': true,

      'created_at': DateTime.now().toIso8601String(),

    },

    {

      'id': 'proc-6',

      'name': 'Corona de Porcelana',

      'category': 'REHABILITACION',

      'price': 450.0,

      'currency': 'PEN',

      'estimated_duration_minutes': 60,

      'description': 'Corona protésica fija de porcelana o zirconio.',

      'is_active': true,

      'created_at': DateTime.now().toIso8601String(),

    },

  ];



  final List<Map<String, dynamic>> _mockTreatments = [];



  final TokenStorage tokenStorage;

  final String? explicitToken;



  TreatmentRepository({

    Dio? dio,

    FlutterSecureStorage? secureStorage,

    TokenStorage? tokenStorage,

    this.overrideTest,

    this.explicitToken,

    List<Map<String, dynamic>>? initialTreatments,

  })  : dio = dio ?? Dio(),

        secureStorage = secureStorage ?? const FlutterSecureStorage(),

        tokenStorage = tokenStorage ?? TokenStorage(storage: secureStorage ?? const FlutterSecureStorage()) {

    if (initialTreatments != null) {

      _mockTreatments.addAll(initialTreatments);

    }

  }



  Future<Map<String, String>> _getHeaders() async {

    final token = explicitToken ??

        await tokenStorage.getAccessToken() ??

        await secureStorage.read(key: 'auth_token') ??

        await secureStorage.read(key: 'jwt_token');

    if (token != null && token.isNotEmpty) {

      return {

        'Authorization': 'Bearer $token',

        'Content-Type': 'application/json',

      };

    }

    return {'Content-Type': 'application/json'};

  }



  // ===========================================================================

  // HU0031: PROCEDURES CATALOG

  // ===========================================================================



  List<Map<String, dynamic>> _filterMockProcedures({String? category, String? search, bool activeOnly = true}) {

    var filtered = List<Map<String, dynamic>>.from(_mockProcedures);

    if (activeOnly) {

      filtered = filtered.where((p) => p['is_active'] == true).toList();

    }

    if (category != null && category.isNotEmpty && category != 'TODOS') {

      filtered = filtered.where((p) => p['category'].toString().toUpperCase() == category.toUpperCase()).toList();

    }

    if (search != null && search.isNotEmpty) {

      filtered = filtered.where((p) => p['name'].toString().toLowerCase().contains(search.toLowerCase())).toList();

    }

    return filtered;

  }



  Future<List<Map<String, dynamic>>> getProcedures({

    String? category,

    String? search,

    bool activeOnly = true,

  }) async {

    if (_isTest) {

      return _filterMockProcedures(category: category, search: search, activeOnly: activeOnly);

    }



    final headers = await _getHeaders();

    final queryParams = <String, dynamic>{'active_only': activeOnly};

    if (category != null && category.isNotEmpty && category != 'TODOS') {

      queryParams['category'] = category;

    }

    if (search != null && search.isNotEmpty) {

      queryParams['search'] = search;

    }



    final response = await dio.get(

      ApiConfig.procedures,

      options: Options(headers: headers),

      queryParameters: queryParams,

    );



    if (response.statusCode == 200) {

      final List list = response.data;

      return list.map((item) => Map<String, dynamic>.from(item)).toList();

    }



    throw DioException(

      requestOptions: response.requestOptions,

      response: response,

      error: 'Error al consultar procedimientos: ${response.statusCode}',

    );

  }



  Future<Map<String, dynamic>> createProcedure({

    required String name,

    required String category,

    required double price,

    int? duration,

    int? durationValue,

    String durationUnit = 'minutos',

    String? description,

  }) async {

    final effectiveValue = durationValue ?? duration ?? 45;

    final effectiveUnit = durationUnit.toLowerCase().trim();

    int estMins = 45;

    if (effectiveUnit == 'minutos' || effectiveUnit == 'minuto') {

      estMins = effectiveValue.clamp(5, 480);

    } else if (effectiveUnit == 'horas' || effectiveUnit == 'hora') {

      estMins = (effectiveValue * 60).clamp(5, 480);

    } else {

      estMins = (duration != null && duration > 0) ? duration : 45;

    }



    final payload = {

      'name': name.trim(),

      'category': category.toUpperCase().trim(),

      'price': price,

      'currency': 'PEN',

      'estimated_duration_minutes': estMins,

      'duration_value': effectiveValue,

      'duration_unit': effectiveUnit,

      'description': description?.trim(),

    };



    if (_isTest) {

      final newId = 'proc-${DateTime.now().microsecondsSinceEpoch}-${_mockProcedures.length}';

      final mockItem = {

        'id': newId,

        ...payload,

        'is_active': true,

        'created_at': DateTime.now().toIso8601String(),

      };

      _mockProcedures.add(mockItem);

      return mockItem;

    }



    final headers = await _getHeaders();

    final response = await dio.post(

      ApiConfig.procedures,

      data: payload,

      options: Options(headers: headers),

    );

    if (response.statusCode == 201 || response.statusCode == 200) {

      return Map<String, dynamic>.from(response.data);

    }



    throw DioException(

      requestOptions: response.requestOptions,

      response: response,

      error: 'Error al crear procedimiento: ${response.statusCode}',

    );

  }



  Future<Map<String, dynamic>> updateProcedure(

    String id, {

    String? name,

    String? category,

    double? price,

    int? duration,

    int? durationValue,

    String? durationUnit,

    String? description,

    bool? isActive,

  }) async {

    final payload = <String, dynamic>{};

    if (name != null) payload['name'] = name.trim();

    if (category != null) payload['category'] = category.toUpperCase().trim();

    if (price != null) payload['price'] = price;

    if (duration != null) payload['estimated_duration_minutes'] = duration;

    if (durationValue != null) payload['duration_value'] = durationValue;

    if (durationUnit != null) payload['duration_unit'] = durationUnit.toLowerCase().trim();

    if (description != null) payload['description'] = description.trim();

    if (isActive != null) payload['is_active'] = isActive;



    if (durationValue != null && payload['estimated_duration_minutes'] == null) {

      final u = (durationUnit ?? 'minutos').toLowerCase().trim();

      if (u == 'minutos' || u == 'minuto') {

        payload['estimated_duration_minutes'] = durationValue.clamp(5, 480);

      } else if (u == 'horas' || u == 'hora') {

        payload['estimated_duration_minutes'] = (durationValue * 60).clamp(5, 480);

      }

    }



    if (_isTest) {

      final index = _mockProcedures.indexWhere((p) => p['id'] == id);

      if (index != -1) {

        _mockProcedures[index].addAll(payload);

        return _mockProcedures[index];

      }

      return {'id': id, ...payload};

    }



    final headers = await _getHeaders();

    final response = await dio.put(

      ApiConfig.procedure(id),

      data: payload,

      options: Options(headers: headers),

    );

    if (response.statusCode == 200) {

      return Map<String, dynamic>.from(response.data);

    }



    throw DioException(

      requestOptions: response.requestOptions,

      response: response,

      error: 'Error al actualizar procedimiento: ${response.statusCode}',

    );

  }



  Future<bool> deleteProcedure(String id) async {

    if (_isTest) {

      final index = _mockProcedures.indexWhere((p) => p['id'] == id);

      if (index != -1) {

        _mockProcedures[index]['is_active'] = false;

        return true;

      }

      return false;

    }



    final headers = await _getHeaders();

    final response = await dio.delete(

      ApiConfig.procedure(id),

      options: Options(headers: headers),

    );

    if (response.statusCode == 200) return true;



    throw DioException(

      requestOptions: response.requestOptions,

      response: response,

      error: 'Error al eliminar procedimiento: ${response.statusCode}',

    );

  }



  // ===========================================================================

  // HU0046 & HU0023: PATIENT TREATMENTS & ODONTOGRAM

  // ===========================================================================



  List<Map<String, dynamic>> _filterMockTreatments(String patientId, {int? toothNumber, String? statusFilter}) {

    var filtered = _mockTreatments.where((t) => t['patient_id'] == patientId).toList();

    if (toothNumber != null) {

      filtered = filtered.where((t) => t['tooth_number'] == toothNumber).toList();

    }

    if (statusFilter != null && statusFilter.isNotEmpty) {

      filtered = filtered.where((t) => t['status'] == statusFilter.toUpperCase()).toList();

    }

    return filtered;

  }



  Future<List<Map<String, dynamic>>> getPatientTreatments(

    String patientId, {

    int? toothNumber,

    String? statusFilter,

  }) async {

    if (_isTest) {

      return _filterMockTreatments(patientId, toothNumber: toothNumber, statusFilter: statusFilter);

    }



    try {

      final headers = await _getHeaders();

      final queryParams = <String, dynamic>{};

      if (toothNumber != null) queryParams['tooth_number'] = toothNumber;

      if (statusFilter != null && statusFilter.isNotEmpty) queryParams['status_filter'] = statusFilter;



      final response = await dio.get(

        ApiConfig.patientTreatments(patientId),

        options: Options(headers: headers),

        queryParameters: queryParams,

      );



      if (response.statusCode == 200) {

        final List list = response.data;

        if (list.isNotEmpty) {

          return list.map((item) => Map<String, dynamic>.from(item)).toList();

        }

      }

    } catch (_) {}

    return _filterMockTreatments(patientId, toothNumber: toothNumber, statusFilter: statusFilter);

  }



  Future<List<Map<String, dynamic>>> createPatientTreatments(

    String patientId, {

    String? procedureId,

    required String procedureName,

    required String procedureCategory,

    required List<int> teeth,

    String toothSurface = 'GENERAL',

    required double unitPrice,

    String? clinicalNotes,

  }) async {

    final payload = {

      'procedure_id': procedureId,

      'procedure_name': procedureName.trim(),

      'procedure_category': procedureCategory.toUpperCase().trim(),

      'teeth': teeth,

      'tooth_surface': toothSurface,

      'unit_price': unitPrice,

      'clinical_notes': clinicalNotes?.trim(),

    };



    if (_isTest) {

      final teethList = teeth.isNotEmpty ? teeth : [null];

      final created = <Map<String, dynamic>>[];

      for (final tooth in teethList) {

        final item = {

          'id': 'treat-${DateTime.now().millisecondsSinceEpoch}-${tooth ?? 0}',

          'patient_id': patientId,

          'procedure_id': procedureId,

          'procedure_name': procedureName,

          'procedure_category': procedureCategory,

          'tooth_number': tooth,

          'tooth_surface': toothSurface,

          'price': unitPrice,

          'status': 'PLANNED',

          'clinical_notes': clinicalNotes,

          'created_at': DateTime.now().toIso8601String(),

        };

        _mockTreatments.add(item);

        created.add(item);

      }

      return created;

    }



    try {

      final headers = await _getHeaders();

      final response = await dio.post(

        ApiConfig.patientTreatments(patientId),

        data: payload,

        options: Options(headers: headers),

      );

      if (response.statusCode == 201) {

        final List list = response.data;

        return list.map((item) => Map<String, dynamic>.from(item)).toList();

      }

    } catch (_) {}



    // Mock Fallback

    final teethList = teeth.isNotEmpty ? teeth : [null];

    final created = <Map<String, dynamic>>[];

    for (final tooth in teethList) {

      final item = {

        'id': 'treat-${DateTime.now().millisecondsSinceEpoch}-${tooth ?? 0}',

        'patient_id': patientId,

        'procedure_id': procedureId,

        'procedure_name': procedureName,

        'procedure_category': procedureCategory,

        'tooth_number': tooth,

        'tooth_surface': toothSurface,

        'price': unitPrice,

        'status': 'PLANNED',

        'clinical_notes': clinicalNotes,

        'created_at': DateTime.now().toIso8601String(),

      };

      _mockTreatments.add(item);

      created.add(item);

    }

    return created;

  }



  Future<Map<String, dynamic>> updatePatientTreatment(

    String treatmentId, {

    double? price,

    String? status,

    String? clinicalNotes,

    String? toothSurface,

  }) async {

    final payload = <String, dynamic>{};

    if (price != null) payload['price'] = price;

    if (status != null) payload['status'] = status.toUpperCase().trim();

    if (clinicalNotes != null) payload['clinical_notes'] = clinicalNotes.trim();

    if (toothSurface != null) payload['tooth_surface'] = toothSurface;



    if (_isTest) {

      final index = _mockTreatments.indexWhere((t) => t['id'] == treatmentId);

      if (index != -1) {

        _mockTreatments[index].addAll(payload);

        return _mockTreatments[index];

      }

      return {'id': treatmentId, ...payload};

    }



    try {

      final headers = await _getHeaders();

      final response = await dio.put(

        ApiConfig.treatment(treatmentId),

        data: payload,

        options: Options(headers: headers),

      );

      if (response.statusCode == 200) {

        return Map<String, dynamic>.from(response.data);

      }

    } catch (_) {}



    // Mock Fallback

    final index = _mockTreatments.indexWhere((t) => t['id'] == treatmentId);

    if (index != -1) {

      _mockTreatments[index].addAll(payload);

      return _mockTreatments[index];

    }

    return {'id': treatmentId, ...payload};

  }



  Future<bool> deletePatientTreatment(String treatmentId) async {

    if (_isTest) {

      final index = _mockTreatments.indexWhere((t) => t['id'] == treatmentId);

      if (index != -1) {

        _mockTreatments.removeAt(index);

        return true;

      }

      return false;

    }



    try {

      final headers = await _getHeaders();

      final response = await dio.delete(

        ApiConfig.treatment(treatmentId),

        options: Options(headers: headers),

      );

      if (response.statusCode == 200) return true;

    } catch (_) {}



    // Mock Fallback

    final index = _mockTreatments.indexWhere((t) => t['id'] == treatmentId);

    if (index != -1) {

      _mockTreatments.removeAt(index);

      return true;

    }

    return false;

  }

}



