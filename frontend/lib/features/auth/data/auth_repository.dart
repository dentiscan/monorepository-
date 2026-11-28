import 'package:dio/dio.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/core/services/notification_service.dart';

class AuthRepository {
  final ApiClient _apiClient;
  final TokenStorage _tokenStorage;

  AuthRepository({ApiClient? apiClient, TokenStorage? tokenStorage})
      : _apiClient = apiClient ?? ApiClient(),
        _tokenStorage = tokenStorage ?? TokenStorage();

  Future<Map<String, dynamic>> login(String email, String password) async {
    final response = await _apiClient.dio.post(
      ApiConfig.login,
      data: {
        'email': email.trim().toLowerCase(),
        'password': password,
      },
    );

    final data = response.data as Map<String, dynamic>;
    final accessToken = data['access_token'] as String;
    final refreshToken = data['refresh_token'] as String?;
    final user = data['user'] as Map<String, dynamic>?;
    final role = user?['role']?.toString().toUpperCase() ?? data['role']?.toString().toUpperCase();
    final userId = user?['id']?.toString() ?? data['user_id']?.toString();

    await _tokenStorage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
    if (userId != null && userId.isNotEmpty) {
      await _tokenStorage.saveUserId(userId);
    }
    if (role != null) {
      await _tokenStorage.saveUserRole(role);
    }
    final patientId = (user?['patient_profile'] as Map?)?['id']?.toString() ??
        (data['patient'] as Map?)?['id']?.toString();
    if (patientId != null && patientId.isNotEmpty) {
      await _tokenStorage.savePatientId(patientId);
    }

    return data;
  }

  Future<Map<String, dynamic>> getCurrentUser() async {
    final response = await _apiClient.dio.get(ApiConfig.me);
    return response.data as Map<String, dynamic>;
  }

  Future<void> logout() async {
    try {
      await NotificationService().unregisterDeviceFromBackend(dio: _apiClient.dio);
      NotificationService().stopNotificationListener();
    } catch (_) {}
    await _tokenStorage.clearTokens();
  }

  Future<Map<String, dynamic>> requestPasswordResetOtp(String email) async {
    final response = await _apiClient.dio.post(
      ApiConfig.forgotPassword,
      data: {'email': email.trim().toLowerCase()},
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> verifyPasswordResetOtp({
    required String email,
    required String otp,
  }) async {
    final response = await _apiClient.dio.post(
      ApiConfig.verifyOtp,
      data: {
        'email': email.trim().toLowerCase(),
        'otp': otp.trim(),
      },
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> resetPassword({
    required String email,
    required String resetToken,
    required String newPassword,
  }) async {
    final response = await _apiClient.dio.post(
      ApiConfig.resetPassword,
      data: {
        'email': email.trim().toLowerCase(),
        'reset_token': resetToken,
        'new_password': newPassword,
      },
    );
    return response.data as Map<String, dynamic>;
  }

  Future<bool> refreshTokenIfPossible() async {
    final rt = await _tokenStorage.getRefreshToken();
    if (rt == null || rt.isEmpty) return false;
    try {
      final res = await Dio(
        BaseOptions(
          baseUrl: ApiConfig.baseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 10),
          headers: {'Accept': 'application/json'},
        ),
      ).post(
        ApiConfig.refreshToken,
        data: {'refresh_token': rt},
      );
      if (res.statusCode == 200 && res.data is Map) {
        final newAccess = res.data['access_token']?.toString();
        final newRefresh = res.data['refresh_token']?.toString() ?? rt;
        if (newAccess != null && newAccess.isNotEmpty) {
          await _tokenStorage.saveTokens(
            accessToken: newAccess,
            refreshToken: newRefresh,
          );
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  Future<Map<String, dynamic>> updatePatientProfile({
    String? firstName,
    String? lastName,
    String? phone,
  }) async {
    final payload = <String, dynamic>{};
    if (firstName != null) payload['first_name'] = firstName;
    if (lastName != null) payload['last_name'] = lastName;
    if (phone != null) payload['phone'] = phone;

    try {
      final response = await _apiClient.dio.put(
        ApiConfig.patientMyProfile,
        data: payload,
      );
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        final refreshed = await refreshTokenIfPossible();
        if (refreshed) {
          final retryResponse = await _apiClient.dio.put(
            ApiConfig.patientMyProfile,
            data: payload,
          );
          return retryResponse.data as Map<String, dynamic>;
        }
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> uploadPatientProfilePhoto(String filePath) async {
    final fileName = filePath.split(RegExp(r'[/\\]')).last;
    Future<FormData> makeFormData() async => FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath, filename: fileName),
    });

    try {
      final response = await _apiClient.dio.post(
        ApiConfig.patientMyProfilePhoto,
        data: await makeFormData(),
      );
      return response.data as Map<String, dynamic>;
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        final refreshed = await refreshTokenIfPossible();
        if (refreshed) {
          final retryResponse = await _apiClient.dio.post(
            ApiConfig.patientMyProfilePhoto,
            data: await makeFormData(),
          );
          return retryResponse.data as Map<String, dynamic>;
        }
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final response = await _apiClient.dio.post(
      ApiConfig.patientChangePassword,
      data: {
        'old_password': oldPassword,
        'new_password': newPassword,
      },
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> updatePreferences({
    String? themeMode,
    bool? pushNotifications,
    bool? appointmentReminders,
  }) async {
    final payload = <String, dynamic>{};
    if (themeMode != null) payload['theme_mode'] = themeMode;
    if (pushNotifications != null) payload['push_notifications_enabled'] = pushNotifications;
    if (appointmentReminders != null) payload['appointment_reminders_enabled'] = appointmentReminders;

    final response = await _apiClient.dio.put(
      ApiConfig.userPreferences,
      data: payload,
    );
    return response.data as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> resetPreferences() async {
    final response = await _apiClient.dio.post(
      ApiConfig.userPreferencesReset,
    );
    return response.data as Map<String, dynamic>;
  }
}

