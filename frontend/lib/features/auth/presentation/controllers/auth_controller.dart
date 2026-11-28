import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/core/services/notification_service.dart';
import 'package:frontend/core/theme/theme_provider.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/presentation/controllers/subscription_controller.dart';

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

  String? get userRole =>
      ((userData?['user'] as Map?)?['role'] as String?) ??
      (userData?['role'] as String?);
  String? get patientName =>
      (userData?['patient'] as Map?)?['full_name'] as String? ??
      (userData?['user']?['patient_profile'] as Map?)?['full_name'] as String?;
  String? get patientFirstName =>
      (userData?['patient'] as Map?)?['first_name'] as String? ??
      (userData?['user']?['patient_profile'] as Map?)?['first_name'] as String?;
  String? get patientLastName =>
      (userData?['patient'] as Map?)?['last_name'] as String? ??
      (userData?['user']?['patient_profile'] as Map?)?['last_name'] as String?;
  String? get patientPhone =>
      (userData?['patient'] as Map?)?['phone'] as String? ??
      (userData?['user']?['patient_profile'] as Map?)?['phone'] as String?;
  String? get patientProfilePhotoUrl =>
      (userData?['patient'] as Map?)?['profile_photo_url'] as String? ??
      (userData?['user']?['patient_profile'] as Map?)?['profile_photo_url'] as String?;
  String? get dentistProfilePhotoUrl =>
      (userData?['professional'] as Map?)?['profile_photo_url'] as String? ??
      (userData?['user']?['professional'] as Map?)?['profile_photo_url'] as String?;
  String? get userEmail =>
      (userData?['user'] as Map?)?['email'] as String? ??
      (userData?['email'] as String?);
  String? get clinicName =>
      (userData?['clinic'] as Map?)?['name'] as String? ??
      (userData?['patient'] as Map?)?['clinic_name'] as String? ??
      (userData?['user']?['patient_profile'] as Map?)?['clinic_name'] as String?;
  String? get clinicId =>
      (userData?['clinic'] as Map?)?['id'] as String? ??
      (userData?['patient'] as Map?)?['clinic_id'] as String? ??
      (userData?['user']?['patient_profile'] as Map?)?['clinic_id'] as String?;
  String? get patientId =>
      (userData?['patient'] as Map?)?['id'] as String? ??
      (userData?['user']?['patient_profile'] as Map?)?['id'] as String?;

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

  void _clearCrossAccountCaches() {
    SubscriptionRepository.clearSessionCache();
    PatientPaymentRepository.resetMocks();
    O005ClinicDashboardScreen.fromExpiredScreen = false;
    ref.read(subscriptionControllerProvider.notifier).reset();
    ref.invalidate(dashboardControllerProvider);
    ref.invalidate(patientsControllerProvider);
  }

  Future<bool> login(String email, String password) async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final result = await _repository.login(email, password);
      _clearCrossAccountCaches();

      final allowed = result['dashboard_access_allowed'] as bool? ?? false;
      final user = result['user'] as Map<String, dynamic>?;
      final userId = user?['id']?.toString() ?? result['user_id']?.toString();
      final prefs = result['preferences'] as Map<String, dynamic>?;
      final themeStr = prefs?['theme_mode']?.toString();
      final sub = result['subscription'];
      if (sub is Map) {
        ref.read(subscriptionControllerProvider.notifier).setSubscriptionData(
          Map<String, dynamic>.from(sub),
          userId: userId,
        );
      }

      if (userId != null && userId.isNotEmpty) {
        await ref.read(themeModeProvider.notifier).loadUserTheme(
          userId,
          directThemeMode: themeStr,
        );
      }

      state = state.copyWith(
        isLoading: false,
        isAuthenticated: true,
        userData: result,
        dashboardAccessAllowed: allowed,
      );
      try {
        NotificationService().registerDeviceWithBackend();
        NotificationService().startNotificationListener();
      } catch (_) {}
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
        final userId = user['id']?.toString();
        final prefs = me['preferences'] as Map<String, dynamic>?;
        final themeStr = prefs?['theme_mode']?.toString();
        if (userId != null && userId.isNotEmpty) {
          await ref.read(themeModeProvider.notifier).loadUserTheme(
            userId,
            directThemeMode: themeStr,
          );
        }

        final sub = me['subscription'];
        if (sub is Map) {
          ref.read(subscriptionControllerProvider.notifier).setSubscriptionData(
            Map<String, dynamic>.from(sub),
            userId: userId,
          );
        }

        state = state.copyWith(
          isAuthenticated: true,
          userData: me,
          dashboardAccessAllowed: true,
        );
        try {
          NotificationService().registerDeviceWithBackend();
          NotificationService().startNotificationListener();
        } catch (_) {}
        return true;
      }
    } catch (_) {
      await _repository.logout();
      _clearCrossAccountCaches();
      ref.read(themeModeProvider.notifier).resetToPublicTheme();
    }
    return false;
  }

  void handleSessionExpired() {
    _clearCrossAccountCaches();
    ref.read(themeModeProvider.notifier).resetToPublicTheme();
    state = const AuthState(
      errorMessage: 'Su sesión ha expirado. Por favor, inicie sesión nuevamente.',
    );
  }

  Future<void> fetchProfile() async {
    try {
      final me = await _repository.getCurrentUser();
      if (me.isNotEmpty) {
        final merged = Map<String, dynamic>.from(state.userData ?? {});
        merged.addAll(me);
        if (me['patient'] is Map) {
          final patMap = Map<String, dynamic>.from(me['patient'] as Map);
          if ((patMap['profile_photo_url'] == null || patMap['profile_photo_url'].toString().isEmpty) &&
              state.patientProfilePhotoUrl != null &&
              state.patientProfilePhotoUrl!.isNotEmpty) {
            patMap['profile_photo_url'] = state.patientProfilePhotoUrl;
          }
          merged['patient'] = patMap;
        } else if (merged['patient'] == null && state.userData?['patient'] != null) {
          merged['patient'] = state.userData!['patient'];
        }
        state = state.copyWith(userData: merged);
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>> updatePatientProfile({
    String? firstName,
    String? lastName,
    String? fullName,
    String? phone,
  }) async {
    final effectiveFirst = firstName;
    final effectiveLast = lastName;
    final String effectiveFull;
    if (effectiveFirst != null && effectiveLast != null) {
      effectiveFull = '$effectiveFirst $effectiveLast'.trim();
    } else if (fullName != null) {
      effectiveFull = fullName.trim();
    } else {
      effectiveFull = state.patientName ?? '';
    }

    // Persistir localmente en TokenStorage
    await TokenStorage().savePatientDetailsLocal(
      firstName: effectiveFirst,
      lastName: effectiveLast,
      phone: phone,
    );

    // Actualizar estado en memoria
    if (state.userData != null) {
      final updatedData = Map<String, dynamic>.from(state.userData!);
      if (updatedData.containsKey('patient') && updatedData['patient'] is Map) {
        final patientMap = Map<String, dynamic>.from(updatedData['patient'] as Map);
        patientMap['full_name'] = effectiveFull;
        if (effectiveFirst != null) patientMap['first_name'] = effectiveFirst;
        if (effectiveLast != null) patientMap['last_name'] = effectiveLast;
        if (phone != null) patientMap['phone'] = phone;
        updatedData['patient'] = patientMap;
      }
      if (updatedData.containsKey('user') && updatedData['user'] is Map) {
        final userMap = Map<String, dynamic>.from(updatedData['user'] as Map);
        if (userMap.containsKey('patient_profile') && userMap['patient_profile'] is Map) {
          final profileMap = Map<String, dynamic>.from(userMap['patient_profile'] as Map);
          profileMap['full_name'] = effectiveFull;
          if (effectiveFirst != null) profileMap['first_name'] = effectiveFirst;
          if (effectiveLast != null) profileMap['last_name'] = effectiveLast;
          if (phone != null) profileMap['phone'] = phone;
          userMap['patient_profile'] = profileMap;
        }
        userMap['name'] = effectiveFull;
        updatedData['user'] = userMap;
      }
      state = state.copyWith(userData: updatedData);
    }

    // Llamar al backend real
    try {
      final backendRes = await _repository.updatePatientProfile(
        firstName: effectiveFirst,
        lastName: effectiveLast,
        phone: phone,
      );
      if (backendRes.isNotEmpty && state.userData != null) {
        final updatedData = Map<String, dynamic>.from(state.userData!);
        final currentPhoto = (state.userData!['patient'] as Map?)?['profile_photo_url'] ??
            state.patientProfilePhotoUrl;
        final mergedPatient = Map<String, dynamic>.from(backendRes);
        if ((mergedPatient['profile_photo_url'] == null || mergedPatient['profile_photo_url'].toString().isEmpty) &&
            currentPhoto != null) {
          mergedPatient['profile_photo_url'] = currentPhoto;
        }
        updatedData['patient'] = mergedPatient;
        state = state.copyWith(userData: updatedData);
      }
      return {'success': true};
    } on DioException catch (e) {
      String msg = 'Error al actualizar perfil de paciente.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> uploadPatientPhoto(String filePath) async {
    try {
      final res = await _repository.uploadPatientProfilePhoto(filePath);
      final photoUrl = res['profile_photo_url']?.toString();
      if (photoUrl != null && photoUrl.isNotEmpty) {
        await TokenStorage().saveProfilePhotoLocal(photoUrl);
        if (state.userData != null) {
          final updatedData = Map<String, dynamic>.from(state.userData!);
          if (updatedData['patient'] is Map) {
            final pMap = Map<String, dynamic>.from(updatedData['patient'] as Map);
            pMap['profile_photo_url'] = photoUrl;
            updatedData['patient'] = pMap;
          }
          if (updatedData['user'] is Map &&
              updatedData['user']['patient_profile'] is Map) {
            final upMap = Map<String, dynamic>.from(updatedData['user']['patient_profile'] as Map);
            upMap['profile_photo_url'] = photoUrl;
            updatedData['user']['patient_profile'] = upMap;
          }
          state = state.copyWith(userData: updatedData);
        }
        return {'success': true, 'photoUrl': photoUrl};
      }
      return {'success': false, 'message': 'El servidor no devolvió la URL de la imagen.'};
    } on DioException catch (e) {
      String msg = 'Error al subir fotografía de perfil.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> changePatientPassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    try {
      final res = await _repository.changePassword(
        oldPassword: oldPassword,
        newPassword: newPassword,
      );
      return {'success': true, 'message': res['message'] ?? 'Contraseña actualizada exitosamente.'};
    } on DioException catch (e) {
      String msg = 'Error al actualizar la contraseña.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  Future<void> logout() async {
    await _repository.logout();
    _clearCrossAccountCaches();
    ref.read(themeModeProvider.notifier).resetToPublicTheme();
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

