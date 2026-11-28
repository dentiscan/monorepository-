import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

class TokenStorage {
  final FlutterSecureStorage _storage;
  static final Map<String, String> _memoryFallback = {};

  TokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static bool get isTesting {
    try {
      return Platform.environment.containsKey('FLUTTER_TEST');
    } catch (_) {
      return false;
    }
  }

  Future<void> _safeWrite(String key, String value) async {
    _memoryFallback[key] = value;
    if (isTesting) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {}
  }

  Future<String?> _safeRead(String key) async {
    if (isTesting) return _memoryFallback[key];
    try {
      final val = await _storage.read(key: key);
      if (val != null) {
        _memoryFallback[key] = val;
        return val;
      }
    } catch (_) {}
    return _memoryFallback[key];
  }

  Future<void> _safeDelete(String key) async {
    _memoryFallback.remove(key);
    if (isTesting) return;
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }

  static const _keyAccessToken = 'access_token';
  static const _keyRefreshToken = 'refresh_token';
  static const _keyRememberEmail = 'remember_email';
  static const _keyUserRole = 'user_role';
  static const _keyUserId = 'user_id';
  static const _keyPatientId = 'patient_id';

  Future<void> savePatientId(String patientId) async {
    await _safeWrite(_keyPatientId, patientId);
  }

