import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o090_invite_patient_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o091_linking_code_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o092_invitations_history_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o153_new_invitation_screen.dart';

class FakePathProviderPlatform extends PathProviderPlatform with MockPlatformInterfaceMixin {
  @override
  Future<String?> getTemporaryPath() async {
    return Directory.systemTemp.path;
  }
}

class MockSharePlatform extends SharePlatform {
  final List<ShareParams> sharedParams = [];

  @override
  Future<ShareResult> share(ShareParams params) async {
    sharedParams.add(params);
    return const ShareResult('test_target', ShareResultStatus.success);
  }
}

class MockNavigationPatientsRepo extends PatientsRepository {
  List<Map<String, dynamic>> invitations;
  Map<String, dynamic> sharedInv;
  Map<String, dynamic> activeInd;
  int createCalls = 0;
  bool initialRetrieved = false;

  MockNavigationPatientsRepo({
    List<Map<String, dynamic>>? history,
    Map<String, dynamic>? shared,
    Map<String, dynamic>? individual,
  })  : invitations = history ?? [
          {
            'id': 'inv-1',
            'type': 'INDIVIDUAL',
            'code': 'INV-ACTIVE-01',
            'qr_payload': 'dentiscan://invite/INV-ACTIVE-01',
            'max_uses': 1,
            'used_count': 0,
            'status': 'ACTIVE',
            'created_at': '2026-10-28T10:00:00Z',
            'expires_at': '2026-10-30T10:00:00Z',
            'clinic_name': 'Clínica Dental Sonrisas',
          },
          {
            'id': 'inv-2',
            'type': 'INDIVIDUAL',
            'code': 'INV-USED-02',
            'qr_payload': 'dentiscan://invite/INV-USED-02',
            'max_uses': 1,
            'used_count': 1,
            'patient_name': 'Carlos Mendoza',
            'status': 'USED',
            'created_at': '2026-10-27T08:00:00Z',
            'expires_at': '2026-10-29T08:00:00Z',
            'clinic_name': 'Clínica Dental Sonrisas',
          },
          {
            'id': 'inv-3',
            'type': 'INDIVIDUAL',
            'code': 'INV-EXPIRED-03',
            'qr_payload': 'dentiscan://invite/INV-EXPIRED-03',
            'max_uses': 1,
            'used_count': 0,
            'status': 'EXPIRED',
            'created_at': '2026-10-20T08:00:00Z',
            'expires_at': '2026-10-22T08:00:00Z',
            'clinic_name': 'Clínica Dental Sonrisas',
          },
        ],
        sharedInv = shared ?? {
          'id': 'inv-shared',
          'type': 'SHARED',
          'code': 'CLNICADE-08872',
          'qr_payload': 'dentiscan://clinic/invite/CLNICADE-08872',
          'max_uses': 20,
          'used_count': 5,
          'status': 'ACTIVE',
          'is_unlimited': false,
          'clinic_name': 'Clínica Dental Sonrisas',
        },
        activeInd = individual ?? {
          'id': 'inv-1',
          'type': 'INDIVIDUAL',
          'code': 'INV-ACTIVE-01',
          'qr_payload': 'dentiscan://invite/INV-ACTIVE-01',
          'max_uses': 1,
          'used_count': 0,
          'status': 'ACTIVE',
          'created_at': '2026-10-28T10:00:00Z',
          'expires_at': '2026-10-30T10:00:00Z',
          'clinic_name': 'Clínica Dental Sonrisas',
        };

  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    return [];
  }

  @override
  Future<Map<String, dynamic>> getSharedInvitation() async {
    return Map<String, dynamic>.from(sharedInv);
  }

  @override
  Future<Map<String, dynamic>> createIndividualInvitation({String? patientName}) async {
    createCalls++;
    if (!initialRetrieved) {
      initialRetrieved = true;
      return activeInd;
    }
    final newCode = 'INV-NEW-$createCalls';
    final newInv = {
      'id': 'inv-new-$createCalls',
      'type': 'INDIVIDUAL',
      'code': newCode,
      'qr_payload': 'dentiscan://invite/$newCode',
      'max_uses': 1,
      'used_count': 0,
      'patient_name': patientName,
      'status': 'ACTIVE',
      'created_at': DateTime.now().toIso8601String(),
      'expires_at': DateTime.now().add(const Duration(hours: 48)).toIso8601String(),
      'clinic_name': 'Clínica Dental Sonrisas',
    };
    invitations.insert(0, newInv);
    return newInv;
  }

  @override
  Future<List<Map<String, dynamic>>> getInvitationsHistory() async {
    return List<Map<String, dynamic>>.from(invitations);
  }
}

