import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/account/presentation/p031_patient_edit_profile_screen.dart';
import 'package:frontend/features/dashboard_patient/presentation/screens/p007_patient_dashboard_screen.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';

class MockAuthControllerSuccess extends AuthController {
  final AuthState _initial;
  MockAuthControllerSuccess(this._initial);

  @override
  AuthState build() => _initial;

  @override
  Future<Map<String, dynamic>> updatePatientProfile({
    String? firstName,
    String? lastName,
    String? fullName,
    String? phone,
  }) async {
    final effectiveFull = '$firstName $lastName'.trim();
    state = state.copyWith(
      userData: {
        'user': {'email': 'carlos.mendoza@dentiscan.pe'},
        'patient': {
          'first_name': firstName,
          'last_name': lastName,
          'full_name': effectiveFull,
          'phone': phone,
          'profile_photo_url': state.patientProfilePhotoUrl ?? '/api/v1/media/avatars/avatar_saved.png',
        },
      },
    );
    return {'success': true};
  }

  @override
  Future<Map<String, dynamic>> uploadPatientPhoto(String filePath) async {
    const photoUrl = '/api/v1/media/avatars/new_photo.png';
    final current = Map<String, dynamic>.from(state.userData ?? {});
    final pat = Map<String, dynamic>.from(current['patient'] as Map? ?? {});
    pat['profile_photo_url'] = photoUrl;
    current['patient'] = pat;
    state = state.copyWith(userData: current);
    return {'success': true, 'photoUrl': photoUrl};
  }

  @override
  Future<void> fetchProfile() async {}
}

class MockAuthControllerFailing extends AuthController {
  final AuthState _initial;
  MockAuthControllerFailing(this._initial);

  @override
  AuthState build() => _initial;

  @override
  Future<Map<String, dynamic>> updatePatientProfile({
    String? firstName,
    String? lastName,
    String? fullName,
    String? phone,
  }) async {
    return {'success': false, 'message': 'Error de conexión con el servidor'};
  }

  @override
  Future<Map<String, dynamic>> uploadPatientPhoto(String filePath) async {
    return {'success': false, 'message': '401 Unauthorized: Sesión expirada'};
  }
}

void main() {
  setUp(() async {
    await TokenStorage().savePatientDetailsLocal(
      firstName: 'Carlos Mendoza',
      lastName: 'Prado',
      phone: '+51999888777',
    );
    await TokenStorage().saveRememberedEmail('paciente.demo.2e00@dentiscan.pe');
    await TokenStorage().saveProfilePhotoLocal('/api/v1/media/avatars/persisted_avatar.png');
  });

  group('P-031 y P-007: Pruebas de Persistencia, Manejo de Errores y Ausencia de Fallbacks Falsos', () {
    testWidgets('1. P-031 guarda correctamente datos y emite SnackBar de éxito cuando backend responde OK', (tester) async {
      final initialAuthState = AuthState(
        isAuthenticated: true,
        userData: {
          'user': {'email': 'paciente.demo.2e00@dentiscan.pe'},
          'patient': {
            'first_name': 'Carlos Mendoza',
            'last_name': 'Prado',
            'full_name': 'Carlos Mendoza Prado',
            'phone': '+51999888777',
            'profile_photo_url': '/api/v1/media/avatars/persisted_avatar.png',
          },
        },
      );

      final controller = MockAuthControllerSuccess(initialAuthState);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => controller),
          ],
          child: const MaterialApp(
            home: P031PatientEditProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que los campos iniciales corresponden al usuario real
      expect(find.text('Carlos Mendoza'), findsOneWidget);
      expect(find.text('Prado'), findsOneWidget);
      expect(find.text('+51999888777'), findsOneWidget);

      // Pulsar guardar cambios
      final saveBtn = find.text('Guardar Cambios');
      expect(saveBtn, findsOneWidget);
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Verificar SnackBar de éxito
      expect(find.text('Perfil actualizado correctamente'), findsOneWidget);
    });

    testWidgets('2. P-031 maneja error real del backend sin emitir falso éxito', (tester) async {
      final initialAuthState = AuthState(
        isAuthenticated: true,
        userData: {
          'user': {'email': 'paciente.demo.2e00@dentiscan.pe'},
          'patient': {
            'first_name': 'Carlos Mendoza',
            'last_name': 'Prado',
            'full_name': 'Carlos Mendoza Prado',
            'phone': '+51999888777',
          },
        },
      );

      final controller = MockAuthControllerFailing(initialAuthState);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => controller),
          ],
          child: const MaterialApp(
            home: P031PatientEditProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar guardar cambios
      final saveBtn = find.text('Guardar Cambios');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Verificar que NO muestra 'Perfil actualizado correctamente'
      expect(find.text('Perfil actualizado correctamente'), findsNothing);
      // Verificar que muestra el mensaje de error real del backend
      expect(find.text('Error de conexión con el servidor'), findsOneWidget);
    });

    testWidgets('3. P-007 Tab 4 (Mis Ajustes) no muestra cadenas genéricas arbitrarias', (tester) async {
      final initialAuthState = AuthState(
        isAuthenticated: true,
        userData: {
          'user': {'email': 'carlos.mendoza@dentiscan.pe'},
          'patient': {
            'first_name': 'Carlos Mendoza',
            'last_name': 'Prado',
            'full_name': 'Carlos Mendoza Prado',
            'phone': '+51999888777',
            'profile_photo_url': '/api/v1/media/avatars/persisted_avatar.png',
          },
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => MockAuthControllerSuccess(initialAuthState)),
            patientDashboardControllerProvider.overrideWith(() => PatientDashboardController()),
          ],
          child: const MaterialApp(
            home: P007PatientDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Cambiar al tab 4 (Ajustes)
      final ajustesTab = find.text('Ajustes');
      expect(ajustesTab, findsOneWidget);
      await tester.tap(ajustesTab);
      await tester.pumpAndSettle();

      // Verificar datos reales
      expect(find.text('Carlos Mendoza Prado'), findsNWidgets(2)); // Bloque superior y tarjeta
      expect(find.text('carlos.mendoza@dentiscan.pe'), findsOneWidget);
      expect(find.text('+51999888777'), findsOneWidget);

      // Confirmar que NUNCA aparecen las cadenas genéricas de fallback
      expect(find.text('paciente@dentiscan.pe'), findsNothing);
      expect(find.text('+51 987 654 321'), findsNothing);
      expect(find.text('Paciente'), findsNothing);
    });
  });
}
