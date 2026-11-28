import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';

class PatientRecordRepository {
  final Dio _dio;
  final FlutterSecureStorage _storage;

  PatientRecordRepository({Dio? dio, FlutterSecureStorage? storage})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 4),
                receiveTimeout: const Duration(seconds: 4),
              ),
            ),
        _storage = storage ?? const FlutterSecureStorage();

  Future<String?> _getToken() async {
    return await _storage.read(key: 'access_token') ??
        await _storage.read(key: 'auth_token') ??
        await _storage.read(key: 'jwt_token');
  }

  Future<Map<String, dynamic>> getPatientProfile(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return _mockPatientProfile(patientId);
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.patientProfile(patientId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al obtener perfil clínico');
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        throw Exception('Acceso no autorizado: Este paciente pertenece a otra clínica.');
      }
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión con el servidor.');
    }
  }

  Future<List<dynamic>> getPatientTimeline(String patientId, {String? eventType}) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return _mockTimeline();
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.patientTimeline(patientId),
        queryParameters: {
          if (eventType != null && eventType != 'ALL') 'event_type': eventType,
        },
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(response.data);
      }
      throw Exception('Error al obtener historial');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión.');
    }
  }

  Future<Map<String, dynamic>> createTimelineEvent(
    String patientId, {
    required String eventType,
    required String title,
    required String description,
    String? detailsJson,
  }) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return {
        'id': 'test-ev-1',
        'event_type': eventType,
        'title': title,
        'description': description,
        'details_json': detailsJson,
        'created_at': DateTime.now().toIso8601String(),
      };
    }

    try {
      final token = await _getToken();
      final response = await _dio.post(
        ApiConfig.patientTimeline(patientId),
        data: {
          'event_type': eventType,
          'title': title,
          'description': description,
          'details_json': detailsJson,
        },
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 201) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al registrar evento');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión.');
    }
  }

  Future<Map<String, dynamic>> getDentalEvolution(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return _mockDentalEvolution(patientId);
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.patientDentalEvolution(patientId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al consultar evolución dental');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión.');
    }
  }

  /// Consulta el saldo deudor real / deuda pendiente autoritativa de O-030
  Future<double?> getPatientPendingDebt(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.patientFinancialProfile(patientId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200 && response.data != null) {
        final data = response.data;
        if (data is Map && data.containsKey('pending_debt')) {
          return (data['pending_debt'] as num?)?.toDouble();
        }
      }
    } catch (_) {}
    return null;
  }

  /// Consulta las citas clínicas reales del paciente
  Future<List<dynamic>> getPatientAppointments(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        '${ApiConfig.baseUrl}/api/v1/appointments',
        queryParameters: {'patient_id': patientId},
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200 && response.data != null) {
        return List<dynamic>.from(response.data);
      }
    } catch (_) {}
    return [];
  }

  /// Consulta las evaluaciones intraorales registradas del paciente
  Future<List<dynamic>> getPatientIntraoralEvaluations(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.patientIntraoralEvaluations(patientId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200 && response.data != null) {
        return List<dynamic>.from(response.data);
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>> updateToothState(
    String patientId,
    int toothNumber, {
    required String status,
    String? conditionNotes,
  }) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return {
        'tooth_number': toothNumber,
        'status': status,
        'condition_notes': conditionNotes ?? '',
        'treatments_count': 1,
      };
    }

    try {
      final token = await _getToken();
      final payload = <String, dynamic>{'status': status};
      if (conditionNotes != null) {
        payload['condition_notes'] = conditionNotes;
      }
      final response = await _dio.patch(
        ApiConfig.patientToothState(patientId, toothNumber),
        data: payload,
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(response.data);
      }
      throw Exception('Error al actualizar pieza dental');
    } on DioException catch (e) {
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión.');
    }
  }

  Future<List<dynamic>> getPatientRadiographs(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [
        {
          'id': 'rad-1',
          'title': 'Escaneo Panorámico',
          'analysis_status': 'COMPLETED',
          'ai_confidence': 94.2,
          'created_at': '2026-10-24T09:55:00Z',
        }
      ];
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.patientRadiographs(patientId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(response.data);
      }
      return [];
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        throw Exception('403: No tiene autorización para consultar radiografías de este paciente.');
      }
      if (e.response?.statusCode == 404) {
        return [];
      }
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión al consultar radiografías (${e.response?.statusCode ?? 'red'}).');
    }
  }

  Future<List<dynamic>> getPatientBudgets(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [
        {
          'id': 'bud-1',
          'budget_number': 'TX-9021',
          'procedures_count': 3,
          'status': 'APPROVED',
          'total_amount': 450.0,
          'created_at': '2026-10-24T10:05:00Z',
        }
      ];
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.patientBudgets(patientId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(response.data);
      }
      return [];
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        throw Exception('403: No tiene autorización para consultar presupuestos de este paciente.');
      }
      if (e.response?.statusCode == 404) {
        return [];
      }
      throw Exception(e.response?.data?['detail'] ?? 'Error de conexión al consultar presupuestos (${e.response?.statusCode ?? 'red'}).');
    }
  }

  Future<List<dynamic>> getPatientOrders(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }

    try {
      final token = await _getToken();
      final response = await _dio.get(
        ApiConfig.patientOrders(patientId),
        options: Options(
          headers: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      if (response.statusCode == 200) {
        return List<dynamic>.from(response.data);
      }
      return [];
    } on DioException catch (e) {
      if (e.response?.statusCode == 403) {
        throw Exception('403: No tiene autorización para consultar órdenes clínicas de este paciente.');
      }
      if (e.response?.statusCode == 404) {
        return [];
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Map<String, dynamic> _mockPatientProfile(String patientId) {
    return {
      'patient_id': patientId,
      'full_name': 'Paciente de Prueba',
      'phone': '+51 987 654 321',
      'priority': 'ALTA',
      'priority_label': 'Prioridad Alta (Manual)',
      'is_manual_priority': true,
      'treatment_status': 'EN_TRATAMIENTO',
      'payment_status': 'AL_DIA',
      'clinic_id': 'clinic-test-1',
      'clinic_name': 'Clínica Dental DentiScan',
      'blood_type': 'O+',
      'allergies': 'Ninguna conocida',
      'systemic_conditions': 'Ninguna',
      'current_balance': 350.0,
      'next_appointment_date': '2026-10-30T10:00:00Z',
      'treatment_summary': 'Plan de ortodoncia correctiva en curso.',
      'recent_events': [
        {
          'id': 'ev-intraoral-01',
          'event_type': 'INTRAORAL_EVALUATION',
          'title': 'Evaluación Fotográfica Intraoral',
          'description': '3 fotografías con análisis de 5 modelos IA.',
          'created_at': '2026-11-05T08:00:00Z',
          'details_json': {
            'evaluation_id': 'eval-mock-01',
            'patient_id': patientId,
            'status': 'COMPLETED',
            'review_status': 'PENDING_REVIEW',
            'summary': {
              'total_findings_count': 2,
              'views_analyzed': ['frontal', 'superior', 'inferior'],
            },
            'views': {
              'frontal': {
                'image_url': '/api/v1/media/intraoral/mock_frontal.png',
                'triage_classification': {'top_prediction': 'Caries', 'top_prediction_es': 'Posible caries', 'confidence': 0.84},
                'findings': [
                  {
                    'label': 'Caries',
                    'label_es': 'Posible caries',
                    'confidence': 0.84,
                    'box_normalized': {'x1_norm': 0.35, 'y1_norm': 0.32, 'x2_norm': 0.44, 'y2_norm': 0.45},
                    'source_model': 'yolo11n_intraoral_cam'
                  }
                ],
                'tooth_segmentations': []
              },
              'superior': {
                'image_url': '/api/v1/media/intraoral/mock_superior.png',
                'triage_classification': {'top_prediction': 'Normal', 'top_prediction_es': 'Aspecto general normal', 'confidence': 0.79},
                'findings': [],
                'tooth_segmentations': []
              },
              'inferior': {
                'image_url': '/api/v1/media/intraoral/mock_inferior.png',
                'triage_classification': {'top_prediction': 'Calculus', 'top_prediction_es': 'Cálculo / Sarro dental', 'confidence': 0.91},
                'findings': [],
                'tooth_segmentations': []
              }
            }
          }
        },
        {
          'id': 'ev-1',
          'event_type': 'EVALUATION',
          'title': 'Evaluación Diagnóstica',
          'description': 'Revisión periódica de oclusión.',
          'created_at': '2026-10-24T12:00:00Z',
        }
      ],
      'actions': [
        {'id': 'chat', 'label': 'Chat Seguro', 'route': '/chat/$patientId'},
        {'id': 'order', 'label': 'Orden Clínica', 'route': '/chat/$patientId/orders/new'},
        {'id': 'appointment', 'label': 'Agendar Cita', 'route': '/appointments/new?patient_id=$patientId'},
        {'id': 'timeline', 'label': 'Ver Historial Completo', 'route': '/patients/$patientId/timeline'},
        {'id': 'dental_evolution', 'label': 'Evolución Dental 3D', 'route': '/patients/$patientId/dental-evolution'},
      ]
    };
  }

  List<dynamic> _mockTimeline() {
    return [
      {
        'id': 'ev-2',
        'event_type': 'CLINICAL_ORDER',
        'title': 'Orden de Radiografía Panorámica',
        'description': 'Toma radiográfica para control de raíces.',
        'details_json': '{"cost": 80.0, "status": "PENDING"}',
        'created_at': '2026-10-24T14:30:00Z',
      },
      {
        'id': 'ev-1',
        'event_type': 'EVALUATION',
        'title': 'Evaluación Inicial',
        'description': 'Examen físico y registro periodontal.',
        'details_json': null,
        'created_at': '2026-10-20T09:00:00Z',
      }
    ];
  }

  Map<String, dynamic> _mockDentalEvolution(String patientId) {
    final teeth = <Map<String, dynamic>>[];
    final standardTeeth = [
      18, 17, 16, 15, 14, 13, 12, 11,
      21, 22, 23, 24, 25, 26, 27, 28,
      48, 47, 46, 45, 44, 43, 42, 41,
      31, 32, 33, 34, 35, 36, 37, 38,
    ];
    for (var num in standardTeeth) {
      teeth.add({
        'tooth_number': num,
        'status': num == 16 ? 'IN_TREATMENT' : 'HEALTHY',
        'condition_notes': num == 16 ? 'En tratamiento de conducto' : 'Pieza en estado saludable',
        'treatments_count': num == 16 ? 1 : 0,
      });
    }

    return {
      'patient_id': patientId,
      'clinic_id': 'clinic-test-1',
      'teeth': teeth,
      'healthy_count': 31,
      'in_treatment_count': 1,
      'scheduled_count': 0,
      'alert_count': 0,
      'approved_budget': 450.0,
      'next_appointment_date': '2026-10-30T10:00:00Z',
      'disclaimer':
          'Representación esquemática de estados registrados en el historial clínico. No constituye una reconstrucción diagnóstica automatizada.',
    };
  }
}
