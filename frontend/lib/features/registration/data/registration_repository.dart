import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/features/registration/domain/registration_state.dart';

class RegistrationRepository {
  final ApiClient _apiClient;

  RegistrationRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  Future<Map<String, dynamic>> registerDentist(RegistrationState state) async {
    // Parse first name and last name prioritizing individual fields
    final String firstName;
    final String lastName;
    if (state.firstName.trim().isNotEmpty && state.lastName.trim().isNotEmpty) {
      firstName = state.firstName.trim();
      lastName = state.lastName.trim();
    } else {
      final nameParts = state.fullName.trim().split(RegExp(r'\s+'));
      firstName = nameParts.isNotEmpty ? nameParts.first : '';
      lastName = nameParts.length > 1
          ? nameParts.sublist(1).join(' ')
          : (nameParts.isNotEmpty ? nameParts.first : '');
    }

    final schedulesPayload = jsonEncode(
      state.schedules.map((s) => s.toJson()).toList(),
    );

    final specialSchedulesPayload = jsonEncode(
      state.specialSchedules.map((s) => s.toJson()).toList(),
    );

    final formMap = <String, dynamic>{
      'email': state.email.trim(),
      'password': state.password,
      'first_name': firstName,
      'last_name': lastName,
      'cop_number': state.copNumber.trim(),
      'phone': state.phone?.trim() ?? '',
      'clinic_name': state.clinicName.trim(),
      'clinic_address': state.clinicAddress.trim(),
      'clinic_city': state.clinicCity,
      'clinic_district': state.clinicDistrict,
      'clinic_reference': state.clinicReference ?? '',
      'clinic_latitude': state.clinicLatitude,
      'clinic_longitude': state.clinicLongitude,
      'schedules_json': schedulesPayload,
      'special_schedules_json': specialSchedulesPayload,
      'consent_accepted': state.consentAccepted,
      'consent_version': '1.0',
    };

    // Attach credential document if present
    if (state.credentialFileBytes != null && state.credentialFileName != null) {
      formMap['credential_file'] = MultipartFile.fromBytes(
        state.credentialFileBytes!,
        filename: state.credentialFileName!,
      );
    } else if (state.credentialFilePath != null && state.credentialFileName != null) {
      formMap['credential_file'] = await MultipartFile.fromFile(
        state.credentialFilePath!,
        filename: state.credentialFileName!,
      );
    }

    final formData = FormData.fromMap(formMap);

    final response = await _apiClient.dio.post(
      ApiConfig.dentistRegistration,
      data: formData,
      options: Options(
        headers: {
          'Idempotency-Key': state.idempotencyKey,
        },
      ),
    );

    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getSagaStatus(String idempotencyKey) async {
    final response = await _apiClient.dio.get(
      ApiConfig.registrationStatus(idempotencyKey),
    );
    return response.data as Map<String, dynamic>;
  }
}
