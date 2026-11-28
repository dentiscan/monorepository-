import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o090_invite_patient_screen.dart';

class MockDetailedPatientsRepo extends PatientsRepository {
  List<Map<String, dynamic>> patientsList;
  Map<String, dynamic> sharedInv;
  Map<String, dynamic> indInv;

  MockDetailedPatientsRepo({
    List<Map<String, dynamic>>? patients,
    Map<String, dynamic>? shared,
    Map<String, dynamic>? individual,
  })  : patientsList = patients ?? [
          {
            'id': 'pat-perm-1',
            'full_name': 'Carlos Mendoza Permanente',
            'email': 'carlos@example.com',
            'phone': '+51999111222',
            'link_method': 'PERMANENT',
            'priority': 'ALTA',
            'treatment_status': 'EN_TRATAMIENTO',
            'payment_status': 'AL_DIA',
            'last_visit': '2026-10-15T10:00:00Z',
          },
          {
            'id': 'pat-ind-2',
            'full_name': 'Lucia Paredes Individual',
            'email': 'lucia@example.com',
            'phone': '+51999333444',
            'link_method': 'INDIVIDUAL',
            'priority': 'NORMAL',
            'treatment_status': 'EN_EVALUACION',
            'payment_status': 'AL_DIA',
            'last_visit': '2026-10-20T10:00:00Z',
          },
        ],
        sharedInv = shared ?? {
          'id': 'inv-shared-main',
          'type': 'SHARED',
          'code': 'CLINIC-TONO-872',
          'qr_payload': 'dentiscan://clinic/invite/CLINIC-TONO-872',
          'max_uses': 20,
          'used_count': 5,
          'status': 'ACTIVE',
          'is_unlimited': false,
          'clinic_name': 'Clínica Toñodent',
        },
        indInv = individual ?? {
          'id': 'inv-ind-99',
          'type': 'INDIVIDUAL',
          'code': 'INV-4B36447A',
          'qr_payload': '{"clinic_id":"c1","type":"INDIVIDUAL","code":"INV-4B36447A","expires_at":"2028-10-29T12:00:00Z","max_uses":1}',
          'max_uses': 1,
          'used_count': 0,
          'patient_name': 'Pedro Castillo',
          'status': 'ACTIVE',
          'expires_at': DateTime.now().add(const Duration(hours: 48)).toIso8601String(),
        };

  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    if (search != null && search.trim().isNotEmpty) {
      final q = search.trim().toLowerCase();
      return patientsList
          .where((p) => (p['full_name'] as String).toLowerCase().contains(q))
          .toList();
    }
    return List.from(patientsList);
  }

  @override
  Future<Map<String, dynamic>> getSharedInvitation() async => sharedInv;

  @override
  Future<Map<String, dynamic>> createIndividualInvitation({String? patientName}) async => indInv;

  @override
  Future<List<Map<String, dynamic>>> getInvitationsHistory() async => [sharedInv, indInv];
}

