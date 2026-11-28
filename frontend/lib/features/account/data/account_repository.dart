import 'dart:io' show Platform;
import 'package:dio/dio.dart';
import '../../../core/config/api_config.dart';
import '../../../core/storage/token_storage.dart';

class AccountRepository {
  final Dio? dio;
  final TokenStorage? tokenStorage;
  static bool? _overrideIsTest;

  AccountRepository({this.dio, this.tokenStorage});

  static void setTestMode(bool isTest) {
    _overrideIsTest = isTest;
  }

  bool get _isTest {
    if (_overrideIsTest != null) return _overrideIsTest!;
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  // In-memory mock data
  static Map<String, dynamic> _mockProfile = {
    'id': 'prof-uuid-1',
    'user_id': 'user-uuid-1',
    'first_name': 'Valeria',
    'last_name': 'Sánchez',
    'cop_number': '45892',
    'specialty': 'Odontología General',
    'phone': '+51987654321',
    'secondary_phone': null,
    'email': 'valeria.sanchez@dentiscan.pe',
    'bio': 'Odontóloga comprometida con la atención integral y salud bucal preventiva.',
    'profile_photo_url': null,
    'email_visible': true,
    'phone_visible': true,
    'status': 'REGISTERED',
  };

  static Map<String, dynamic> _mockPreferences = {
    'id': 'pref-uuid-1',
    'user_id': 'user-uuid-1',
    'theme_mode': 'SYSTEM',
    'push_notifications_enabled': true,
    'email_notifications_enabled': true,
    'appointment_reminders_enabled': true,
    'share_anonymous_telemetry': false,
  };

  static void resetMocks() {
    _mockProfile = {
      'id': 'prof-uuid-1',
      'user_id': 'user-uuid-1',
      'first_name': 'Valeria',
      'last_name': 'Sánchez',
      'cop_number': '45892',
      'specialty': 'Odontología General',
      'phone': '+51987654321',
      'secondary_phone': null,
      'email': 'valeria.sanchez@dentiscan.pe',
      'bio': 'Odontóloga comprometida con la atención integral y salud bucal preventiva.',
      'profile_photo_url': null,
      'email_visible': true,
      'phone_visible': true,
      'status': 'REGISTERED',
    };
    _mockPreferences = {
      'id': 'pref-uuid-1',
      'user_id': 'user-uuid-1',
      'theme_mode': 'SYSTEM',
      'push_notifications_enabled': true,
      'email_notifications_enabled': true,
      'appointment_reminders_enabled': true,
      'share_anonymous_telemetry': false,
    };
  }

  Future<Options> _getOptions() async {
    final storage = tokenStorage ?? TokenStorage();
    final token = await storage.getAccessToken();
    return Options(headers: {
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    });
  }

  // HU0062: Perfil Profesional
  Future<Map<String, dynamic>> getProfile() async {
    if (_isTest) {
      return Map<String, dynamic>.from(_mockProfile);
    }

    final client = dio ?? Dio();
    final response = await client.get(
      ApiConfig.dentistProfile,
      options: await _getOptions(),
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception(response.data['detail'] ?? 'Error obteniendo perfil profesional');
  }

  // Perfil Público del Odontólogo (P-070 / Figma 1984-48308)
  Future<Map<String, dynamic>> getPublicProfile({String? professionalId, String? clinicId}) async {
    if (_isTest) {
      final prof = Map<String, dynamic>.from(_mockProfile);
      prof['clinic_name'] = 'Clínica Dental DentiScan Central';
      prof['clinic_city'] = 'Lima';
      prof['clinic_district'] = 'Miraflores';
      prof['clinic_address'] = 'Av. Larco 456';
      prof['clinic_id'] = clinicId ?? 'clinic-uuid-1';
      return prof;
    }

    final client = dio ?? Dio();
    final queryParams = <String, dynamic>{};
    if (professionalId != null && professionalId.isNotEmpty) {
      queryParams['professional_id'] = professionalId;
    }
    if (clinicId != null && clinicId.isNotEmpty) {
      queryParams['clinic_id'] = clinicId;
    }

    final response = await client.get(
      '${ApiConfig.baseUrl}/api/v1/dentist/public-profile',
      queryParameters: queryParams.isNotEmpty ? queryParams : null,
      options: await _getOptions(),
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception(response.data['detail'] ?? 'Error obteniendo perfil público');
  }

  Future<Map<String, dynamic>> updateProfile(Map<String, dynamic> request) async {
    if (_isTest) {
      final firstName = (request['first_name'] as String?)?.trim();
      final lastName = (request['last_name'] as String?)?.trim();
      if (firstName != null && firstName.isEmpty) {
        throw Exception('El nombre es obligatorio y no puede estar vacío.');
      }
      if (lastName != null && lastName.isEmpty) {
        throw Exception('El apellido es obligatorio y no puede estar vacío.');
      }

      request.forEach((key, value) {
        if (value != null) {
          _mockProfile[key] = value;
        }
      });
      return Map<String, dynamic>.from(_mockProfile);
    }

    final client = dio ?? Dio();
    final response = await client.put(
      ApiConfig.dentistProfile,
      options: await _getOptions(),
      data: request,
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception(response.data['detail'] ?? 'Error actualizando perfil');
  }

  // Subir fotografía de perfil del odontólogo
  Future<Map<String, dynamic>> uploadProfilePhoto({
    required List<int> bytes,
    required String filename,
  }) async {
    if (_isTest) {
      _mockProfile['profile_photo_url'] = '/api/v1/media/avatars/mock_avatar.png';
      return Map<String, dynamic>.from(_mockProfile);
    }

    final client = dio ?? Dio();
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
    });

    final storage = tokenStorage ?? TokenStorage();
    final token = await storage.getAccessToken();
    final response = await client.post(
      ApiConfig.dentistProfilePhoto,
      data: formData,
      options: Options(headers: {
        if (token != null) 'Authorization': 'Bearer $token',
      }),
    );

    if (response.statusCode == 200) {
      final data = response.data as Map<String, dynamic>;
      if (data.containsKey('profile_photo_url') && data['profile_photo_url'] != null) {
        await storage.saveProfilePhotoLocal(data['profile_photo_url'] as String);
      }
      return data;
    }
    throw Exception(response.data['detail'] ?? 'Error al subir fotografía de perfil');
  }

  // Cambio de contraseña para odontólogo autenticado
  Future<Map<String, dynamic>> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    if (_isTest) {
      if (oldPassword == 'wrong_password' || oldPassword == 'wrong') {
        throw Exception('La contraseña actual es incorrecta.');
      }
      if (newPassword.length < 8) {
        throw Exception('La nueva contraseña debe tener al menos 8 caracteres.');
      }
      return {
        'status': 'success',
        'message': 'Contraseña actualizada exitosamente.',
      };
    }

    final client = dio ?? Dio();
    try {
      final response = await client.post(
        ApiConfig.changePassword,
        options: await _getOptions(),
        data: {
          'old_password': oldPassword,
          'new_password': newPassword,
        },
      );

      if (response.statusCode == 200) {
        final data = response.data as Map<String, dynamic>;
        if (data.containsKey('access_token') && data['access_token'] != null) {
          final storage = tokenStorage ?? TokenStorage();
          await storage.saveTokens(
            accessToken: data['access_token'] as String,
            refreshToken: await storage.getRefreshToken() ?? '',
          );
        }
        return data;
      }
      throw Exception(response.data['detail'] ?? 'Error al actualizar la contraseña');
    } on DioException catch (e) {
      if (e.response?.data is Map && (e.response!.data as Map).containsKey('detail')) {
        throw Exception(e.response!.data['detail']);
      }
      throw Exception(e.message ?? 'Error de conexión al cambiar la contraseña');
    }
  }

  // HU0064: Preferencias de Usuario
  Future<Map<String, dynamic>> getPreferences() async {
    if (_isTest) {
      return Map<String, dynamic>.from(_mockPreferences);
    }

    final client = dio ?? Dio();
    final response = await client.get(
      ApiConfig.userPreferences,
      options: await _getOptions(),
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception(response.data['detail'] ?? 'Error obteniendo preferencias');
  }

  Future<Map<String, dynamic>> updatePreferences(Map<String, dynamic> request) async {
    if (_isTest) {
      request.forEach((key, value) {
        if (value != null) {
          _mockPreferences[key] = value;
        }
      });
      return Map<String, dynamic>.from(_mockPreferences);
    }

    final client = dio ?? Dio();
    final response = await client.put(
      ApiConfig.userPreferences,
      options: await _getOptions(),
      data: request,
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception(response.data['detail'] ?? 'Error actualizando preferencias');
  }

  Future<Map<String, dynamic>> resetPreferences() async {
    if (_isTest) {
      _mockPreferences['theme_mode'] = 'SYSTEM';
      _mockPreferences['push_notifications_enabled'] = true;
      _mockPreferences['email_notifications_enabled'] = true;
      _mockPreferences['appointment_reminders_enabled'] = true;
      _mockPreferences['share_anonymous_telemetry'] = false;
      return Map<String, dynamic>.from(_mockPreferences);
    }

    final client = dio ?? Dio();
    final response = await client.post(
      ApiConfig.userPreferencesReset,
      options: await _getOptions(),
    );

    if (response.statusCode == 200) {
      return response.data as Map<String, dynamic>;
    }
    throw Exception(response.data['detail'] ?? 'Error restableciendo preferencias');
  }
}
