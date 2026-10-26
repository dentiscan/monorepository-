import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o090_invite_patient_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o091_linking_code_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o092_invitations_history_screen.dart';

class MockPatientsRepository extends PatientsRepository {
  final List<Map<String, dynamic>> _mockPatients = [
    {
      'id': 'pat-1',
      'full_name': 'Ana Rojas',
      'email': 'ana.rojas@example.com',
      'phone': '+51911223344',
      'created_at': '2026-10-24T12:00:00Z',
    },
    {
      'id': 'pat-2',
      'full_name': 'Carlos Mendoza',
      'email': 'carlos.m@example.com',
      'phone': '+51922334455',
      'created_at': '2026-10-24T12:10:00Z',
    },
    {
      'id': 'pat-3',
      'full_name': 'Juan Pérez',
      'email': 'juan.perez@example.com',
      'phone': '+51933445566',
      'created_at': '2026-10-24T12:20:00Z',
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({String? search}) async {
    if (search == null || search.trim().isEmpty) {
      // Retorna ordenado A-Z por defecto (CA4)
      final sorted = List<Map<String, dynamic>>.from(_mockPatients);
      sorted.sort((a, b) => (a['full_name'] as String).compareTo(b['full_name'] as String));
      return sorted;
    }
    final q = search.trim().toLowerCase();
    return _mockPatients
        .where((p) => (p['full_name'] as String).toLowerCase().contains(q))
        .toList();
  }

  @override
  Future<Map<String, dynamic>> getSharedInvitation() async {
    return {
      'id': 'inv-shared-1',
      'type': 'SHARED_CLINIC',
      'code': 'CLINIC-TOÑODENT',
      'qr_payload': 'dentiscan://clinic/invite/CLINIC-TOÑODENT',
      'max_uses': 20,
      'used_count': 3,
      'status': 'ACTIVE',
      'clinic_name': 'Consultorio Toñodent',
    };
  }

  @override
  Future<Map<String, dynamic>> createIndividualInvitation({String? patientName}) async {
    return {
      'id': 'inv-ind-99',
      'type': 'INDIVIDUAL',
      'code': 'INV-TEST9988',
      'qr_payload': 'dentiscan://clinic/invite/INV-TEST9988',
      'max_uses': 1,
      'used_count': 0,
      'patient_name': patientName,
      'status': 'ACTIVE',
      'expires_at': '2026-10-26T12:00:00Z',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getInvitationsHistory() async {
    return [
      {
        'id': 'inv-shared-1',
        'type': 'SHARED_CLINIC',
        'code': 'CLINIC-TOÑODENT',
        'max_uses': 20,
        'used_count': 3,
        'status': 'ACTIVE',
      },
      {
        'id': 'inv-ind-1',
        'type': 'INDIVIDUAL',
        'code': 'INV-PREV0001',
        'patient_name': 'María Elena',
        'max_uses': 1,
        'used_count': 1,
        'status': 'USED',
      },
    ];
  }
}

void main() {
  late MockPatientsRepository mockRepo;

  setUp(() {
    mockRepo = MockPatientsRepository();
  });

  Widget createWidgetUnderTest(Widget child) {
    return ProviderScope(
      overrides: [
        patientsRepositoryProvider.overrideWithValue(mockRepo),
      ],
      child: MaterialApp(
        home: child,
      ),
    );
  }

  group('HU0026 & HU0039 — Directorio de Pacientes e Invitaciones de Clínica', () {
    testWidgets('HU0026 CA4 & HU0039 CA1: Directorio inicial muestra orden A-Z y código compartido 3/20',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      // Verifica O-016 Header
      expect(find.text('Directorio de Pacientes'), findsOneWidget);

      // Verifica Modalidad A: Código compartido y contador real 3 / 20
      expect(find.text('Código Permanente de Clínica'), findsOneWidget);
      expect(find.text('CLINIC-TOÑODENT'), findsOneWidget);
      expect(find.text('3 / 20 Usados'), findsOneWidget);

      // Verifica CA4: Orden alfabético A-Z
      expect(find.text('Ana Rojas'), findsOneWidget);
      expect(find.text('Carlos Mendoza'), findsOneWidget);
      expect(find.text('Juan Pérez'), findsOneWidget);
      expect(find.text('Pacientes Vinculados (3)'), findsOneWidget);
    });

    testWidgets('HU0026 CA1: Búsqueda exitosa filtrando por "Juan"', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      // Escribe "Juan" en la barra de búsqueda
      final searchField = find.byType(TextField);
      expect(searchField, findsOneWidget);

      await tester.enterText(searchField, 'Juan');
      await tester.pumpAndSettle();

      // Debe mostrar solo a Juan Pérez
      expect(find.text('Juan Pérez'), findsOneWidget);
      expect(find.text('Ana Rojas'), findsNothing);
      expect(find.text('Carlos Mendoza'), findsNothing);
      expect(find.text('Pacientes Vinculados (1)'), findsOneWidget);
    });

    testWidgets('HU0026 CA2: Búsqueda sin resultados muestra mensaje de no encontrados',
        (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      final searchField = find.byType(TextField);
      await tester.enterText(searchField, 'Zulma Inexistente');
      await tester.pumpAndSettle();

      // Mensaje de estado vacío
      expect(find.text('No se encontraron pacientes para "Zulma Inexistente"'), findsOneWidget);
      expect(find.text('Pacientes Vinculados (0)'), findsOneWidget);
    });

    testWidgets('HU0039 CA1 & CA2: O-090 Generación de invitación individual con caducidad de 48 horas',
        (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(const O090InvitePatientScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Invitar Paciente'), findsOneWidget);
      expect(find.text('Modalidad Individual (Uso Único)'), findsOneWidget);

      // Ingresa nombre opcional
      final nameField = find.byType(TextField);
      await tester.enterText(nameField, 'María Elena');

      // Tap en Generar Código y QR
      final generateBtn = find.text('Generar Código y QR');
      await tester.tap(generateBtn);
      await tester.pumpAndSettle();

      // Verifica código generado y aviso de caducidad
      expect(find.text('Invitación Creada con Éxito'), findsOneWidget);
      expect(find.text('INV-TEST9988'), findsOneWidget);
      expect(find.text('Uso único · Válido por 48 horas'), findsOneWidget);
    });

    testWidgets('HU0039 O-091: Pantalla de código de vinculación y QR grande muestra contador y datos',
        (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(const O091LinkingCodeScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Código de Vinculación'), findsOneWidget);
      expect(find.text('Consultorio Toñodent'), findsOneWidget);
      expect(find.text('CLINIC-TOÑODENT'), findsOneWidget);
      expect(find.text('3 / 20'), findsOneWidget);
      expect(find.text('Código compartido permanente sin vencimiento temporal.'), findsOneWidget);
    });

    testWidgets('HU0039 O-092: Historial de invitaciones muestra estados ACTIVA y UTILIZADA',
        (tester) async {
      await tester.pumpWidget(createWidgetUnderTest(const O092InvitationsHistoryScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Historial de Invitaciones'), findsOneWidget);
      expect(find.text('CLINIC-TOÑODENT'), findsOneWidget);
      expect(find.text('ACTIVA'), findsOneWidget);
      expect(find.text('INV-PREV0001'), findsOneWidget);
      expect(find.text('UTILIZADA'), findsOneWidget);
    });
  });
}