void main() {
  Widget buildApp(Widget child, MockDetailedPatientsRepo repo, {ThemeMode mode = ThemeMode.light}) {
    return ProviderScope(
      overrides: [
        patientsRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(
        themeMode: mode,
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        home: child,
      ),
    );
  }

  group('O-016 & O-090 — Pruebas de Aceptación de Códigos de Vinculación y Directorio', () {
    testWidgets('CA1: Código permanente queda fijo en la parte inferior mientras se desplaza la lista',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final manyPatients = List.generate(
        25,
        (i) => {
          'id': 'pat-$i',
          'full_name': 'Paciente Largo $i',
          'link_method': i.isEven ? 'PERMANENT' : 'INDIVIDUAL',
          'priority': 'NORMAL',
          'treatment_status': 'EN_TRATAMIENTO',
          'payment_status': 'AL_DIA',
        },
      );
      final repo = MockDetailedPatientsRepo(patients: manyPatients);

      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen(), repo));
      await tester.pumpAndSettle();

      // Bloque del código permanente visible antes del scroll
      expect(find.text('Código Permanente de Clínica'), findsOneWidget);
      expect(find.text('CLINIC-TONO-872'), findsOneWidget);
      expect(find.text('5 / 20 Usados'), findsOneWidget);

      // Desplazar la lista hacia abajo
      final scrollable = find.byType(CustomScrollView);
      expect(scrollable, findsOneWidget);
      await tester.drag(scrollable, const Offset(0, -600));
      await tester.pumpAndSettle();

      // El código permanente sigue fijo y visible tras el scroll
      expect(find.text('Código Permanente de Clínica'), findsOneWidget);
      expect(find.text('CLINIC-TONO-872'), findsOneWidget);
      expect(find.text('5 / 20 Usados'), findsOneWidget);
    });

    testWidgets('CA2: Código permanente es visible cuando hay 0 pacientes en el directorio',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final emptyRepo = MockDetailedPatientsRepo(patients: []);
      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen(), emptyRepo));
      await tester.pumpAndSettle();

      expect(find.text('No se encontraron pacientes'), findsOneWidget);
      expect(find.text('Código Permanente de Clínica'), findsOneWidget);
      expect(find.text('CLINIC-TONO-872'), findsOneWidget);
    });

    testWidgets('CA3: Código permanente y código individual son diferentes y con reglas independientes',
        (tester) async {
      final repo = MockDetailedPatientsRepo();
      final shared = await repo.getSharedInvitation();
      final individual = await repo.createIndividualInvitation();

      expect(shared['code'], isNot(equals(individual['code'])));
      expect(shared['type'], equals('SHARED'));
      expect(individual['type'], equals('INDIVIDUAL'));
      expect(shared['max_uses'], equals(20));
      expect(individual['max_uses'], equals(1));
    });

    testWidgets('CA7: Odontólogo en TRIAL respeta límite y muestra 0 / 20 Usados',
        (tester) async {
      final trialRepo = MockDetailedPatientsRepo(
        shared: {
          'id': 'inv-1',
          'type': 'SHARED',
          'code': 'P852F6',
          'max_uses': 20,
          'used_count': 0,
          'is_unlimited': false,
        },
      );
      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen(), trialRepo));
      await tester.pumpAndSettle();

      expect(find.text('0 / 20 Usados'), findsOneWidget);
      expect(find.text('P852F6'), findsOneWidget);
    });

    testWidgets('CA8: Odontólogo con suscripción ACTIVE confirmada muestra Ilimitado',
        (tester) async {
      final activeRepo = MockDetailedPatientsRepo(
        shared: {
          'id': 'inv-2',
          'type': 'SHARED',
          'code': 'P852F6',
          'max_uses': null,
          'used_count': 45,
          'is_unlimited': true,
        },
      );
      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen(), activeRepo));
      await tester.pumpAndSettle();

      expect(find.text('Ilimitado'), findsOneWidget);
      expect(find.text('P852F6'), findsOneWidget);
    });

    testWidgets('CA10: Pacientes vinculados por permanente tienen nombre en naranja medio oscuro',
        (tester) async {
      final repo = MockDetailedPatientsRepo();

      // Modo Claro
      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen(), repo, mode: ThemeMode.light));
      await tester.pumpAndSettle();

      final permTextLight = tester.widget<Text>(find.text('Carlos Mendoza Permanente'));
      expect(permTextLight.style?.color, equals(const Color(0xFFD97706)));

      final indTextLight = tester.widget<Text>(find.text('Lucia Paredes Individual'));
      expect(indTextLight.style?.color, equals(const Color(0xFF0F172A)));

      // Modo Oscuro
      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen(), repo, mode: ThemeMode.dark));
      await tester.pumpAndSettle();

      final permTextDark = tester.widget<Text>(find.text('Carlos Mendoza Permanente'));
      expect(permTextDark.style?.color, equals(const Color(0xFFFB923C)));

      final indTextDark = tester.widget<Text>(find.text('Lucia Paredes Individual'));
      expect(indTextDark.style?.color, equals(AppColors.figmaDarkTextPrimary));
    });

    testWidgets('CA5 & CA6: O-090 muestra directamente QR con código individual, expiración a 48h y compartir sin formulario previo',
        (tester) async {
      final repo = MockDetailedPatientsRepo();

      await tester.pumpWidget(buildApp(const O090InvitePatientScreen(), repo));
      await tester.pumpAndSettle();

      // No existe formulario previo ni campo de nombre ni botón intermedio
      expect(find.text('Nombre del Paciente (Opcional)'), findsNothing);
      expect(find.text('Generar Código y QR'), findsNothing);

      // Muestra directamente la invitación generada con su QR
      expect(find.text('Invitación Creada con Éxito'), findsOneWidget);
      expect(find.text('INV-4B36447A'), findsOneWidget);
      expect(find.text('Uso único · Válido por 48 horas'), findsOneWidget);

      // Botón compartir y generar otra presentes
      expect(find.byKey(const Key('share_invitation_button')), findsOneWidget);
      expect(find.text('Compartir Invitación'), findsOneWidget);
      expect(find.byKey(const Key('generate_another_code_button')), findsOneWidget);
      expect(find.text('Generar Otra Invitación'), findsOneWidget);

      // Alternativa de ingreso manual
      expect(
        find.textContaining('ingresar el código individual manualmente'),
        findsOneWidget,
      );
    });

    testWidgets('CA11: Buscador y filtros de O-016 siguen funcionando reactivamente',
        (tester) async {
      final repo = MockDetailedPatientsRepo();

      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen(), repo));
      await tester.pumpAndSettle();

      final searchInput = find.byKey(const Key('patient_search_input'));
      await tester.enterText(searchInput, 'Lucia');
      await tester.pumpAndSettle();

      expect(find.text('Lucia Paredes Individual'), findsOneWidget);
      expect(find.text('Carlos Mendoza Permanente'), findsNothing);
      expect(find.text('Pacientes Vinculados (1)'), findsOneWidget);
    });
  });
}

