import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/registration/domain/registration_state.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';
import 'package:frontend/features/registration/data/registration_repository.dart';
import 'package:dio/dio.dart';

class MockRegistrationRepository implements RegistrationRepository {
  int registerCalls = 0;
  int getSagaCalls = 0;
  DioException? errorToThrow;
  Map<String, dynamic>? successResponse;
  Map<String, dynamic>? sagaStatusResponse;

  @override
  Future<Map<String, dynamic>> registerDentist(RegistrationState state) async {
    registerCalls++;
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    return successResponse ?? {'status': 'success', 'subscription': {'months_remaining': 6}};
  }

  @override
  Future<Map<String, dynamic>> getSagaStatus(String idempotencyKey) async {
    getSagaCalls++;
    return sagaStatusResponse ?? {'status': 'FAILED'};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('HU0002 Frontend Validation & Safe Error Handling Tests', () {
    test('1. Short password (< 8 chars) is rejected with clear message', () async {
      final mockRepo = MockRegistrationRepository();
      final container = ProviderContainer(
        overrides: [
          registrationRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(registrationControllerProvider.notifier);

      controller.updateFullName('Dr. Juan Pérez');
      controller.updateCopNumber('12345');
      controller.updateClinicName('Clínica Dental');
      controller.updateClinicAddress('Av. Central 123');
      controller.confirmLocation(-9.93, -76.24);
      controller.toggleConsent(true);
      controller.updateEmail('juan@dentiscan.pe');
      controller.updatePassword('102455'); // Only 6 chars!

      final res = await controller.submitRegistration();

      expect(res['status'], 'error');
      expect(res['field'], 'password');
      expect(res['message'], contains('al menos 8 caracteres'));
      expect(container.read(registrationControllerProvider).passwordError, contains('al menos 8 caracteres'));
      expect(mockRepo.registerCalls, 0); // Blocked before calling network
    });

    test('2. Single word name is rejected with clear message', () async {
      final mockRepo = MockRegistrationRepository();
      final container = ProviderContainer(
        overrides: [
          registrationRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(registrationControllerProvider.notifier);

      controller.updateFullName('Juan');
      controller.updateCopNumber('12345');
      controller.updateClinicName('Clínica Dental');
      controller.updateClinicAddress('Av. Central 123');
      controller.confirmLocation(-9.93, -76.24);
      controller.toggleConsent(true);
      controller.updateEmail('juan@dentiscan.pe');
      controller.updatePassword('Password123!');

      final res = await controller.submitRegistration();

      expect(res['status'], 'error');
      expect(res['field'], 'full_name');
      expect(res['message'], contains('al menos un apellido'));
      expect(container.read(registrationControllerProvider).nameError, contains('al menos un apellido'));
      expect(mockRepo.registerCalls, 0);
    });

    test('3. COP with fewer than 4 digits is rejected with clear message', () async {
      final mockRepo = MockRegistrationRepository();
      final container = ProviderContainer(
        overrides: [
          registrationRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(registrationControllerProvider.notifier);

      controller.updateFullName('Dr. Juan Pérez');
      controller.updateCopNumber('12'); // Only 2 digits!
      controller.updateClinicName('Clínica Dental');
      controller.updateClinicAddress('Av. Central 123');
      controller.confirmLocation(-9.93, -76.24);
      controller.toggleConsent(true);
      controller.updateEmail('juan@dentiscan.pe');
      controller.updatePassword('Password123!');

      final res = await controller.submitRegistration();

      expect(res['status'], 'cop_error');
      expect(res['field'], 'cop');
      expect(res['message'], contains('entre 4 y 6 dígitos'));
      expect(container.read(registrationControllerProvider).copError, contains('entre 4 y 6 dígitos'));
      expect(mockRepo.registerCalls, 0);
    });

    test('4. HTTP 500 from server shows friendly safe message without crash', () async {
      final mockRepo = MockRegistrationRepository();
      mockRepo.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/v1/registration/dentist'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/registration/dentist'),
          statusCode: 500,
          statusMessage: 'Internal Server Error',
        ),
        type: DioExceptionType.badResponse,
      );

      final container = ProviderContainer(
        overrides: [
          registrationRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(registrationControllerProvider.notifier);
      controller.updateFullName('Dr. Juan Pérez');
      controller.updateCopNumber('12345');
      controller.updateClinicName('Clínica Dental');
      controller.updateClinicAddress('Av. Central 123');
      controller.confirmLocation(-9.93, -76.24);
      controller.toggleConsent(true);
      controller.updateEmail('juan@dentiscan.pe');
      controller.updatePassword('Password123!');

      final res = await controller.submitRegistration();

      expect(res['status'], 'error');
      expect(
        res['message'],
        'No pudimos completar tu registro. Inténtalo nuevamente o verifica tus datos.',
      );
      expect(
        container.read(registrationControllerProvider).generalError,
        'No pudimos completar tu registro. Inténtalo nuevamente o verifica tus datos.',
      );
      // Verify form data remains intact
      expect(container.read(registrationControllerProvider).fullName, 'Dr. Juan Pérez');
      expect(container.read(registrationControllerProvider).copNumber, '12345');
      expect(container.read(registrationControllerProvider).email, 'juan@dentiscan.pe');
    });

    test('5. Identical form submission reuses idempotencyKey', () async {
      final mockRepo = MockRegistrationRepository();
      mockRepo.errorToThrow = DioException(
        requestOptions: RequestOptions(path: '/api/v1/registration/dentist'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/registration/dentist'),
          statusCode: 503,
        ),
        type: DioExceptionType.badResponse,
      );

      final container = ProviderContainer(
        overrides: [
          registrationRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(registrationControllerProvider.notifier);
      controller.updateFullName('Dr. Juan Pérez');
      controller.updateCopNumber('12345');
      controller.updateClinicName('Clínica Dental');
      controller.updateClinicAddress('Av. Central 123');
      controller.confirmLocation(-9.93, -76.24);
      controller.toggleConsent(true);
      controller.updateEmail('juan@dentiscan.pe');
      controller.updatePassword('Password123!');

      await controller.submitRegistration();
      final key1 = container.read(registrationControllerProvider).idempotencyKey;
      expect(key1.isNotEmpty, true);

      // Re-submit without modifying form
      await controller.submitRegistration();
      final key2 = container.read(registrationControllerProvider).idempotencyKey;

      expect(key2, equals(key1)); // Idempotency key reused!

      // Modify form
      controller.updateClinicName('Nueva Clínica Sonrisas');
      await controller.submitRegistration();
      final key3 = container.read(registrationControllerProvider).idempotencyKey;

      expect(key3, isNot(equals(key1))); // New idempotency key generated!
    });
  });
}