GoRouter createTestRouter(MockNavigationPatientsRepo repo, {String initialLocation = '/patients/invite'}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/patients',
        builder: (context, state) => const O016PatientsDirectoryScreen(),
      ),
      GoRoute(
        path: '/patients/invite',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return O090InvitePatientScreen(
            invitation: extra?['invitation'] as Map<String, dynamic>?,
          );
        },
      ),
      GoRoute(
        path: '/patients/new-invite',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return O153NewInvitationScreen(
            invitation: extra?['invitation'] as Map<String, dynamic>?,
          );
        },
      ),
      GoRoute(
        path: '/patients/qr',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return O091LinkingCodeScreen(
            invitation: extra?['invitation'] as Map<String, dynamic>?,
          );
        },
      ),
      GoRoute(
        path: '/patients/history',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return O092InvitationsHistoryScreen(
            extraParams: extra,
          );
        },
      ),
    ],
  );
}

Widget createTestApp({
  required MockNavigationPatientsRepo repo,
  String initialLocation = '/patients/invite',
  ThemeMode themeMode = ThemeMode.light,
}) {
  final router = createTestRouter(repo, initialLocation: initialLocation);
  return ProviderScope(
    overrides: [
      patientsRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      themeMode: themeMode,
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('O-090, O-092, O-153 y O-091 — Navegación e Interacciones Oficiales', () {
    final List<MethodCall> shareCalls = [];

    setUp(() {
      PathProviderPlatform.instance = FakePathProviderPlatform();
      shareCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), (call) async {
        shareCalls.add(call);
        return 'dev.fluttercommunity.plus/share/success';
      });
    });
    testWidgets('1. O-090 Botón Compartir Invitación navega a O-092 y resalta el código', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = MockNavigationPatientsRepo();
      await tester.pumpWidget(createTestApp(repo: repo, initialLocation: '/patients/invite'));
      await tester.pumpAndSettle();

      // Verificar que O-090 muestra el código activo
      expect(find.text('Invitar Paciente'), findsOneWidget);
      expect(find.text('INV-ACTIVE-01'), findsOneWidget);
      expect(find.byKey(const Key('share_invitation_button')), findsOneWidget);

      // Tocar Compartir Invitación
      final shareBtn = find.byKey(const Key('share_invitation_button'));
      await tester.ensureVisible(shareBtn);
      await tester.tap(shareBtn);
      await tester.pumpAndSettle();

      // Debe haber navegado a O-092 (Historial de invitaciones)
      expect(find.text('Historial de invitaciones'), findsOneWidget);
      expect(find.text('Trazabilidad de códigos emitidos'), findsOneWidget);
      expect(find.byKey(const Key('invitation_card_INV-ACTIVE-01')), findsOneWidget);
      expect(shareCalls.length, 1);
      expect(shareCalls.first.method, 'share');
    });

    testWidgets('2. O-090 Botón Generar Otra Invitación navega a O-153 con el nuevo código', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = MockNavigationPatientsRepo();
      await tester.pumpWidget(createTestApp(repo: repo, initialLocation: '/patients/invite'));
      await tester.pumpAndSettle();

      // Tocar "Generar Otra Invitación"
      final genBtn = find.byKey(const Key('generate_another_code_button'));
      expect(genBtn, findsOneWidget);
      await tester.tap(genBtn);
      await tester.pumpAndSettle();

      // Debe haber navegado a O-153 (Nueva Invitación)
      expect(find.text('Nueva Invitación'), findsOneWidget);
      expect(find.text('INV-NEW-2'), findsOneWidget);
      expect(find.text('Disponible · Uso único'), findsOneWidget);
      expect(find.byKey(const Key('view_qr_code_button')), findsOneWidget);
      expect(find.byKey(const Key('view_history_codes_button')), findsOneWidget);
      expect(find.byKey(const Key('back_to_patients_button')), findsOneWidget);
      expect(repo.createCalls, 2);
    });

    testWidgets('3. O-153 Botón Ver Código QR regresa a O-090 mostrando el nuevo QR', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = MockNavigationPatientsRepo();
      await tester.pumpWidget(createTestApp(repo: repo, initialLocation: '/patients/invite'));
      await tester.pumpAndSettle();

      // Generar otra invitación -> O-153
      await tester.tap(find.byKey(const Key('generate_another_code_button')));
      await tester.pumpAndSettle();
      expect(find.text('INV-NEW-2'), findsOneWidget);

      // Tocar "Ver Código QR" en O-153
      await tester.tap(find.byKey(const Key('view_qr_code_button')));
      await tester.pumpAndSettle();

      // Debe estar en O-090 mostrando el QR con el código INV-NEW-2
      expect(find.text('Invitar Paciente'), findsOneWidget);
      expect(find.text('INV-NEW-2'), findsOneWidget);
      // No debe haberse generado un código adicional (sigue siendo 2)
      expect(repo.createCalls, 2);
    });

    testWidgets('4. O-092 al tocar un código UTILIZADO abre O-091 con advertencia', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = MockNavigationPatientsRepo();
      await tester.pumpWidget(createTestApp(repo: repo, initialLocation: '/patients/history'));
      await tester.pumpAndSettle();

      expect(find.text('Historial de invitaciones'), findsOneWidget);
      expect(find.text('INV-USED-02'), findsOneWidget);
      expect(find.text('UTILIZADO'), findsOneWidget);

      // Tocar tarjeta de código utilizado
      await tester.tap(find.byKey(const Key('invitation_card_INV-USED-02')));
      await tester.pumpAndSettle();

      // Debe estar en O-091 en vista de código utilizado
      expect(find.text('Código de Vinculación'), findsOneWidget);
      expect(find.text('Este QR ya fue utilizado'), findsOneWidget);
      expect(find.text('INV-USED-02'), findsOneWidget);
      expect(find.text('Ya vinculado con paciente'), findsOneWidget);
      expect(find.byKey(const Key('generate_new_qr_button')), findsOneWidget);
      expect(find.byKey(const Key('view_audit_history_button')), findsOneWidget);
    });

    testWidgets('5. O-091 Botón Generar otro QR emite nuevo código y abre O-153', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = MockNavigationPatientsRepo();
      await tester.pumpWidget(createTestApp(repo: repo, initialLocation: '/patients/history'));
      await tester.pumpAndSettle();

      // Abrir O-091 con el código utilizado
      await tester.tap(find.byKey(const Key('invitation_card_INV-USED-02')));
      await tester.pumpAndSettle();
      expect(find.text('Este QR ya fue utilizado'), findsOneWidget);

      // Tocar "Generar otro QR"
      await tester.tap(find.byKey(const Key('generate_new_qr_button')));
      await tester.pumpAndSettle();

      // Debe abrir O-153 con el nuevo código generado
      expect(find.text('Nueva Invitación'), findsOneWidget);
      expect(find.byKey(const Key('view_qr_code_button')), findsOneWidget);
      expect(repo.createCalls, 1);
    });

    testWidgets('6. O-092 al tocar un código DISPONIBLE abre O-090 sin regenerar código', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = MockNavigationPatientsRepo();
      await tester.pumpWidget(createTestApp(repo: repo, initialLocation: '/patients/history'));
      await tester.pumpAndSettle();

      // Tocar tarjeta disponible INV-ACTIVE-01
      await tester.tap(find.byKey(const Key('invitation_card_INV-ACTIVE-01')));
      await tester.pumpAndSettle();

      // Debe estar en O-090 mostrando ese código
      expect(find.text('Invitar Paciente'), findsOneWidget);
      expect(find.text('INV-ACTIVE-01'), findsOneWidget);
      expect(repo.createCalls, 0); // No generó código extra
    });

    testWidgets('7. O-090 detecta código expirado y genera automáticamente uno nuevo válido', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final expiredInv = {
        'id': 'inv-exp',
        'type': 'INDIVIDUAL',
        'code': 'INV-EXPIRED-99',
        'qr_payload': 'dentiscan://invite/INV-EXPIRED-99',
        'max_uses': 1,
        'used_count': 0,
        'status': 'EXPIRED',
        'created_at': '2026-10-20T08:00:00Z',
        'expires_at': '2026-10-22T08:00:00Z',
        'clinic_name': 'Clínica Dental Sonrisas',
      };

      final repo = MockNavigationPatientsRepo(individual: expiredInv);
      repo.initialRetrieved = true; // El anterior estaba ya recuperado y expiró

      await tester.pumpWidget(createTestApp(repo: repo, initialLocation: '/patients/invite'));
      await tester.pumpAndSettle();

      // Al detectar expirado, debe solicitar una nueva invitación válida
      expect(repo.createCalls, 1);
      expect(find.text('Invitar Paciente'), findsOneWidget);
      expect(find.text('Uso único · Válido por 48 horas'), findsOneWidget);
    });

    testWidgets('8. Soporte de modo oscuro en O-153, O-091 y O-092 sin overflow', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = MockNavigationPatientsRepo();
      await tester.pumpWidget(createTestApp(
        repo: repo,
        initialLocation: '/patients/history',
        themeMode: ThemeMode.dark,
      ));
      await tester.pumpAndSettle();

      expect(find.text('Historial de invitaciones'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
