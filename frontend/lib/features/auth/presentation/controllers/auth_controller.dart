import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';

final apiClientProvider = Provider<ApiClient>((ref) {
  final storage = TokenStorage();
  final client = ApiClient(tokenStorage: storage);
  client.onSessionExpired = () {
    ref.read(authControllerProvider.notifier).handleSessionExpired();
  };
  return client;
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return AuthRepository(apiClient: client);
});

class AuthState {
  final bool isLoading;
  final bool isAuthenticated;
  final String? errorMessage;
  final String? successMessage;
  final Map<String, dynamic>? userData;
  final bool dashboardAccessAllowed;
  final String? recoveryEmail;
  final String? resetToken;
  final bool isLockedOut;
  final bool isRecoverySuccess;

  String? get userRole => (userData?['user'] as Map?)?['role'] as String?;
  String? get patientName => (userData?['patient'] as Map?)?['full_name'] as String?;
  String? get userEmail => (userData?['user'] as Map?)?['email'] as String?;
  String? get clinicName => (userData?['patient'] as Map?)?['clinic_name'] as String?;
  String? get clinicId => (userData?['patient'] as Map?)?['clinic_id'] as String?;

  const AuthState({
    this.isLoading = false,
    this.isAuthenticated = false,
    this.errorMessage,
    this.successMessage,
    this.userData,
    this.dashboardAccessAllowed = false,
    this.recoveryEmail,
    this.resetToken,
    this.isLockedOut = false,
    this.isRecoverySuccess = false,
  });

  AuthState copyWith({
    bool? isLoading,
    bool? isAuthenticated,
    String? errorMessage,
    String? successMessage,
    Map<String, dynamic>? userData,
    bool? dashboardAccessAllowed,
    String? recoveryEmail,
    String? resetToken,
    bool? isLockedOut,
    bool? isRecoverySuccess,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      errorMessage: errorMessage,
      successMessage: successMessage,
      userData: userData ?? this.userData,
      dashboardAccessAllowed: dashboardAccessAllowed ?? this.dashboardAccessAllowed,
      recoveryEmail: recoveryEmail ?? this.recoveryEmail,
      resetToken: resetToken ?? this.resetToken,
      isLockedOut: isLockedOut ?? this.isLockedOut,
      isRecoverySuccess: isRecoverySuccess ?? this.isRecoverySuccess,
    );
  }
}


final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  AuthRepository get _repository => ref.read(authRepositoryProvider);

  @override
  AuthState build() {
    return const AuthState();
  }

  Future<bool> login(String email, String password) async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final result = await _repository.login(email, password);
      final allowed = result['dashboard_access_allowed'] as bool? ?? false;

      state = state.copyWith(
        isLoading: false,
        isAuthenticated: true,
        userData: result,
        dashboardAccessAllowed: allowed,
      );
      return true;
    } on DioException catch (e) {
      String msg = 'Credenciales inválidas o error de conexión.';
      if (e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        msg = 'Error de conexión. Verifique su acceso a internet.';
      } else if (e.response?.statusCode == 401) {
        final detail = e.response?.data is Map ? e.response?.data['detail']?.toString() : null;
        msg = detail ?? 'Credenciales inválidas o incorrectas.';
      } else if (e.response?.statusCode == 423) {
        final detail = e.response?.data is Map ? e.response?.data['detail']?.toString() : null;
        msg = detail ?? 'Cuenta bloqueada temporalmente por seguridad tras 3 intentos fallidos.';
      } else if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(isLoading: false, errorMessage: msg);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> restoreSession() async {
    try {
      final me = await _repository.getCurrentUser();
      final user = me['user'] as Map<String, dynamic>?;
      if (user != null) {
        state = state.copyWith(
          isAuthenticated: true,
          userData: me,
          dashboardAccessAllowed: true,
        );
        return true;
      }
    } catch (_) {
      await _repository.logout();
    }
    return false;
  }

  void handleSessionExpired() {
    state = const AuthState(
      errorMessage: 'Su sesión ha expirado. Por favor, inicie sesión nuevamente.',
    );
  }

  Future<void> fetchProfile() async {
    try {
      final me = await _repository.getCurrentUser();
      state = state.copyWith(userData: me);
    } catch (_) {}
  }

  Future<void> logout() async {
    await _repository.logout();
    state = const AuthState();
  }

  Future<bool> requestOtp(String email) async {
    state = state.copyWith(isLoading: true, errorMessage: null, isLockedOut: false);
    try {
      final res = await _repository.requestPasswordResetOtp(email);
      state = state.copyWith(
        isLoading: false,
        recoveryEmail: email.trim().toLowerCase(),
        successMessage: res['message'] as String?,
      );
      return true;
    } on DioException catch (e) {
      String msg = 'Error al solicitar el código de recuperación.';
      bool locked = false;
      if (e.response?.statusCode == 423) {
        locked = true;
        msg = e.response?.data is Map ? e.response?.data['detail']?.toString() ?? msg : msg;
      } else if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(isLoading: false, errorMessage: msg, isLockedOut: locked);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> verifyOtp(String otp) async {
    if (state.recoveryEmail == null) {
      state = state.copyWith(errorMessage: 'No se ha proporcionado un correo válido.');
      return false;
    }
    state = state.copyWith(isLoading: true, errorMessage: null, isLockedOut: false);
    try {
      final res = await _repository.verifyPasswordResetOtp(
        email: state.recoveryEmail!,
        otp: otp,
      );
      final token = res['reset_token'] as String?;
      state = state.copyWith(
        isLoading: false,
        resetToken: token,
      );
      return true;
    } on DioException catch (e) {
      String msg = 'Código de verificación inválido.';
      bool locked = false;
      if (e.response?.statusCode == 423) {
        locked = true;
        msg = e.response?.data is Map ? e.response?.data['detail']?.toString() ?? msg : msg;
      } else if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(isLoading: false, errorMessage: msg, isLockedOut: locked);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> resetPassword(String newPassword) async {
    if (state.recoveryEmail == null || state.resetToken == null) {
      state = state.copyWith(errorMessage: 'Sesión de recuperación inválida o expirada.');
      return false;
    }
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final res = await _repository.resetPassword(
        email: state.recoveryEmail!,
        resetToken: state.resetToken!,
        newPassword: newPassword,
      );
      state = state.copyWith(
        isLoading: false,
        isRecoverySuccess: true,
        successMessage: res['message'] as String?,
      );
      return true;
    } on DioException catch (e) {
      String msg = 'Error al actualizar la contraseña.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(isLoading: false, errorMessage: msg);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  void clearRecoveryState() {
    state = state.copyWith(
      recoveryEmail: null,
      resetToken: null,
      isLockedOut: false,
      isRecoverySuccess: false,
      errorMessage: null,
      successMessage: null,
    );
  }
}

