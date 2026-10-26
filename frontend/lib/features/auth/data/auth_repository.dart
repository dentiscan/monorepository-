import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';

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

    await _tokenStorage.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );

    return data;
  }

  Future<Map<String, dynamic>> getCurrentUser() async {
    final response = await _apiClient.dio.get(ApiConfig.me);
    return response.data as Map<String, dynamic>;
  }

  Future<void> logout() async {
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
}

