import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';

class PatientRegistrationRepository {
  final ApiClient _apiClient;
  final TokenStorage _tokenStorage;

  PatientRegistrationRepository({ApiClient? apiClient, TokenStorage? tokenStorage})
      : _apiClient = apiClient ?? ApiClient(),
        _tokenStorage = tokenStorage ?? TokenStorage();

  Future<Map<String, dynamic>> registerPatient({
    required String fullName,
    required String email,
    required String password,
    String? phone,
    String? clinicId,
    String? clinicName,
    required bool consentAccepted,
    String consentVersion = '1.0',
  }) async {
    final Map<String, dynamic> payload = {
      'full_name': fullName.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'phone': phone?.trim(),
      'consent_accepted': consentAccepted,
      'consent_version': consentVersion,
    };
    if (clinicId != null && clinicId.isNotEmpty) {
      payload['clinic_id'] = clinicId;
    }
    if (clinicName != null && clinicName.isNotEmpty) {
      payload['clinic_name'] = clinicName;
    }

    final response = await _apiClient.dio.post(
      ApiConfig.patientRegistration,
      data: payload,
    );

    final data = response.data as Map<String, dynamic>;
    final accessToken = data['access_token'] as String?;
    final refreshToken = data['refresh_token'] as String?;

    if (accessToken != null) {
      await _tokenStorage.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    }

    return data;
  }
}
