import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/services/notification_service.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/auth/presentation/screens/o001_login_screen.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';

class MockAuthRepoForLinking extends AuthRepository {
  final bool isPatient;

  MockAuthRepoForLinking({this.isPatient = true});

  @override
  Future<Map<String, dynamic>> login(String email, String password) async {
    return {
      'access_token': 'mock_jwt_token_for_patient',
      'refresh_token': 'mock_refresh_token',
      'token_type': 'bearer',
      'user': {
        'id': 'user-pat-uuid-1111',
        'email': email,
        'role': isPatient ? 'PATIENT' : 'DENTIST',
        'status': 'ACTIVE',
      },
      'patient': {
        'id': 'patient-profile-uuid-2222',
        'full_name': 'Juan Pérez Paciente',
        'clinic_id': null,
        'clinic_name': null,
      },
    };
  }

  @override
  Future<Map<String, dynamic>> getCurrentUser() async {
    return {
      'user': {
        'id': 'user-pat-uuid-1111',
        'email': 'juan.perez@example.com',
        'role': isPatient ? 'PATIENT' : 'DENTIST',
        'status': 'ACTIVE',
      },
      'patient': {
        'id': 'patient-profile-uuid-2222',
        'full_name': 'Juan Pérez Paciente',
        'clinic_id': null,
        'clinic_name': null,
      },
    };
  }
}

class MockPatientsRepoForLinking extends PatientsRepository {
  int linkCalls = 0;
  String? lastCodeLinked;
  String responseStatus;
  int? simulateErrorCode;
  String? simulateErrorMessage;

  MockPatientsRepoForLinking({
    this.responseStatus = 'success',
    this.simulateErrorCode,
    this.simulateErrorMessage,
  });

  @override
  Future<Map<String, dynamic>> linkAuthenticatedPatient(String code) async {
    linkCalls++;
    lastCodeLinked = code;

    if (simulateErrorCode != null) {
      throw DioException(
        requestOptions: RequestOptions(path: '/api/v1/patients/me/link-invitation'),
        response: Response(
          requestOptions: RequestOptions(path: '/api/v1/patients/me/link-invitation'),
          statusCode: simulateErrorCode,
          data: {'detail': simulateErrorMessage ?? 'Error al vincular con la clínica'},
        ),
      );
    }

    return {
      'status': responseStatus,
      'message': responseStatus == 'already_linked'
          ? 'Ya te encuentras vinculado a esta clínica.'
          : '¡Te has vinculado exitosamente con Clínica Dental San Juan!',
      'clinic_id': 'clinic-uuid-9999',
      'clinic_name': 'Clínica Dental San Juan',
      'code_type': 'INDIVIDUAL',
    };
  }
}

Widget createTestWidget({
  required MockAuthRepoForLinking authRepo,
  required MockPatientsRepoForLinking patientsRepo,
  String? pendingCode,
  String? pendingClinicName,
}) {
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => O001LoginScreen(
          pendingInvitationCode: pendingCode,
          pendingClinicName: pendingClinicName,
        ),
      ),
      GoRoute(
        path: '/patient/dashboard',
        builder: (context, state) => const Scaffold(
          body: Center(child: Text('Patient Dashboard Screen')),
        ),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) => const Scaffold(
          body: Center(child: Text('Dentist Dashboard Screen')),
        ),
      ),
    ],
  );

  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(authRepo),
      patientsRepositoryProvider.overrideWithValue(patientsRepo),
    ],
    child: MaterialApp.router(
      routerConfig: router,
    ),
  );
}

