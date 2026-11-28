import 'dart:io' show Platform;
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';

class RadiographPreviewException implements Exception {
  final String message;
  final int? statusCode;

  RadiographPreviewException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class RadiographRepository {
  final Dio _dio;
  final FlutterSecureStorage _storage;
  final bool? overrideTest;
  final String? explicitToken;

  RadiographRepository({
    Dio? dio,
    FlutterSecureStorage? storage,
    this.overrideTest,
    this.explicitToken,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 65),
              ),
            ),
        _storage = storage ?? const FlutterSecureStorage();

  bool get _isMock => overrideTest ?? (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'));

  Future<String?> _getToken() async {
    if (explicitToken != null && explicitToken!.isNotEmpty) {
      return explicitToken;
    }
    return await _storage.read(key: 'access_token') ??
        await _storage.read(key: 'auth_token') ??
        await _storage.read(key: 'jwt_token');
  }

  Future<List<dynamic>> getPatientRadiographs(String patientId, {int? year}) async {
    if (_isMock) {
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

  Future<Map<String, dynamic>> getRadiographPreview({
    required String filename,
    required List<int> fileBytes,
  }) async {
    if (_isMock) {
      final isDcm = filename.toLowerCase().endsWith('.dcm') || filename.toLowerCase().endsWith('.dicom') || filename.toLowerCase().endsWith('.ima');
      return {
        'status': 'success',
        'detected_format': isDcm ? 'DICOM' : 'JPEG',
        'filename': filename,
        'size_bytes': fileBytes.length,
        'dimensions': [640, 640],
        'dicom_modality': isDcm ? 'PX' : null,
        'preview_data_url': null,
      };
    }

    try {
      final token = await _getToken();
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(fileBytes, filename: filename),
      });

      final response = await _dio.post(
        ApiConfig.radiographPreview,
        data: formData,
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al obtener previsualización.');
    } on DioException catch (e) {
      final detail = e.response?.data?['detail'] ?? 'Error al procesar archivo para previsualización.';
      final statusCode = e.response?.statusCode;
      throw RadiographPreviewException(detail, statusCode: statusCode);
    }
  }

  Future<Map<String, dynamic>> uploadRadiograph({
    required String patientId,
    required String filename,
    required List<int> fileBytes,
    String? notes,
  }) async {
    if (_isMock) {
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
    if (_isMock) {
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

  Future<Map<String, dynamic>> analyzeRadiograph(String radiographId) async {
    return _postAnalyzeRadiograph(radiographId);
  }

  Future<bool> checkCloudResearch5iaAuthorized() async {
    if (!ApiConfig.cloudResearch5iaOptInEnabled) return false;
    try {
      final token = await _getToken();
      if (token == null || token.isEmpty) return false;
      final response = await _dio.get(
        ApiConfig.research5iaCapability,
        options: Options(
          headers: {'Authorization': 'Bearer $token'},
        ),
      );
      if (response.statusCode == 200 && response.data is Map) {
        return response.data['authorized'] == true &&
            response.data['cloud_research_5ia'] == true;
      }
    } catch (_) {}
    return false;
  }

  Future<Map<String, dynamic>> analyzeRadiographCloudResearch5ia(
    String radiographId,
  ) async {
    if (!ApiConfig.cloudResearch5iaOptInEnabled) {
      throw Exception(
        'Perfil cloud de investigación 5-IA no habilitado en esta compilación.',
      );
    }
    final allowed = await checkCloudResearch5iaAuthorized();
    if (!allowed) {
      return _postAnalyzeRadiograph(radiographId);
    }
    return _postAnalyzeRadiograph(radiographId, experimental5iaMode: true);
  }

  Future<Map<String, dynamic>> analyzeRadiographExperimentalQa(
    String radiographId,
  ) async {
    if (!ApiConfig.experimental5iaQaEnabled) {
      throw Exception(
        'Modalidad experimental 5-IA desactivada o prohibida fuera de QA.',
      );
    }
    return _postAnalyzeRadiograph(radiographId, experimental5iaMode: true);
  }

  Future<Map<String, dynamic>> _postAnalyzeRadiograph(
    String radiographId, {
    bool experimental5iaMode = false,
  }) async {
    try {
      final token = await _getToken();
      final response = await _dio.post(
        ApiConfig.radiographAnalyze(radiographId),
        queryParameters: experimental5iaMode
            ? const {'experimental_5ia_mode': true}
            : null,
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al analizar radiografía.');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error al comunicarse con el motor de IA.');
    }
  }

  Future<Map<String, dynamic>> analyzeRadiographAsync(
    String radiographId, {
    bool forceNewRun = false,
    String? idempotencyKey,
  }) async {
    return _postAnalyzeRadiographAsync(
      radiographId,
      forceNewRun: forceNewRun,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<Map<String, dynamic>> analyzeRadiographAsyncExperimentalQa(
    String radiographId, {
    bool forceNewRun = false,
    String? idempotencyKey,
  }) async {
    if (!ApiConfig.experimental5iaQaEnabled) {
      throw Exception(
        'Modalidad experimental 5-IA desactivada o prohibida fuera de QA.',
      );
    }
    return _postAnalyzeRadiographAsync(
      radiographId,
      forceNewRun: forceNewRun,
      idempotencyKey: idempotencyKey,
      experimental5iaMode: true,
    );
  }

  Future<Map<String, dynamic>> _postAnalyzeRadiographAsync(
    String radiographId, {
    bool forceNewRun = false,
    String? idempotencyKey,
    bool experimental5iaMode = false,
  }) async {
    try {
      final token = await _getToken();
      final qp = <String, dynamic>{};
      if (forceNewRun) qp['force_new_run'] = true;
      if (idempotencyKey != null) qp['idempotency_key'] = idempotencyKey;
      if (experimental5iaMode) qp['experimental_5ia_mode'] = true;
      final response = await _dio.post(
        ApiConfig.radiographAnalyzeAsync(radiographId),
        queryParameters: qp.isEmpty ? null : qp,
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200 || response.statusCode == 202) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al iniciar análisis asíncrono.');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error al iniciar análisis en segundo plano.');
    }
  }

  Future<Map<String, dynamic>> getRadiographJobStatus(String radiographId) async {
    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.radiographJobStatus(radiographId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al consultar estado de procesamiento.');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión.');
    }
  }

  Future<Map<String, dynamic>> getRadiographAnalysis(
    String radiographId, {
    String? analysisRunId,
  }) async {
    if (_isMock) {
      return {
        'analysis_id': radiographId,
        'image_url': '/api/v1/media/radiographs/anon_rad_2026_01.png',
        'teeth': [
          {'fdi': 22, 'label': '22', 'confidence': 0.95, 'box_2d': [450, 800, 600, 890]},
          {'fdi': 21, 'label': '21', 'confidence': 0.92, 'box_2d': [450, 700, 600, 790]},
          {'fdi': 36, 'label': '36', 'confidence': 0.90, 'box_2d': [650, 400, 800, 520]},
        ],
        'caries_suspicions': [
          {'caries_id': 'c-22', 'associated_fdi': 22, 'confidence': 0.88},
        ],
      };
    }
    try {
      final token = await _getToken();
      final qp = <String, dynamic>{};
      if (analysisRunId != null) qp['analysis_run_id'] = analysisRunId;
      final response = await _dio.get(
        ApiConfig.radiographAnalysis(radiographId),
        queryParameters: qp.isEmpty ? null : qp,
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al consultar análisis.');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión.');
    }
  }

  Future<Map<String, dynamic>?> getRadiographById(String radiographId) async {
    if (_isMock) {
      return {
        'id': radiographId,
        'image_url': '/api/v1/media/radiographs/anon_rad_2026_01.png',
      };
    }
    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.radiographDetail(radiographId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200 && response.data != null) {
        return Map<String, dynamic>.from(response.data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> getAnonymizationRecord(String radiographId) async {
    if (_isMock) {
      return {
        'radiograph_id': radiographId,
        'is_anonymized': true,
        'anonymization_status': 'COMPLETED',
        'anonymized_filename': 'anon_rad_test.png',
        'original_filename': 'panoramica_clinica.jpg',
        'file_format': 'JPEG',
        'file_size_bytes': 3400000,
        'image_url': '/api/v1/media/radiographs/anon_rad_test.png',
        'ai_status': 'NO_AI_ANALYSIS',
        'procedure_version': 'v1.2.0-PHI-REMOVAL-PILLOW-PYDICOM',
        'stripped_metadata': [
          'PatientName (0010,0010)',
          'PatientID (0010,0020)',
          'PatientBirthDate (0010,0030)',
          'PatientSex (0010,0040)',
          'InstitutionName (0008,0080)',
          'ReferringPhysicianName (0008,0090)',
          'StudyDate (0008,0020)',
          'EXIF GPS / Device Metadata'
        ],
        'hash_algorithm': 'SHA-256',
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        '${ApiConfig.baseUrl}/api/v1/radiographs/$radiographId/anonymization-record',
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al consultar registro de anonimización.');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error al obtener registro de anonimización.');
    }
  }

  Future<Map<String, dynamic>> reviewRadiographFindings(
    String radiographId,
    Map<String, dynamic> reviewPayload,
  ) async {
    try {
      final token = await _getToken();
      final response = await _dio.post(
        ApiConfig.radiographReview(radiographId),
        data: reviewPayload,
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al guardar validación odontológica.');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión.');
    }
  }

  Future<Map<String, dynamic>?> getRadiographReview(String radiographId) async {
    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.radiographReview(radiographId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> getRadiographImageBytes(String imageUrlOrId) async {
    if (_isMock) {
      // 1x1 PNG transparente de prueba para entorno offline / pruebas de widgets
      return Uint8List.fromList([
        137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
        0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137,
        0, 0, 0, 10, 73, 68, 65, 84, 120, 156, 99, 0, 1, 0, 0, 5,
        0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
      ]);
    }

    try {
      String targetUrl = imageUrlOrId.trim();
      if (targetUrl.isEmpty) return null;

      // Si es un identificador UUID sin prefijo de ruta, consultar metadatos
      if (!targetUrl.startsWith('http') && !targetUrl.startsWith('/') && !targetUrl.contains('.')) {
        final detail = await getRadiographById(targetUrl);
        final rawUrl = detail?['image_url']?.toString();
        if (rawUrl != null && rawUrl.isNotEmpty) {
          targetUrl = rawUrl;
        } else {
          return null;
        }
      }

      final fullUrl = ApiConfig.fullMediaUrl(targetUrl);
      final token = await _getToken();

      final response = await _dio.get<List<int>>(
        fullUrl,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );

      if (response.statusCode == 200 && response.data != null) {
        return Uint8List.fromList(response.data!);
      }
      return null;
    } catch (_) {
      return null;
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
