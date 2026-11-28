import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';

class DynamicTagsMockPatientsRepository extends PatientsRepository {
  final List<Map<String, dynamic>> mockPatients = [
    {
      'id': 'pat-inactive',
      'full_name': 'Ana Silva',
      'email': 'ana.silva@example.com',
      'phone': '+51911223344',
      'last_visit': null,
      'treatment_status': 'INACTIVO',
      'priority': 'SIN_PRIORIDAD',
      'severity': 'SIN_EVALUACION',
      'payment_status': 'SIN_PAGOS',
      'link_method': 'INDIVIDUAL',
    },
    {
      'id': 'pat-in-treatment',
      'full_name': 'Carlos Méndez',
      'email': 'carlos.m@example.com',
      'phone': '+51922334455',
      'last_visit': '2026-11-01T10:00:00Z',
      'treatment_status': 'EN_TRATAMIENTO',
      'priority': 'ALTA',
      'severity': 'D3_SEVERO',
      'payment_status': 'AL_DIA',
      'link_method': 'PERMANENT',
    },
    {
      'id': 'pat-requires-xray',
      'full_name': 'David Quispe',
      'email': 'david.q@example.com',
      'phone': '+51933445566',
      'last_visit': '2026-10-15T15:30:00Z',
      'treatment_status': 'REQUIERE_RADIOGRAFIA',
      'priority': 'MEDIA',
      'severity': 'D2_MODERADO',
      'payment_status': 'DEUDA',
      'link_method': 'INDIVIDUAL',
    },
    {
      'id': 'pat-completed',
      'full_name': 'Elena Ramos',
      'email': 'elena.r@example.com',
      'phone': '+51944556677',
      'last_visit': '2026-10-28T09:00:00Z',
      'treatment_status': 'COMPLETADO',
      'priority': 'BAJA',
      'severity': 'D1_LEVE',
      'payment_status': 'PAGADO',
      'link_method': 'PERMANENT',
    },
    {
      'id': 'pat-critical',
      'full_name': 'Fernando Vega',
      'email': 'fernando.v@example.com',
      'phone': '+51955667788',
      'last_visit': '2026-11-05T14:00:00Z',
      'treatment_status': 'EN_TRATAMIENTO',
      'priority': 'ALTA',
      'severity': 'D4_CRITICO',
      'payment_status': 'DEUDA',
      'link_method': 'INDIVIDUAL',
    },
  ];

  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    var result = List<Map<String, dynamic>>.from(mockPatients);

    if (search != null && search.trim().isNotEmpty) {
      final q = search.trim().toLowerCase();
      result = result
          .where((p) => (p['full_name'] as String).toLowerCase().contains(q))
          .toList();
    }
    if (treatmentStatus != null && treatmentStatus.isNotEmpty) {
      result = result
          .where((p) => (p['treatment_status'] as String).toUpperCase() == treatmentStatus.toUpperCase())
          .toList();
    }
    if (paymentStatus != null && paymentStatus.isNotEmpty) {
      result = result
          .where((p) => (p['payment_status'] as String).toUpperCase() == paymentStatus.toUpperCase())
          .toList();
    }
    if (priority != null && priority.isNotEmpty) {
      result = result
          .where((p) => (p['priority'] as String).toUpperCase() == priority.toUpperCase())
          .toList();
    }

    return result;
  }

  @override
  Future<Map<String, dynamic>> getSharedInvitation() async {
    return {
      'id': 'inv-shared-qa',
      'code': 'DENTI-QA-2026',
      'max_uses': 20,
      'used_count': 5,
      'status': 'ACTIVE',
      'is_unlimited': false,
      'subscription_verified': true,
    };
  }
}

void main() {
  Widget createWidgetUnderTest(PatientsRepository repo) {
    return ProviderScope(
      overrides: [
        patientsRepositoryProvider.overrideWithValue(repo),
      ],
      child: const MaterialApp(
        home: O016PatientsDirectoryScreen(),
      ),
    );
  }

  group('O-016 Directorio de Pacientes — Etiquetas Dinámicas', () {
    testWidgets('Muestra correctamente los 4 estados clínicos principales (INACTIVO, EN TRATAMIENTO, REQUIERE RADIOGRAFÍA, COMPLETADO)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = DynamicTagsMockPatientsRepository();
      await tester.pumpWidget(createWidgetUnderTest(repo));
      await tester.pumpAndSettle();

      expect(find.text('INACTIVO'), findsOneWidget);
      expect(find.text('EN TRATAMIENTO'), findsNWidgets(2)); // Carlos Méndez y Fernando Vega
      expect(find.text('REQUIERE RADIOGRAFÍA'), findsOneWidget);
      expect(find.text('COMPLETADO'), findsOneWidget);
    });

    testWidgets('Muestra los 5 niveles de severidad (D1 · Leve, D2 · Moderado, D3 · Severo, D4 · Crítico, Sin evaluación)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = DynamicTagsMockPatientsRepository();
      await tester.pumpWidget(createWidgetUnderTest(repo));
      await tester.pumpAndSettle();

      expect(find.text('Sin evaluación'), findsOneWidget);
      expect(find.text('D3 · Severo'), findsOneWidget);
      expect(find.text('D2 · Moderado'), findsOneWidget);
      expect(find.text('D1 · Leve'), findsOneWidget);
      expect(find.text('D4 · Crítico'), findsOneWidget);
    });

    testWidgets('Muestra los 4 niveles de prioridad (Alta, Media, Baja, Sin prioridad)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = DynamicTagsMockPatientsRepository();
      await tester.pumpWidget(createWidgetUnderTest(repo));
      await tester.pumpAndSettle();

      expect(find.text('Sin prioridad'), findsOneWidget);
      expect(find.text('Alta'), findsNWidgets(2));
      expect(find.text('Media'), findsOneWidget);
      expect(find.text('Baja'), findsOneWidget);
    });

    testWidgets('Muestra los 4 estados financieros (PAGADO, AL DÍA, DEUDA, SIN PAGOS)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = DynamicTagsMockPatientsRepository();
      await tester.pumpWidget(createWidgetUnderTest(repo));
      await tester.pumpAndSettle();

      expect(find.text('SIN PAGOS'), findsOneWidget);
      expect(find.text('AL DÍA'), findsOneWidget);
      expect(find.text('DEUDA'), findsNWidgets(2));
      expect(find.text('PAGADO'), findsOneWidget);
    });

    testWidgets('Muestra correctamente las fechas de última visita y "Sin visitas registradas"', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = DynamicTagsMockPatientsRepository();
      await tester.pumpWidget(createWidgetUnderTest(repo));
      await tester.pumpAndSettle();

      // Ana Silva no tiene visitas registradas
      expect(find.text('Sin visitas registradas'), findsOneWidget);
      // Carlos Méndez tiene visita el 1 Nov 2026
      expect(find.text('Última visita: 1 Nov 2026'), findsOneWidget);
    });

    testWidgets('Búsqueda por texto filtra reactivamente la lista de pacientes', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = DynamicTagsMockPatientsRepository();
      await tester.pumpWidget(createWidgetUnderTest(repo));
      await tester.pumpAndSettle();

      // Escribir en el campo de búsqueda
      await tester.enterText(find.byType(TextField).first, 'Carlos');
      await tester.pumpAndSettle();

      expect(find.text('Carlos Méndez'), findsOneWidget);
      expect(find.text('Ana Silva'), findsNothing);
      expect(find.text('David Quispe'), findsNothing);
    });
  });
}
