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
    String? firstName,
    String? lastName,
    required String email,
    required String password,
    String? phone,
    String? clinicId,
    String? clinicName,
    String? invitationCode,
    required bool consentAccepted,
    String consentVersion = '1.0',
  }) async {
    final Map<String, dynamic> payload = {
      'full_name': fullName.trim(),
      if (firstName != null) 'first_name': firstName.trim(),
      if (lastName != null) 'last_name': lastName.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'phone': phone?.trim(),
      'consent_accepted': consentAccepted,
      'consent_version': consentVersion,
    };
    if (invitationCode != null && invitationCode.isNotEmpty) {
      payload['invitation_code'] = invitationCode.trim();
    }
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
      await _tokenStorage.savePatientDetailsLocal(
        firstName: firstName?.trim(),
        lastName: lastName?.trim(),
        phone: phone?.trim(),
      );
    }

    return data;
  }

  Future<Map<String, dynamic>> validateInvitationCode(String code) async {
    final response = await _apiClient.dio.get(
      ApiConfig.validateInvitation(code.trim().toUpperCase()),
    );
    return Map<String, dynamic>.from(response.data as Map);
  }
}
