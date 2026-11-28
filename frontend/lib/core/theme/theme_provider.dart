import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../storage/token_storage.dart';

/// Notificador y proveedor global de gestión de tema para DentiScan.
///
/// REGLAS DE ARQUITECTURA VISUAL DENTISCAN:
/// 1. TEMA PÚBLICO:
///    - La pantalla O-001 (Inicio de Sesión) y el estado no autenticado / cerrado de sesión
///      utilizan SIEMPRE el Tema Oscuro oficial de DentiScan.
///    - build() inicializa en ThemeMode.dark para que antes de autenticarse no haya
///      parpadeos en modo claro.
/// 2. TEMA AUTENTICADO:
///    - Cada usuario (paciente u odontólogo) tiene su preferencia independiente asociada
///      a su identificador único (userId).
///    - Se carga y resuelve de forma determinista ANTES de renderizar el dashboard.
/// 3. PROTECCIÓN CONTRA CONDICIONES DE CARRERA:
///    - Se controla con un identificador de operación (_operationId) y validación de userId.
final themeModeProvider =
    NotifierProvider<ThemeNotifier, ThemeMode>(ThemeNotifier.new);

class ThemeNotifier extends Notifier<ThemeMode> {
  final TokenStorage _storage = TokenStorage();
  String? _currentUserId;
  int _operationId = 0;

  @override
  ThemeMode build() {
    // Estado inicial por defecto: SIEMPRE Tema Oscuro para pantallas públicas / login
    _loadInitialTheme();
    return ThemeMode.dark;
  }

  Future<void> _loadInitialTheme() async {
    final op = ++_operationId;
    try {
      final userId = await _storage.getUserId();
      if (op != _operationId) return;

      if (userId != null && userId.isNotEmpty) {
        _currentUserId = userId;
        final localPrefs = await _storage.getPreferencesLocal(userId: userId);
        if (op != _operationId) return;

        final savedMode = localPrefs['theme_mode']?.toString();
        if (savedMode != null && savedMode.isNotEmpty) {
          state = _parseThemeMode(savedMode);
          return;
        }
      }
      // Si no hay usuario autenticado activo, preservar tema oscuro público
      state = ThemeMode.dark;
    } catch (_) {
      if (op == _operationId) {
        state = ThemeMode.dark;
      }
    }
  }

  /// Carga el tema del usuario autenticado de forma determinista ANTES del dashboard
  Future<void> loadUserTheme(String? userId, {String? directThemeMode}) async {
    final op = ++_operationId;
    _currentUserId = userId;

    if (userId == null || userId.isEmpty) {
      state = ThemeMode.dark;
      return;
    }

    // 1. Si recibimos la preferencia directamente (ej. desde respuesta de login o /me)
    if (directThemeMode != null && directThemeMode.isNotEmpty) {
      final mode = _parseThemeMode(directThemeMode);
      state = mode;
      await _storage.savePreferencesLocal(
        userId: userId,
        themeMode: directThemeMode.toUpperCase(),
      );
      return;
    }

    // 2. Si no viene directo, consultar caché local vinculada al userId
    try {
      final localPrefs = await _storage.getPreferencesLocal(userId: userId);
      if (op != _operationId) return;

      final savedMode = localPrefs['theme_mode']?.toString();
      if (savedMode != null && savedMode.isNotEmpty) {
        state = _parseThemeMode(savedMode);
        return;
      }
    } catch (_) {}

    // 3. Respaldo seguro por defecto si no hay preferencia previa: Tema Claro para dashboard clínico
    if (op == _operationId) {
      state = ThemeMode.light;
      await _storage.savePreferencesLocal(
        userId: userId,
        themeMode: 'LIGHT',
      );
    }
  }

  /// Cambia el modo entre oscuro (true) y claro (false), persistiendo para el userId activo
  Future<void> toggleTheme(bool isDark, {String? userId}) async {
    final targetUid = userId ?? _currentUserId;
    final newMode = isDark ? ThemeMode.dark : ThemeMode.light;
    state = newMode;
    if (targetUid != null && targetUid.isNotEmpty) {
      try {
        await _storage.savePreferencesLocal(
          userId: targetUid,
          themeMode: isDark ? 'DARK' : 'LIGHT',
        );
      } catch (_) {}
    }
  }

  /// Establece explícitamente un ThemeMode para el usuario activo
  Future<void> setThemeMode(ThemeMode mode, {String? userId}) async {
    final targetUid = userId ?? _currentUserId;
    state = mode;
    if (targetUid != null && targetUid.isNotEmpty) {
      final modeStr = mode == ThemeMode.dark
          ? 'DARK'
          : (mode == ThemeMode.light ? 'LIGHT' : 'SYSTEM');
      try {
        await _storage.savePreferencesLocal(
          userId: targetUid,
          themeMode: modeStr,
        );
      } catch (_) {}
    }
  }

  /// Restablece el tema al tema público oficial (Modo Oscuro para O-001 y Login)
  void resetToPublicTheme() {
    _operationId++;
    _currentUserId = null;
    state = ThemeMode.dark;
  }

  ThemeMode _parseThemeMode(String modeStr) {
    switch (modeStr.toUpperCase()) {
      case 'DARK':
        return ThemeMode.dark;
      case 'LIGHT':
        return ThemeMode.light;
      case 'SYSTEM':
      default:
        return ThemeMode.system;
    }
  }
}
