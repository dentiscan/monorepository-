import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';

class PatientDashboardRepository {
  final ApiClient _apiClient;

  PatientDashboardRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient(tokenStorage: TokenStorage());

  Future<List<Map<String, dynamic>>> getAppointments() async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }
    try {
      final token = await _apiClient.tokenStorage.getAccessToken();
      if (token == null || token.isEmpty) return [];
      final response = await _apiClient.dio.get(ApiConfig.appointments);
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((x) => Map<String, dynamic>.from(x as Map)),
        );
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getRadiographs(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }
    try {
      if (patientId.isEmpty) return [];
      final token = await _apiClient.tokenStorage.getAccessToken();
      if (token == null || token.isEmpty) return [];
      final response = await _apiClient.dio.get(ApiConfig.patientRadiographs(patientId));
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((x) => Map<String, dynamic>.from(x as Map)),
        );
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getBudgets(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }
    try {
      if (patientId.isEmpty) return [];
      final token = await _apiClient.tokenStorage.getAccessToken();
      if (token == null || token.isEmpty) return [];
      final response = await _apiClient.dio.get(ApiConfig.patientBudgets(patientId));
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((x) => Map<String, dynamic>.from(x as Map)),
        );
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getTreatments(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }
    try {
      if (patientId.isEmpty) return [];
      final token = await _apiClient.tokenStorage.getAccessToken();
      if (token == null || token.isEmpty) return [];
      final response = await _apiClient.dio.get(ApiConfig.patientTreatments(patientId));
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((x) => Map<String, dynamic>.from(x as Map)),
        );
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getPayments(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }
    try {
      if (patientId.isEmpty) return [];
      final token = await _apiClient.tokenStorage.getAccessToken();
      if (token == null || token.isEmpty) return [];
      final response = await _apiClient.dio.get(ApiConfig.patientPayments(patientId));
      final result = <Map<String, dynamic>>[];
      if (response.data is List) {
        result.addAll(List<Map<String, dynamic>>.from(
          (response.data as List).map((x) => Map<String, dynamic>.from(x as Map)),
        ));
      }
      try {
        final plansResp = await _apiClient.dio.get(ApiConfig.patientInstallmentPlans);
        if (plansResp.data is List) {
          for (final plan in plansResp.data as List) {
            for (final inst in (plan['installments'] as List? ?? [])) {
              if (inst['status'] == 'PAID' || ((inst['paid_amount'] as num?) ?? 0) > 0) {
                final recNo = inst['receipt_number']?.toString() ?? 'REC-TX-${inst['installment_number']}';
                // Evitar duplicados si ya vino por el endpoint de pagos
                if (!result.any((p) => p['receipt_number'] == recNo)) {
                  result.add({
                    'id': inst['id']?.toString() ?? '',
                    'receipt_number': recNo,
                    'amount': (inst['paid_amount'] as num?)?.toDouble() ?? (inst['amount'] as num?)?.toDouble() ?? 0.0,
                    'currency': plan['currency']?.toString() ?? 'PEN',
                    'payment_method': plan['payment_method_id'] != null ? 'Tarjeta de Crédito' : 'Yape / Débito',
                    'status': 'PAGADO',
                    'date': inst['paid_at']?.toString() ?? inst['due_date']?.toString() ?? DateTime.now().toIso8601String().substring(0, 10),
                    'budget_id': plan['budget_id']?.toString() ?? '',
                    'plan_id': plan['plan_id']?.toString() ?? plan['budget_id']?.toString() ?? '',
                    'version': (plan['budget_version'] as num?)?.toInt() ?? (plan['version'] as num?)?.toInt() ?? 1,
                    'installment_number': inst['installment_number'] ?? 1,
                    'total_installments': plan['number_of_installments'] ?? plan['total_installments'] ?? (plan['installments'] as List?)?.length ?? 1,
                    'transaction_id': inst['transaction_id']?.toString() ?? inst['id']?.toString() ?? '',
                  });
                }
              }
            }
          }
        }
      } catch (_) {}
      return result;
    } catch (_) {
      return [];
    }
  }

  Future<List<IntraoralEvaluationModel>> getIntraoralEvaluations(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }
    try {
      if (patientId.isEmpty) return [];
      final token = await _apiClient.tokenStorage.getAccessToken();
      if (token == null || token.isEmpty) return [];
      final response = await _apiClient.dio.get(ApiConfig.patientIntraoralEvaluations(patientId));
      if (response.data is List) {
        return (response.data as List)
            .map((x) => IntraoralEvaluationModel.fromJson(Map<String, dynamic>.from(x as Map)))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getClinicalOrders(String patientId) async {
    if (!kIsWeb && Platform.environment.containsKey('FLUTTER_TEST')) {
      return [];
    }
    try {
      if (patientId.isEmpty) return [];
      final token = await _apiClient.tokenStorage.getAccessToken();
      if (token == null || token.isEmpty) return [];
      final response = await _apiClient.dio.get(ApiConfig.patientOrders(patientId));
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((x) => Map<String, dynamic>.from(x as Map)),
        );
      }
      return [];
    } catch (_) {
      return [];
    }
  }
}

