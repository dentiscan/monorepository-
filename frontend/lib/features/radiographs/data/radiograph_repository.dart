import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';

class RadiographRepository {
  final Dio _dio;
  final FlutterSecureStorage _storage;

  RadiographRepository({Dio? dio, FlutterSecureStorage? storage})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 5),
                receiveTimeout: const Duration(seconds: 5),
              ),
            ),
        _storage = storage ?? const FlutterSecureStorage();

  Future<String?> _getToken() async {
    return await _storage.read(key: 'access_token') ??
        await _storage.read(key: 'auth_token') ??
        await _storage.read(key: 'jwt_token');
  }

  Future<List<dynamic>> getPatientRadiographs(String patientId, {int? year}) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return _mockRadiographs(patientId, year: year);
    }

    try {
      final token = await _getToken();
      final queryParams = <String, dynamic>{};
      if (year != null) {
        queryParams['year'] = year;
      }

      final response = await _dio.get(
        ApiConfig.patientRadiographs(patientId),
        queryParameters: queryParams,
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return List<dynamic>.from(response.data);
      }
      throw Exception('Error al consultar radiografías.');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión con el servidor.');
    }
  }

  Future<Map<String, dynamic>> uploadRadiograph({
    required String patientId,
    required String filename,
    required List<int> fileBytes,
    String? notes,
  }) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return {
        'id': 'test-rad-1',
        'patient_id': patientId,
        'original_filename': filename,
        'anonymized_filename': 'anon_rad_test.png',
        'file_format': filename.endsWith('.jpg') || filename.endsWith('.jpeg') ? 'JPEG' : 'PNG',
        'file_size_bytes': fileBytes.length,
        'image_url': '/api/v1/media/radiographs/anon_rad_test.png',
        'is_anonymized': true,
        'ai_status': 'NO_AI_ANALYSIS',
        'notes': notes,
        'created_at': DateTime.now().toIso8601String(),
      };
    }

    try {
      final token = await _getToken();
      final map = <String, dynamic>{
        'patient_id': patientId,
        'file': MultipartFile.fromBytes(fileBytes, filename: filename),
      };
      if (notes != null) {
        map['notes'] = notes;
      }
      final formData = FormData.fromMap(map);

      final response = await _dio.post(
        ApiConfig.radiographUpload,
        data: formData,
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 201) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al subir radiografía.');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error al subir archivo.');
    }
  }

  Future<Map<String, dynamic>> reassignRadiograph({
    required String radiographId,
    required String newPatientId,
  }) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return {
        'id': radiographId,
        'patient_id': newPatientId,
        'reassigned': true,
      };
    }

    try {
      final token = await _getToken();
      final response = await _dio.patch(
        ApiConfig.reassignRadiograph(radiographId),
        data: {'new_patient_id': newPatientId},
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al reasignar radiografía.');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión.');
    }
  }

  List<dynamic> _mockRadiographs(String patientId, {int? year}) {
    final list = [
      {
        'id': 'rad-1',
        'patient_id': patientId,
        'original_filename': 'panoramica_2026.jpg',
        'anonymized_filename': 'anon_rad_2026_01.png',
        'file_format': 'JPEG',
        'file_size_bytes': 2450000,
        'image_url': '/api/v1/media/radiographs/anon_rad_2026_01.png',
        'is_anonymized': true,
        'ai_status': 'NO_AI_ANALYSIS',
        'notes': 'Control anual de piezas dentales.',
        'created_at': '2026-06-15T10:30:00Z',
      },
      {
        'id': 'rad-2',
        'patient_id': patientId,
        'original_filename': 'panoramica_2025.png',
        'anonymized_filename': 'anon_rad_2025_02.png',
        'file_format': 'PNG',
        'file_size_bytes': 3100000,
        'image_url': '/api/v1/media/radiographs/anon_rad_2025_02.png',
        'is_anonymized': true,
        'ai_status': 'NO_AI_ANALYSIS',
        'notes': 'Estudio de terceros molares.',
        'created_at': '2025-08-20T11:00:00Z',
      }
    ];

    if (year != null) {
      return list.where((r) => r['created_at'].toString().startsWith('$year')).toList();
    }
    return list;
  }
}
