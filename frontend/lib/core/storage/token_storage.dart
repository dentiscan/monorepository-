import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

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
      if (val != null) return val;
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

  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    await _safeWrite(_keyAccessToken, accessToken);
    if (refreshToken != null) {
      await _safeWrite(_keyRefreshToken, refreshToken);
    }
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

  static const _keyThemeMode = 'pref_theme_mode';
  static const _keyPushNotifications = 'pref_push_notifications';

  Future<void> savePreferencesLocal({
    String? themeMode,
    bool? pushNotifications,
  }) async {
    if (themeMode != null) {
      await _safeWrite(_keyThemeMode, themeMode);
    }
    if (pushNotifications != null) {
      await _safeWrite(_keyPushNotifications, pushNotifications ? 'true' : 'false');
    }
  }

  Future<Map<String, dynamic>> getPreferencesLocal() async {
    final theme = await _safeRead(_keyThemeMode);
    final push = await _safeRead(_keyPushNotifications);
    final map = <String, dynamic>{};
    if (theme != null) {
      map['theme_mode'] = theme;
    }
    if (push != null) {
      map['push_notifications_enabled'] = (push == 'true');
    }
    return map;
  }

  static const _keyProfilePhoto = 'profile_photo_url';

  Future<void> saveProfilePhotoLocal(String url) async {
    await _safeWrite(_keyProfilePhoto, url);
  }

  Future<String?> getProfilePhotoLocal() async {
    return await _safeRead(_keyProfilePhoto);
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
}
