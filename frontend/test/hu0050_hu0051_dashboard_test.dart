import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/dashboard/data/dashboard_repository.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';

class MockDashboardRepository extends DashboardRepository {
  final List<Map<String, dynamic>> _allCases = [
    {
      'id': 'pat-1',
      'full_name': 'Ana Silva',
      'priority': 'ALTA',
      'priority_label': 'Prioridad Alta (Manual)',
      'treatment_status': 'EN_TRATAMIENTO',
      'treatment_status_label': 'Tratamiento Activo',
      'payment_status': 'AL_DIA',
      'payment_status_label': 'Al Día',
      'is_manual_priority': true,
    },
    {
      'id': 'pat-2',
      'full_name': 'Beto Ramos',
      'priority': 'MEDIA',
      'priority_label': 'Prioridad Media (Manual)',
      'treatment_status': 'EN_EVALUACION',
      'treatment_status_label': 'En Evaluación',
      'payment_status': 'AL_DIA',
      'payment_status_label': 'Al Día',
      'is_manual_priority': true,
    },
    {
      'id': 'pat-3',
      'full_name': 'Carlos Normal',
      'priority': 'NORMAL',
      'priority_label': 'Prioridad Normal',
      'treatment_status': 'FINALIZADO',
      'treatment_status_label': 'Tratamiento Finalizado',
      'payment_status': 'PENDIENTE_PAGO',
      'payment_status_label': 'Pago Pendiente',
      'is_manual_priority': true,
    },
  ];

  @override
  Future<Map<String, dynamic>> getClinicDashboard({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    var filtered = List<Map<String, dynamic>>.from(_allCases);

    if (search != null && search.trim().isNotEmpty) {
      filtered = filtered
          .where((c) => c['full_name'].toString().toLowerCase().contains(search.toLowerCase()))
          .toList();
    }
    if (priority != null && priority != 'ALL') {
      filtered = filtered.where((c) => c['priority'] == priority).toList();
    }
    if (treatmentStatus != null && treatmentStatus != 'ALL') {
      filtered = filtered.where((c) => c['treatment_status'] == treatmentStatus).toList();
    }
    if (paymentStatus != null && paymentStatus != 'ALL') {
      filtered = filtered.where((c) => c['payment_status'] == paymentStatus).toList();
    }

    if (orderBy == 'priority_desc') {
      const pOrder = {'ALTA': 1, 'MEDIA': 2, 'NORMAL': 3};
      filtered.sort((a, b) => (pOrder[a['priority']] ?? 4).compareTo(pOrder[b['priority']] ?? 4));
    }

    return {
      'clinic_id': 'clinic-test-1',
      'clinic_name': 'Consultorio Toñodent',
      'metrics': {
        'total_patients': _allCases.length,
        'pending_reviews': 1,
        'active_treatments': 1,
        'high_priority_cases': 1,
      },
      'cases': filtered,
    };
  }
}

void main() {
  late MockDashboardRepository mockRepo;

  setUp(() {
    mockRepo = MockDashboardRepository();
  });

  Widget createWidgetUnderTest() {
    return ProviderScope(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(mockRepo),
      ],
      child: const MaterialApp(
        home: O005ClinicDashboardScreen(),
      ),
    );
  }

  group('HU0050 & HU0051 — Dashboard Clínico y Filtros de Pacientes', () {
    testWidgets('HU0050 CA1 & CA2: Visualización de métricas reales y ordenamiento por prioridad alta',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      // Métricas auténticas
      expect(find.text('REV. PENDIENTES'), findsOneWidget);
      expect(find.text('TRA. ACTIVOS'), findsOneWidget);
      expect(find.text('Casos Entrantes'), findsOneWidget);

      // Casos clasificados por prioridad manual en badges administrativos (PRIORIDAD ALTA/MEDIA/NORMAL)
      expect(find.text('Ana Silva'), findsOneWidget);
      expect(find.text('PRIORIDAD ALTA'), findsOneWidget);

      expect(find.text('Beto Ramos'), findsOneWidget);
      expect(find.text('PRIORIDAD MEDIA'), findsOneWidget);

      expect(find.text('Carlos Normal'), findsOneWidget);
      expect(find.text('PRIORIDAD NORMAL'), findsOneWidget);
    });

    testWidgets('HU0050 CA3: Tap en paciente activa navegación a perfil clínico', (tester) async {
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      final anaCard = find.text('Ana Silva');
      expect(anaCard, findsOneWidget);

      await tester.tap(anaCard);
      await tester.pump();

      expect(find.text('Accediendo al expediente clínico de Ana Silva...'), findsOneWidget);
    });

    testWidgets('HU0050 CA4 & HU0051 CA4: Filtro sin casos muestra estado vacío y Limpiar filtros restaura la lista',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      // Activar búsqueda
      final searchIcon = find.byIcon(Icons.search);
      await tester.tap(searchIcon);
      await tester.pumpAndSettle();

      // Buscar paciente inexistente
      final searchInput = find.byType(TextField);
      await tester.enterText(searchInput, 'Inexistente XYZ');
      await tester.pumpAndSettle();

      // HU0050 CA4: Estado vacío
      expect(find.text('No se encontraron casos clínicos'), findsOneWidget);
      expect(find.text('Limpiar filtros'), findsWidgets);

      // HU0051 CA4: Pulsar Limpiar filtros
      final clearBtn = find.text('Limpiar filtros').first;
      await tester.tap(clearBtn);
      await tester.pumpAndSettle();

      // La lista completa se restaura
      expect(find.text('Ana Silva'), findsOneWidget);
      expect(find.text('Beto Ramos'), findsOneWidget);
      expect(find.text('Carlos Normal'), findsOneWidget);
    });
  });
}
