import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/dashboard/data/dashboard_repository.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';

class MockDashboardRepository extends DashboardRepository {
  final List<Map<String, dynamic>> _allCases = [
    {
      'id': 'pat-1',
      'full_name': 'Ana Silva',
      'risk_level': 'ALTO',
      'risk_label': 'ALTO RIESGO',
      'clinical_stage': 'DIAGNOSIS_CONFIRMATION',
      'clinical_stage_label': 'Confirmación de Diagnóstico',
      'operational_priority': 'HIGH',
      'operational_priority_label': 'Alta Prioridad',
      'payment_status': 'AL_DIA',
      'payment_status_label': 'Al Día',
      'formatted_activity': 'Hoy, 09:30 AM',
      'last_activity_date': DateTime.now().toUtc().toIso8601String(),
    },
    {
      'id': 'pat-2',
      'full_name': 'Beto Ramos',
      'risk_level': 'MODERADO',
      'risk_label': 'MODERADO RIESGO',
      'clinical_stage': 'PRE_EVALUATED_AI',
      'clinical_stage_label': 'Pre-evaluado por IA',
      'operational_priority': 'MEDIUM',
      'operational_priority_label': 'Prioridad Media',
      'payment_status': 'AL_DIA',
      'payment_status_label': 'Al Día',
      'formatted_activity': 'Ayer, 10:15 AM',
      'last_activity_date': DateTime.now().toUtc().subtract(const Duration(days: 1)).toIso8601String(),
    },
    {
      'id': 'pat-3',
      'full_name': 'Carlos Normal',
      'risk_level': 'BAJO',
      'risk_label': 'BAJO RIESGO',
      'clinical_stage': 'TREATMENT_ACCEPTED',
      'clinical_stage_label': 'Tratamiento Aceptado',
      'operational_priority': 'LOW_STABLE',
      'operational_priority_label': 'Estable / Revisión',
      'payment_status': 'AL_DIA',
      'payment_status_label': 'Al Día',
      'formatted_activity': '10 Nov, 04:00 PM',
      'last_activity_date': DateTime.now().toUtc().subtract(const Duration(days: 5)).toIso8601String(),
    },
  ];

  @override
  Future<Map<String, dynamic>> getClinicDashboard({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
    Set<String>? planStates,
    String? timeRange,
  }) async {
    var filtered = List<Map<String, dynamic>>.from(_allCases);

    if (search != null && search.trim().isNotEmpty) {
      filtered = filtered
          .where((c) => c['full_name'].toString().toLowerCase().contains(search.toLowerCase()))
          .toList();
    }
    if (priority != null && priority != 'ALL') {
      filtered = filtered.where((c) => c['operational_priority'] == priority).toList();
    }

    return {
      'clinic_id': 'clinic-test-1',
      'clinic_name': 'Consultorio Toñodent',
      'metrics': {
        'total_patients': _allCases.length,
        'pending_reviews': 2,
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
    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(
          path: '/dashboard',
          builder: (context, state) => const O005ClinicDashboardScreen(),
        ),
        GoRoute(
          path: '/patients/:id',
          builder: (context, state) => Scaffold(
            body: Text('Perfil de paciente ${state.pathParameters['id']}'),
          ),
        ),
      ],
    );

    return ProviderScope(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(mockRepo),
      ],
      child: MaterialApp.router(
        routerConfig: router,
      ),
    );
  }

  group('HU0050 & HU0051 — Dashboard Clínico y Filtros de Pacientes', () {
    testWidgets('HU0050 CA1 & CA2: Visualización de métricas reales y ordenamiento por prioridad alta',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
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

      // Casos clasificados por prioridad operativa en la esquina superior derecha (Figma O-005)
      expect(find.text('Ana Silva'), findsOneWidget);
      expect(find.text('PRIORIDAD ALTA'), findsOneWidget);

      expect(find.text('Beto Ramos'), findsOneWidget);
      expect(find.text('PRIORIDAD MEDIA'), findsOneWidget);

      expect(find.text('Carlos Normal'), findsOneWidget);
      expect(find.text('PRIORIDAD BAJA'), findsOneWidget);

      // Nunca muestra "Riesgo no determinado" como prioridad
      expect(find.text('Riesgo no determinado'), findsNothing);
    });

    testWidgets('HU0050 CA3: Tap en paciente activa navegación a perfil clínico', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(createWidgetUnderTest());
      await tester.pumpAndSettle();

      final anaCard = find.text('Ana Silva');
      expect(anaCard, findsOneWidget);

      await tester.tap(anaCard);
      await tester.pumpAndSettle();

      expect(find.text('Perfil de paciente pat-1'), findsOneWidget);
    });

    testWidgets('HU0050 CA4 & HU0051 CA4: Filtro sin casos muestra estado vacío y Limpiar filtros restaura la lista',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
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
