import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/registration_patient/data/patient_registration_repository.dart';

final patientRegistrationRepositoryProvider = Provider<PatientRegistrationRepository>((ref) {
  return PatientRegistrationRepository();
});

class PatientRegistrationState {
  final bool isLoading;
  final bool isSuccess;
  final String? errorMessage;
  final Map<String, dynamic>? registeredData;

  const PatientRegistrationState({
    this.isLoading = false,
    this.isSuccess = false,
    this.errorMessage,
    this.registeredData,
  });

  PatientRegistrationState copyWith({
    bool? isLoading,
    bool? isSuccess,
    String? errorMessage,
    Map<String, dynamic>? registeredData,
  }) {
    return PatientRegistrationState(
      isLoading: isLoading ?? this.isLoading,
      isSuccess: isSuccess ?? this.isSuccess,
      errorMessage: errorMessage,
      registeredData: registeredData ?? this.registeredData,
    );
  }
}

final patientRegistrationControllerProvider =
    NotifierProvider<PatientRegistrationController, PatientRegistrationState>(
        PatientRegistrationController.new);

class PatientRegistrationController extends Notifier<PatientRegistrationState> {
  PatientRegistrationRepository get _repository =>
      ref.read(patientRegistrationRepositoryProvider);

  @override
  PatientRegistrationState build() {
    return const PatientRegistrationState();
  }

  Future<bool> register({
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
  }) async {
    // CA2: Validación de consentimiento
    if (!consentAccepted) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Debe aceptar el consentimiento informado y política de privacidad (Ley N° 29733).',
      );
      return false;
    }

    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      final result = await _repository.registerPatient(
        fullName: fullName,
        firstName: firstName,
        lastName: lastName,
        email: email,
        password: password,
        phone: phone,
        clinicId: clinicId,
        clinicName: clinicName,
        invitationCode: invitationCode,
        consentAccepted: consentAccepted,
      );

      state = state.copyWith(
        isLoading: false,
        isSuccess: true,
        registeredData: result,
      );
      return true;
    } on DioException catch (e) {
      String msg = 'Error al registrar la cuenta del paciente.';
      if (e.response?.statusCode == 409) {
        // CA3: Duplicidad -> "Correo ya registrado"
        msg = 'Correo ya registrado';
      } else if (e.response?.data is Map &&
          (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(isLoading: false, errorMessage: msg);
      return false;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  void reset() {
    state = const PatientRegistrationState();
  }
}