void main() {
  group('Existing Patient Linking Flow (P-095 -> Login -> Confirmation -> Redeem)', () {
    testWidgets('1. Displays pending linking banner when pendingInvitationCode is passed', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        NotificationService().stopNotificationListener();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final authRepo = MockAuthRepoForLinking();
      final patientsRepo = MockPatientsRepoForLinking();

      await tester.pumpWidget(
        createTestWidget(
          authRepo: authRepo,
          patientsRepo: patientsRepo,
          pendingCode: 'INV-A1B2C3D4',
          pendingClinicName: 'Clínica Odontológica San Juan',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pending_invitation_banner')), findsOneWidget);
      expect(find.text('Vinculación Clínica Pendiente'), findsOneWidget);
      expect(find.textContaining('Clínica Odontológica San Juan'), findsOneWidget);
      expect(find.text('CORREO ELECTRÓNICO'), findsOneWidget);
    });

    testWidgets('2. Displays confirmation dialog after patient logs in with pending code', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        NotificationService().stopNotificationListener();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final authRepo = MockAuthRepoForLinking();
      final patientsRepo = MockPatientsRepoForLinking();

      await tester.pumpWidget(
        createTestWidget(
          authRepo: authRepo,
          patientsRepo: patientsRepo,
          pendingCode: 'INV-4B36447A',
          pendingClinicName: 'Dental Care Norte',
        ),
      );
      await tester.pumpAndSettle();

      // Ingresar credenciales
      await tester.enterText(find.byType(TextField).first, 'paciente.existente@gmail.com');
      await tester.enterText(find.byType(TextField).last, 'Password123!');
      await tester.ensureVisible(find.byType(ElevatedButton).first);
      await tester.tap(find.byType(ElevatedButton).first);
      await tester.pumpAndSettle();

      // Debe abrirse el diálogo de confirmación
      expect(find.text('Confirmar Vinculación'), findsOneWidget);
      expect(find.text('Dental Care Norte'), findsOneWidget);
      expect(find.text('Código: INV-4B36447A'), findsOneWidget);
      expect(find.byKey(const Key('cancel_clinic_link_button')), findsOneWidget);
      expect(find.byKey(const Key('confirm_clinic_link_button')), findsOneWidget);
    });

    testWidgets('3. Canceling in dialog does NOT consume code or call link endpoint', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        NotificationService().stopNotificationListener();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final authRepo = MockAuthRepoForLinking();
      final patientsRepo = MockPatientsRepoForLinking();

      await tester.pumpWidget(
        createTestWidget(
          authRepo: authRepo,
          patientsRepo: patientsRepo,
          pendingCode: 'INV-CANCEL-CODE',
          pendingClinicName: 'Dental Care Norte',
        ),
      );
      await tester.pumpAndSettle();

      // Login
      await tester.enterText(find.byType(TextField).first, 'paciente@example.com');
      await tester.enterText(find.byType(TextField).last, 'Password123!');
      await tester.ensureVisible(find.byType(ElevatedButton).first);
      await tester.tap(find.byType(ElevatedButton).first);
      await tester.pumpAndSettle();

      expect(find.text('Confirmar Vinculación'), findsOneWidget);

      // Tap 'Omitir por ahora'
      await tester.tap(find.byKey(const Key('cancel_clinic_link_button')));
      await tester.pumpAndSettle();

      // Diálogo se cierra, endpoint no se llamó, invitación NO consumida
      expect(find.text('Confirmar Vinculación'), findsNothing);
      expect(patientsRepo.linkCalls, 0);
      expect(patientsRepo.lastCodeLinked, isNull);
      expect(find.textContaining('Vinculación cancelada'), findsOneWidget);
      expect(find.text('Patient Dashboard Screen'), findsOneWidget);
    });

    testWidgets('4. Confirming calls link endpoint with correct code and succeeds', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        NotificationService().stopNotificationListener();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final authRepo = MockAuthRepoForLinking();
      final patientsRepo = MockPatientsRepoForLinking(responseStatus: 'success');

      await tester.pumpWidget(
        createTestWidget(
          authRepo: authRepo,
          patientsRepo: patientsRepo,
          pendingCode: 'INV-4B36447A',
          pendingClinicName: 'Dental Care Norte',
        ),
      );
      await tester.pumpAndSettle();

      // Login
      await tester.enterText(find.byType(TextField).first, 'paciente@example.com');
      await tester.enterText(find.byType(TextField).last, 'Password123!');
      await tester.ensureVisible(find.byType(ElevatedButton).first);
      await tester.tap(find.byType(ElevatedButton).first);
      await tester.pumpAndSettle();

      // Tap 'Vincularme'
      await tester.tap(find.byKey(const Key('confirm_clinic_link_button')));
      await tester.pumpAndSettle();

      // Diálogo cerrado, endpoint llamado con código limpio
      expect(patientsRepo.linkCalls, 1);
      expect(patientsRepo.lastCodeLinked, 'INV-4B36447A');
      expect(find.textContaining('¡Vinculación a la clínica completada con éxito!'), findsOneWidget);
      expect(find.text('Patient Dashboard Screen'), findsOneWidget);
    });

    testWidgets('5. Handles idempotent already_linked status without error', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        NotificationService().stopNotificationListener();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final authRepo = MockAuthRepoForLinking();
      final patientsRepo = MockPatientsRepoForLinking(responseStatus: 'already_linked');

      await tester.pumpWidget(
        createTestWidget(
          authRepo: authRepo,
          patientsRepo: patientsRepo,
          pendingCode: 'CLINIC-TONO-872',
          pendingClinicName: 'Dental Care Norte',
        ),
      );
      await tester.pumpAndSettle();

      // Login
      await tester.enterText(find.byType(TextField).first, 'paciente@example.com');
      await tester.enterText(find.byType(TextField).last, 'Password123!');
      await tester.ensureVisible(find.byType(ElevatedButton).first);
      await tester.tap(find.byType(ElevatedButton).first);
      await tester.pumpAndSettle();

      // Tap 'Vincularme'
      await tester.tap(find.byKey(const Key('confirm_clinic_link_button')));
      await tester.pumpAndSettle();

      expect(patientsRepo.linkCalls, 1);
      expect(find.textContaining('Ya estabas vinculado a esta clínica.'), findsOneWidget);
      expect(find.text('Patient Dashboard Screen'), findsOneWidget);
    });

    testWidgets('6. Shows clear error when linking fails due to conflict or expiration', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        NotificationService().stopNotificationListener();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final authRepo = MockAuthRepoForLinking();
      final patientsRepo = MockPatientsRepoForLinking(
        simulateErrorCode: 409,
        simulateErrorMessage: 'Ya perteneces a la clínica Dental Premier. No es posible sustituir tu vinculación.',
      );

      await tester.pumpWidget(
        createTestWidget(
          authRepo: authRepo,
          patientsRepo: patientsRepo,
          pendingCode: 'INV-CONFLICT',
          pendingClinicName: 'Dental Care Norte',
        ),
      );
      await tester.pumpAndSettle();

      // Login
      await tester.enterText(find.byType(TextField).first, 'paciente@example.com');
      await tester.enterText(find.byType(TextField).last, 'Password123!');
      await tester.ensureVisible(find.byType(ElevatedButton).first);
      await tester.tap(find.byType(ElevatedButton).first);
      await tester.pumpAndSettle();

      // Tap 'Vincularme'
      await tester.tap(find.byKey(const Key('confirm_clinic_link_button')));
      await tester.pumpAndSettle();

      // Diálogo permanece abierto mostrando el mensaje de error explícito del backend
      expect(find.text('Confirmar Vinculación'), findsOneWidget);
      expect(find.textContaining('Ya perteneces a la clínica Dental Premier'), findsOneWidget);
    });
  });
}