  Future<String?> getPatientId() async {
    final pid = await _safeRead(_keyPatientId);
    if (pid != null && pid.isNotEmpty) return pid;
    final details = await getPatientDetailsLocal();
    return details['id'] ?? details['patient_id'];
  }

  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await _safeWrite(_keyAccessToken, accessToken);
    if (refreshToken != null) {
      await _safeWrite(_keyRefreshToken, refreshToken);
    }
  }

  Future<void> saveUserId(String userId) async {
    await _safeWrite(_keyUserId, userId);
  }

  Future<String?> getUserId() async {
    final uid = await _safeRead(_keyUserId);
    if (uid != null && uid.isNotEmpty) return uid;
    return null;
  }

  Future<void> saveUserRole(String role) async {
    await _safeWrite(_keyUserRole, role);
  }

  Future<String?> getUserRole() async {
    return await _safeRead(_keyUserRole);
  }

  static String? getUserRoleSync() {
    return _memoryFallback[_keyUserRole];
  }

  static String? getAccessTokenSync() {
    return _memoryFallback[_keyAccessToken];
  }

  Future<void> clearUserRole() async {
    await _safeDelete(_keyUserRole);
  }

  Future<String?> getAccessToken() async {
    return await _safeRead(_keyAccessToken);
  }

  Future<String?> getRefreshToken() async {
    return await _safeRead(_keyRefreshToken);
  }

  Future<void> clearTokens() async {
    await _safeDelete(_keyAccessToken);
    await _safeDelete(_keyRefreshToken);
    await _safeDelete(_keyUserRole);
    await _safeDelete(_keyUserId);
    await _safeDelete(_keyPatientId);
    await _safeDelete(_keyProfilePhoto);
  }

  Future<void> saveRememberedEmail(String email) async {
    await _safeWrite(_keyRememberEmail, email);
  }

  Future<String?> getRememberedEmail() async {
    return await _safeRead(_keyRememberEmail);
  }

  Future<void> clearRememberedEmail() async {
    await _safeDelete(_keyRememberEmail);
  }

  static String _userPrefKey(String userId, String key) => 'u_${userId}_$key';
  static const _keyFirstName = 'patient_first_name';
  static const _keyLastName = 'patient_last_name';
  static const _keyPhone = 'patient_phone';

  Future<void> savePreferencesLocal({
    String? userId,
    String? themeMode,
    bool? pushNotifications,
    bool? appointmentReminders,
    bool? treatmentUpdates,
  }) async {
    final targetUid = userId ?? await getUserId();
    if (targetUid != null && targetUid.isNotEmpty) {
      if (themeMode != null) {
        await _safeWrite(_userPrefKey(targetUid, 'theme_mode'), themeMode);
      }
      if (pushNotifications != null) {
        await _safeWrite(_userPrefKey(targetUid, 'push_notifications'), pushNotifications ? 'true' : 'false');
      }
      if (appointmentReminders != null) {
        await _safeWrite(_userPrefKey(targetUid, 'appointment_reminders'), appointmentReminders ? 'true' : 'false');
      }
      if (treatmentUpdates != null) {
        await _safeWrite(_userPrefKey(targetUid, 'treatment_updates'), treatmentUpdates ? 'true' : 'false');
      }
    }
  }

  Future<Map<String, dynamic>> getPreferencesLocal({String? userId}) async {
    final targetUid = userId ?? await getUserId();
    if (targetUid == null || targetUid.isEmpty) {
      return {};
    }
    final theme = await _safeRead(_userPrefKey(targetUid, 'theme_mode'));
    final push = await _safeRead(_userPrefKey(targetUid, 'push_notifications'));
    final appt = await _safeRead(_userPrefKey(targetUid, 'appointment_reminders'));
    final treat = await _safeRead(_userPrefKey(targetUid, 'treatment_updates'));
    final map = <String, dynamic>{};
    if (theme != null) {
      map['theme_mode'] = theme;
    }
    if (push != null) {
      map['push_notifications_enabled'] = (push == 'true');
    }
    if (appt != null) {
      map['appointment_reminders_enabled'] = (appt == 'true');
    }
    if (treat != null) {
      map['treatment_updates_enabled'] = (treat == 'true');
    }
    return map;
  }

  Future<void> savePatientDetailsLocal({
    String? firstName,
    String? lastName,
    String? phone,
  }) async {
    if (firstName != null) await _safeWrite(_keyFirstName, firstName);
    if (lastName != null) await _safeWrite(_keyLastName, lastName);
    if (phone != null) await _safeWrite(_keyPhone, phone);
  }

  Future<Map<String, String?>> getPatientDetailsLocal() async {
    return {
      'first_name': await _safeRead(_keyFirstName),
      'last_name': await _safeRead(_keyLastName),
      'phone': await _safeRead(_keyPhone),
    };
  }

  static const _keyProfilePhoto = 'profile_photo_url';

  Future<void> saveProfilePhotoLocal(String url) async {
    await _safeWrite(_keyProfilePhoto, url);
  }

  Future<String?> getProfilePhotoLocal() async {
    return await _safeRead(_keyProfilePhoto);
  }

  static const _keyDeviceToken = 'fcm_device_token';

  Future<String> getOrCreateDeviceToken() async {
    final existing = await _safeRead(_keyDeviceToken);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final newToken = 'dts_android_${DateTime.now().millisecondsSinceEpoch}_${const Uuid().v4().substring(0, 8)}';
    await _safeWrite(_keyDeviceToken, newToken);
    return newToken;
  }

  Future<String?> getDeviceToken() async {
    return await _safeRead(_keyDeviceToken);
  }

  Future<void> saveDeviceToken(String token) async {
    await _safeWrite(_keyDeviceToken, token);
  }

  Future<void> clearDeviceToken() async {
    await _safeDelete(_keyDeviceToken);
  }

  // ============================================================
  // PERSISTENCIA LOCAL DEMO SEGURA DE MÉTODOS DE PAGO
  // ============================================================
  static const _keyPrefixDemoMethods = 'demo_payment_methods_';

  /// Guarda metadatos no sensibles de tarjeta y/o Yape vinculados al odontólogo.
  /// REGLA DE SEGURIDAD ESTRICTA PO:
  /// NUNCA almacenar PAN completo, CVV, OTP, códigos de aprobación de Yape ni secretos bancarios.
  Future<void> saveDemoPaymentMethodsLocal({
    required String dentistId,
    Map<String, dynamic>? card,
    Map<String, dynamic>? yape,
  }) async {
    final sanitizedData = <String, dynamic>{};

    if (card != null) {
      sanitizedData['card'] = {
        'id': card['id']?.toString() ?? 'demo-card-1',
        'type': 'TARJETA',
        'brand': (card['brand'] ?? 'Visa').toString(),
        'last_four': (card['last_four'] ?? '4242').toString(),
        'holder': (card['holder'] ?? 'Dr. Valentin Paredes').toString(),
      };
    }

    if (yape != null) {
      sanitizedData['yape'] = {
        'id': yape['id']?.toString() ?? 'demo-yape-1',
        'type': (yape['type'] ?? 'Autopago').toString(),
        'phone_number': (yape['phone_number'] ?? '987 654 321').toString(),
      };
    }

    final key = '$_keyPrefixDemoMethods$dentistId';
    if (sanitizedData.isEmpty) {
      await _safeDelete(key);
    } else {
      await _safeWrite(key, jsonEncode(sanitizedData));
    }
  }

  /// Recupera los métodos de pago DEMO no sensibles guardados para el odontólogo.
  Future<Map<String, dynamic>?> getDemoPaymentMethodsLocal(String dentistId) async {
    final key = '$_keyPrefixDemoMethods$dentistId';
    final raw = await _safeRead(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Limpia los métodos de pago DEMO de un odontólogo.
  Future<void> clearDemoPaymentMethodsLocal(String dentistId) async {
    final key = '$_keyPrefixDemoMethods$dentistId';
    await _safeDelete(key);
  }

  // ============================================================
  // PERSISTENCIA LOCAL SEGURA DE MÉTODOS DE PAGO DEL PACIENTE
  // ============================================================
  static const _keyPrefixPatientMethods = 'patient_payment_methods_';

  /// Guarda metadatos no sensibles de tarjeta y/o Yape vinculados al paciente.
  /// Cumplimiento PCI-DSS: NUNCA almacenar PAN completo ni CVV ni códigos OTP/aprobación.
  Future<void> savePatientPaymentMethodsLocal({
    required String patientUserId,
    Map<String, dynamic>? card,
    Map<String, dynamic>? yape,
  }) async {
    final sanitizedData = <String, dynamic>{};

    if (card != null) {
      sanitizedData['card'] = {
        'id': card['id']?.toString() ?? 'card-local',
        'type': 'TARJETA',
        'brand': (card['brand'] ?? 'Visa').toString(),
        'last_four': (card['last_four'] ?? '4242').toString(),
        'holder': (card['holder'] ?? 'Paciente').toString(),
        if (card['exp_month'] != null) 'exp_month': card['exp_month'].toString(),
        if (card['exp_year'] != null) 'exp_year': card['exp_year'].toString(),
      };
    }

    if (yape != null) {
      sanitizedData['yape'] = {
        'id': yape['id']?.toString() ?? 'yape-local',
        'type': 'YAPE',
        'phone_number': (yape['phone_number'] ?? '987 654 321').toString(),
        'subtype': (yape['subtype'] ?? 'Autopago').toString(),
      };
    }

    final key = '$_keyPrefixPatientMethods$patientUserId';
    if (sanitizedData.isEmpty) {
      await _safeDelete(key);
    } else {
      await _safeWrite(key, jsonEncode(sanitizedData));
    }
  }

  /// Recupera los métodos de pago no sensibles guardados para el paciente.
  Future<Map<String, dynamic>?> getPatientPaymentMethodsLocal(String patientUserId) async {
    final key = '$_keyPrefixPatientMethods$patientUserId';
    final raw = await _safeRead(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Limpia los métodos de pago de un paciente.
  Future<void> clearPatientPaymentMethodsLocal(String patientUserId) async {
    final key = '$_keyPrefixPatientMethods$patientUserId';
    await _safeDelete(key);
  }

  // ============================================================
  // CACHÉ SEGURO DE ESTADO DE SUSCRIPCIÓN POR USUARIO
  // ============================================================
  static const _keyPrefixCachedSubscription = 'dentiscan_cached_sub_';

  /// Guarda el último estado válido de suscripción devuelto por el servidor.
  Future<void> saveCachedSubscription(String userId, Map<String, dynamic> data) async {
    if (userId.trim().isEmpty) return;
    final key = '$_keyPrefixCachedSubscription${userId.trim()}';
    await _safeWrite(key, jsonEncode(data));
  }

  /// Recupera el último estado de suscripción válido registrado para el usuario.
  Future<Map<String, dynamic>?> getCachedSubscription(String userId) async {
    if (userId.trim().isEmpty) return null;
    final key = '$_keyPrefixCachedSubscription${userId.trim()}';
    final raw = await _safeRead(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Invalida la suscripción en caché local del usuario.
  Future<void> clearCachedSubscription(String userId) async {
    if (userId.trim().isEmpty) return;
    final key = '$_keyPrefixCachedSubscription${userId.trim()}';
    await _safeDelete(key);
  }
}
