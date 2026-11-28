import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/dashboard/presentation/screens/o014_search_filters_screen.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/data/dashboard_repository.dart';

class FakeTestDashboardRepo extends DashboardRepository {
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
    return {
      'clinic_id': 'test-clinic',
      'clinic_name': 'Clínica Dental Test',
      'metrics': {
        'total_patients': 6,
        'pending_reviews': 2,
        'active_treatments': 1,
        'high_priority_cases': 2,
      },
      'cases': <Map<String, dynamic>>[],
    };
  }
}

void main() {
  group('O-014 · Filtros de Búsqueda y Prioridades Operativas', () {
    final sampleCases = <Map<String, dynamic>>[
      {
        'id': 'pat-1',
        'full_name': 'Carlos Diagnóstico',
        'clinical_stage': 'DIAGNOSIS_CONFIRMATION',
        'risk_level': 'BAJO', // Riesgo clínico BAJO pero prioridad operativa ALTA
        'last_activity_date': DateTime.now().toUtc().toIso8601String(),
      },
      {
        'id': 'pat-2',
        'full_name': 'Beatriz Pendiente Rx',
        'clinical_stage': 'XRAY_PENDING',
        'risk_level': 'MODERADO',
        'last_activity_date': DateTime.now().toUtc().subtract(const Duration(days: 3)).toIso8601String(),
      },
      {
        'id': 'pat-3',
        'full_name': 'Andrés Pre-evaluado',
        'clinical_stage': 'PRE_EVALUATED_AI',
        'risk_level': 'ALTO',
        'last_activity_date': DateTime.now().toUtc().subtract(const Duration(days: 15)).toIso8601String(),
      },
      {
        'id': 'pat-4',
        'full_name': 'Diana Plan Enviado',
        'clinical_stage': 'TREATMENT_PLAN_SENT',
        'risk_level': 'MODERADO',
        'last_activity_date': DateTime.now().toUtc().subtract(const Duration(days: 45)).toIso8601String(),
      },
      {
        'id': 'pat-5',
        'full_name': 'Eduardo Tratamiento Aceptado',
        'clinical_stage': 'TREATMENT_ACCEPTED',
        'risk_level': 'ALTO', // Riesgo clínico ALTO pero prioridad operativa ESTABLE/REVISIÓN
        'last_activity_date': DateTime.now().toUtc().subtract(const Duration(days: 120)).toIso8601String(),
      },
      {
        'id': 'pat-6',
        'full_name': 'Fernando Analizando Rx',
        'clinical_stage': 'ANALYZING_XRAY_AI',
        'risk_level': 'NO_DETERMINADO',
        'last_activity_date': DateTime.now().toUtc().toIso8601String(),
      },
    ];

    test('Reglas de Prioridad Operativa independientes del Riesgo Clínico', () {
      final container = ProviderContainer(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(FakeTestDashboardRepo()),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(dashboardControllerProvider.notifier);
      controller.state = DashboardState(rawCases: sampleCases);

      // Alta Prioridad: Confirmación de Diagnóstico únicamente
      controller.setAdvancedFilters(priority: 'HIGH', planStates: const {}, timeRange: 'ALL');
      expect(controller.state.cases.length, equals(1));
      expect(controller.state.cases.first['full_name'], equals('Carlos Diagnóstico'));

      // Prioridad Media: XRAY_PENDING y PRE_EVALUATED_AI
      controller.setAdvancedFilters(priority: 'MEDIUM', planStates: const {}, timeRange: 'ALL');
      expect(controller.state.cases.length, equals(2));
      final namesMed = controller.state.cases.map((c) => c['full_name']).toList();
      expect(namesMed, containsAll(['Beatriz Pendiente Rx', 'Andrés Pre-evaluado']));

      // Estable / Revisión: Analizando Rx, Tratamiento Aceptado, Plan Enviado, etc.
      controller.setAdvancedFilters(priority: 'LOW_STABLE', planStates: const {}, timeRange: 'ALL');
      expect(controller.state.cases.length, equals(3));
      final namesLow = controller.state.cases.map((c) => c['full_name']).toList();
      expect(namesLow, containsAll(['Diana Plan Enviado', 'Eduardo Tratamiento Aceptado', 'Fernando Analizando Rx']));
    });

    test('Matriz exacta de prioridades operativas para pacientes QA (prueba05 a prueba09)', () {
      final container = ProviderContainer(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(FakeTestDashboardRepo()),
        ],
      );
      addTearDown(container.dispose);

      final qaCases = <Map<String, dynamic>>[
        {
          'id': 'pat-05',
          'full_name': 'prueba05 prueba5',
          'clinical_stage': 'PRE_EVALUATED_AI',
          'operational_priority': 'MEDIUM',
          'operational_priority_label': 'PRIORIDAD MEDIA',
          'risk_level': 'NO_DETERMINADO',
        },
        {
          'id': 'pat-06',
          'full_name': 'prueba06 prueba6',
          'clinical_stage': 'TREATMENT_ACCEPTED',
          'operational_priority': 'LOW_STABLE',
          'operational_priority_label': 'PRIORIDAD BAJA',
          'risk_level': 'NO_DETERMINADO',
        },
        {
          'id': 'pat-07',
          'full_name': 'prueba07 prueba7',
          'clinical_stage': 'DIAGNOSIS_CONFIRMATION',
          'operational_priority': 'HIGH',
          'operational_priority_label': 'PRIORIDAD ALTA',
          'risk_level': 'NO_DETERMINADO',
        },
        {
          'id': 'pat-08',
          'full_name': 'prueba08 prueba8',
          'clinical_stage': 'XRAY_PENDING',
          'operational_priority': 'MEDIUM',
          'operational_priority_label': 'PRIORIDAD MEDIA',
          'risk_level': 'NO_DETERMINADO',
        },
        {
          'id': 'pat-09',
          'full_name': 'prueba09 prueba9',
          'clinical_stage': 'NO_ACTIVE_PROCESS',
          'operational_priority': 'LOW_STABLE',
          'operational_priority_label': 'PRIORIDAD BAJA',
          'risk_level': 'NO_DETERMINADO',
        },
      ];

      final controller = container.read(dashboardControllerProvider.notifier);
      controller.state = DashboardState(rawCases: qaCases);

      // 1. Filtro HIGH (Alta Prioridad): debe retornar únicamente prueba07
      controller.setAdvancedFilters(priority: 'HIGH', planStates: const {}, timeRange: 'ALL');
      expect(controller.state.cases.length, equals(1));
      expect(controller.state.cases.first['full_name'], equals('prueba07 prueba7'));
      expect(controller.state.cases.first['operational_priority_label'], equals('PRIORIDAD ALTA'));

      // 2. Filtro MEDIUM (Prioridad Media): debe retornar prueba05 y prueba08
      controller.setAdvancedFilters(priority: 'MEDIUM', planStates: const {}, timeRange: 'ALL');
      expect(controller.state.cases.length, equals(2));
      final namesMed = controller.state.cases.map((c) => c['full_name']).toList();
      expect(namesMed, containsAll(['prueba05 prueba5', 'prueba08 prueba8']));

      // 3. Filtro LOW_STABLE (Estable / Revisión): debe retornar prueba06 y prueba09
      controller.setAdvancedFilters(priority: 'LOW_STABLE', planStates: const {}, timeRange: 'ALL');
      expect(controller.state.cases.length, equals(2));
      final namesLow = controller.state.cases.map((c) => c['full_name']).toList();
      expect(namesLow, containsAll(['prueba06 prueba6', 'prueba09 prueba9']));
    });

    test('Cuadrícula Estado del Plan: OR entre estados seleccionados', () {
      final container = ProviderContainer(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(FakeTestDashboardRepo()),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(dashboardControllerProvider.notifier);
      controller.state = DashboardState(rawCases: sampleCases);

      // Solo 'Por Revisar' (DIAGNOSIS_CONFIRMATION y XRAY_PENDING)
      controller.setAdvancedFilters(priority: 'ALL', planStates: {'POR_REVISAR'}, timeRange: 'ALL');
      expect(controller.state.cases.length, equals(2));

      // 'Por Revisar' + 'Confirmados' (TREATMENT_ACCEPTED y ANALYZING_XRAY_AI) -> 4 casos
      controller.setAdvancedFilters(priority: 'ALL', planStates: {'POR_REVISAR', 'CONFIRMADOS'}, timeRange: 'ALL');
      expect(controller.state.cases.length, equals(4));
      final names = controller.state.cases.map((c) => c['full_name']).toList();
      expect(names, containsAll([
        'Carlos Diagnóstico',
        'Beatriz Pendiente Rx',
        'Eduardo Tratamiento Aceptado',
        'Fernando Analizando Rx',
      ]));
    });

    test('Ingreso de Paciente: Rango temporal basado en actividad reciente en America/Lima', () {
      final container = ProviderContainer(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(FakeTestDashboardRepo()),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(dashboardControllerProvider.notifier);
      controller.state = DashboardState(rawCases: sampleCases);

      // Hoy: Carlos Diagnóstico y Fernando Analizando Rx
      controller.setAdvancedFilters(priority: 'ALL', planStates: const {}, timeRange: 'TODAY');
      expect(controller.state.cases.length, equals(2));

      // Última semana: Carlos, Fernando y Beatriz (3 días)
      controller.setAdvancedFilters(priority: 'ALL', planStates: const {}, timeRange: 'LAST_WEEK');
      expect(controller.state.cases.length, equals(3));

      // Último mes: incluye Andrés (15 días)
      controller.setAdvancedFilters(priority: 'ALL', planStates: const {}, timeRange: 'LAST_MONTH');
      expect(controller.state.cases.length, equals(4));

      // Últimos 3 meses: incluye Diana (45 días)
      controller.setAdvancedFilters(priority: 'ALL', planStates: const {}, timeRange: 'LAST_3_MONTHS');
      expect(controller.state.cases.length, equals(5));
    });

    test('Combinación AND entre los 3 grupos y búsqueda por texto', () {
      final container = ProviderContainer(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(FakeTestDashboardRepo()),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(dashboardControllerProvider.notifier);
      controller.state = DashboardState(rawCases: sampleCases);

      // Prioridad Media AND Estado del Plan 'Pre-Evaluados' AND Último Mes
      controller.setAdvancedFilters(
        priority: 'MEDIUM',
        planStates: {'PRE_EVALUADOS'},
        timeRange: 'LAST_MONTH',
      );
      expect(controller.state.cases.length, equals(1));
      expect(controller.state.cases.first['full_name'], equals('Andrés Pre-evaluado'));

      // Con búsqueda coincidente
      controller.setSearch('Andrés');
      expect(controller.state.cases.length, equals(1));

      // Con búsqueda que no coincide -> Estado vacío
      controller.setSearch('Zulma Inexistente');
      expect(controller.state.cases.isEmpty, isTrue);
      expect(controller.state.hasActiveFilters, isTrue);

      // Limpiar filtros restaura todos los casos
      controller.clearFilters();
      expect(controller.state.cases.length, equals(6));
      expect(controller.state.hasActiveFilters, isFalse);
    });

    testWidgets('O014SearchFiltersScreen renderiza las 3 secciones exclusivas y elimina secciones antiguas',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      DashboardFilterResult? capturedResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                capturedResult = await Navigator.of(context).push<DashboardFilterResult>(
                  MaterialPageRoute(
                    builder: (ctx) => const O014SearchFiltersScreen(
                      initialPriority: 'ALL',
                      initialPlanStates: {},
                      initialTimeRange: 'ALL',
                    ),
                  ),
                );
              },
              child: const Text('Abrir Filtros'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir Filtros'));
      await tester.pumpAndSettle();

      // Verificar Título y Acción de Figma O-014
      expect(find.text('Filtros de Búsqueda'), findsOneWidget);
      expect(find.text('Restablecer'), findsOneWidget);

      // Verificar 3 Secciones obligatorias
      expect(find.text('PRIORIDAD'), findsOneWidget);
      expect(find.text('ESTADO DEL PLAN'), findsOneWidget);
      expect(find.text('INGRESO DE PACIENTE'), findsOneWidget);

      // Verificar que las 4 secciones antiguas FUERON ELIMINADAS
      expect(find.text('Prioridad Asignada (Manual)'), findsNothing);
      expect(find.text('Estado del Tratamiento'), findsNothing);
      expect(find.text('Estado de Cuenta'), findsNothing);
      expect(find.text('Criterio de Orden'), findsNothing);

      // Verificar opciones de PRIORIDAD
      expect(find.text('Todos'), findsOneWidget);
      expect(find.text('Alta Prioridad (Crítico)'), findsOneWidget);
      expect(find.text('Prioridad Media'), findsOneWidget);
      expect(find.text('Estable / Revisión'), findsOneWidget);

      // Verificar cuadrícula ESTADO DEL PLAN
      expect(find.text('Por Revisar'), findsOneWidget);
      expect(find.text('Pre-Evaluados'), findsOneWidget);
      expect(find.text('Planes Enviados'), findsOneWidget);
      expect(find.text('Confirmados'), findsOneWidget);

      // Verificar chips INGRESO DE PACIENTE
      expect(find.text('Hoy'), findsOneWidget);
      expect(find.text('Última Semana'), findsOneWidget);
      expect(find.text('Último Mes'), findsOneWidget);
      expect(find.text('Últimos 3 Meses'), findsOneWidget);
      expect(find.text('Todo'), findsOneWidget);

      // Inicialmente 0 filtros activos -> Botón dice "Aplicar filtros"
      expect(find.text('Aplicar filtros'), findsOneWidget);

      // Seleccionar Alta Prioridad (Crítico)
      await tester.tap(find.byKey(const Key('o014_priority_HIGH')));
      await tester.pumpAndSettle();
      expect(find.text('Aplicar (1) filtros'), findsOneWidget);

      // Seleccionar Plan 'Por Revisar'
      await tester.tap(find.byKey(const Key('o014_plan_POR_REVISAR')));
      await tester.pumpAndSettle();
      expect(find.text('Aplicar (2) filtros'), findsOneWidget);

      // Seleccionar Ingreso 'Hoy'
      await tester.tap(find.byKey(const Key('o014_time_TODAY')));
      await tester.pumpAndSettle();
      expect(find.text('Aplicar (3) filtros'), findsOneWidget);

      // Pulsar Restablecer
      await tester.tap(find.byKey(const Key('o014_reset_button')));
      await tester.pumpAndSettle();
      expect(find.text('Aplicar filtros'), findsOneWidget);

      // Seleccionar Prioridad Media y aplicar
      await tester.tap(find.byKey(const Key('o014_priority_MEDIUM')));
      await tester.tap(find.byKey(const Key('o014_plan_PRE_EVALUADOS')));
      await tester.pumpAndSettle();
      expect(find.text('Aplicar (2) filtros'), findsOneWidget);

      await tester.tap(find.byKey(const Key('o014_apply_filters_button')));
      await tester.pumpAndSettle();

      // Comprobar resultado capturado tras pop
      expect(capturedResult, isNotNull);
      expect(capturedResult!.priority, equals('MEDIUM'));
      expect(capturedResult!.planStates, contains('PRE_EVALUADOS'));
      expect(capturedResult!.timeRange, equals('ALL'));
    });
  });
}
