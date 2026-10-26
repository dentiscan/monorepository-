import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';

class PatientsRepository {
  final ApiClient _apiClient;

  PatientsRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient(tokenStorage: TokenStorage());

  Future<List<Map<String, dynamic>>> getPatientsDirectory({String? search}) async {
    final queryParams = <String, dynamic>{};
    if (search != null && search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
    }

    final response = await _apiClient.dio.get(
      ApiConfig.patientDirectory,
      queryParameters: queryParams,
    );

    final list = response.data as List;
    return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<Map<String, dynamic>> getSharedInvitation() async {
    final response = await _apiClient.dio.get(ApiConfig.sharedInvitation);
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<Map<String, dynamic>> createIndividualInvitation({String? patientName}) async {
    final response = await _apiClient.dio.post(
      ApiConfig.individualInvitation,
      data: {
        'patient_name': patientName?.trim().isNotEmpty == true ? patientName!.trim() : null,
      },
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<List<Map<String, dynamic>>> getInvitationsHistory() async {
    final response = await _apiClient.dio.get(ApiConfig.clinicInvitations);
    final list = response.data as List;
    return list.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<Map<String, dynamic>> redeemInvitation(String code, {String? patientId}) async {
    final response = await _apiClient.dio.post(
      ApiConfig.redeemInvitation,
      data: {
        'code': code.trim().toUpperCase(),
        'patient_id': patientId,
      },
    );
    return Map<String, dynamic>.from(response.data as Map);
  }
}
