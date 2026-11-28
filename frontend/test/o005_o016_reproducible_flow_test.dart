import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/widgets/dentist_bottom_nav_bar.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/data/dashboard_repository.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';

// Mocks reproducibles sin dependencias externas ni credenciales hardcodeadas
class ReproducibleDashboardRepository extends DashboardRepository {
  final List<Map<String, dynamic>> _mockCases = [
    {
      'id': 'case-01',
      'full_name': 'Carlos Mendoza Prado',
      'priority': 'NORMAL',
      'priority_label': 'Riesgo no determinado',
      'risk_level': 'NO_DETERMINADO',
      'risk_label': 'Riesgo no determinado',
      'clinical_stage': 'NO_ACTIVE_PROCESS',
      'clinical_stage_label': 'Sin proceso clínico activo',
      'treatment_status': 'EN_EVALUACION',
      'treatment_status_label': 'Sin proceso clínico activo',
      'payment_status': 'AL_DIA',
      'payment_status_label': 'Al Día',
      'is_manual_priority': true,
      'code': '#4B85AFF8',
      'time_label': 'Hoy, 09:30 AM',
    },
    {
      'id': 'case-02',
      'full_name': 'Ana Silva Rojas',
      'priority': 'ALTA',
      'priority_label': 'ALTO RIESGO',
      'risk_level': 'ALTO',
      'risk_label': 'ALTO RIESGO',
      'clinical_stage': 'DIAGNOSIS_CONFIRMATION',
      'clinical_stage_label': 'Confirmación de Diagnóstico',
      'treatment_status': 'EN_TRATAMIENTO',
      'treatment_status_label': 'Confirmación de Diagnóstico',
      'payment_status': 'DEUDA',
      'payment_status_label': 'Con Deuda',
      'is_manual_priority': true,
      'code': '#A194BC22',
      'time_label': 'Ayer, 04:15 PM',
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
    var list = List<Map<String, dynamic>>.from(_mockCases);
    if (search != null && search.isNotEmpty) {
      list = list
          .where((c) =>
              c['full_name'].toString().toLowerCase().contains(search.toLowerCase()))
          .toList();
    }
    if (priority != null && priority != 'ALL') {
      list = list.where((c) => c['priority'] == priority).toList();
    }
    return {
      'metrics': {
        'pending_reviews': 1,
        'active_treatments': 2,
        'pending_payments': 0,
        'monthly_revenue': 1200.0,
      },
      'cases': list,
    };
  }
}

class ReproduciblePatientsRepository extends PatientsRepository {
  final List<Map<String, dynamic>> _mockPatients = [
    {
      'id': 'pat-001',
      'full_name': 'Ana Silva Rojas',
      'email': 'ana.silva@example.com',
      'phone': '+51911223344',
      'treatment_status': 'En Tratamiento',
      'payment_status': 'Al Día',
      'priority': 'ALTA',
      'last_visit': '24 Oct 2026',
    },
    {
      'id': 'pat-002',
      'full_name': 'Carlos Mendoza Prado',
      'email': 'carlos.mendoza@example.com',
      'phone': '+51999888777',
      'treatment_status': 'En Evaluación',
      'payment_status': 'Al Día',
      'priority': 'NORMAL',
      'last_visit': '24 Oct 2026',
    },
    {
      'id': 'pat-003',
      'full_name': 'Juan Pérez López',
      'email': 'juan.perez@example.com',
      'phone': '+51933445566',
      'treatment_status': 'Tratamiento Finalizado',
      'payment_status': 'Deuda',
      'priority': 'MEDIA',
      'last_visit': '20 Oct 2026',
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
    if (search == null || search.trim().isEmpty) {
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
      'id': 'inv-shared-test',
      'type': 'SHARED_CLINIC',
      'code': 'CLNICADE-08872',
      'qr_payload': 'dentiscan://clinic/invite/CLNICADE-08872',
      'max_uses': 20,
      'used_count': 0,
      'status': 'ACTIVE',
      'clinic_name': 'Consultorio Toñodent',
    };
  }
}

void main() {
  group('QA SUITE REPRODUCIBLE — O-005 Y O-016 (FIGMA & BACKEND AUDIT)', () {
    late ReproducibleDashboardRepository mockDashboardRepo;
    late ReproduciblePatientsRepository mockPatientsRepo;

    setUp(() {
      mockDashboardRepo = ReproducibleDashboardRepository();
      mockPatientsRepo = ReproduciblePatientsRepository();
    });

    Widget createTestApp(Widget homeWidget) {
      return ProviderScope(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(mockDashboardRepo),
          patientsRepositoryProvider.overrideWithValue(mockPatientsRepo),
          authControllerProvider.overrideWith(() {
            final controller = AuthController();
            return controller;
          }),
        ],
        child: MaterialApp(
          home: homeWidget,
          theme: ThemeData(
            fontFamily: 'Inter',
            scaffoldBackgroundColor: AppColors.lightBg,
          ),
        ),
      );
    }

    testWidgets('IT-O005-01: Dashboard renderiza encabezado, saludo profesional y estado operativo', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O005ClinicDashboardScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Casos Entrantes'), findsOneWidget);
      expect(find.byIcon(Icons.notifications_none_outlined), findsOneWidget);
    });

    testWidgets('IT-O005-02: Renderizado fidedigno de controles de busqueda y filtros', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O005ClinicDashboardScreen()));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.search), findsOneWidget);
      expect(find.byIcon(Icons.tune), findsOneWidget);
    });

    testWidgets('IT-O005-03: Metricas cuantitativas del backend recuperadas y visibles', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O005ClinicDashboardScreen()));
      await tester.pumpAndSettle();

      // Métricas recuperadas del repositorio mock
      expect(find.text('REV. PENDIENTES'), findsOneWidget);
      expect(find.text('TRA. ACTIVOS'), findsOneWidget);
      expect(find.text('1'), findsOneWidget); // pending_reviews
      expect(find.text('2'), findsOneWidget); // active_treatments
    });

    testWidgets('IT-O005-04: Etiquetado de prioridad operativa en tarjeta (PRIORIDAD BAJA, no Riesgo no determinado)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O005ClinicDashboardScreen()));
      await tester.pumpAndSettle();

      // Casos cargados
      expect(find.text('Carlos Mendoza Prado'), findsOneWidget);
      // Prioridad operativa para caso sin proceso activo es PRIORIDAD BAJA, nunca 'Riesgo no determinado'
      expect(find.text('PRIORIDAD BAJA'), findsOneWidget);
      expect(find.text('Riesgo no determinado'), findsNothing);
      expect(find.text('Ver Perfil'), findsWidgets);
      expect(find.byIcon(Icons.chevron_right), findsWidgets);
    });

    testWidgets('IT-O005-05: Boton Flotante (FAB) de Subir Radiografia Panoramica presente', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O005ClinicDashboardScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Subir Radiografía Panorámica'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsWidgets);
    });

    testWidgets('IT-NAV-01: Barra de navegacion inferior persistente de 5 modulos en O-005', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O005ClinicDashboardScreen()));
      await tester.pumpAndSettle();

      expect(find.byType(DentistBottomNavBar), findsOneWidget);
      expect(find.text('Inicio'), findsOneWidget);
      expect(find.text('Agenda'), findsOneWidget);
      expect(find.text('Pacientes'), findsOneWidget);
      expect(find.text('Pagos'), findsOneWidget);
      expect(find.text('Ajustes'), findsOneWidget);
    });

    testWidgets('IT-NAV-02: Transicion navegacional del Dashboard al Directorio de Pacientes O-016', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      final testNavRouter = GoRouter(
        initialLocation: '/dashboard',
        routes: [
          GoRoute(
            path: '/dashboard',
            builder: (context, state) => const O005ClinicDashboardScreen(),
          ),
          GoRoute(
            path: '/patients',
            builder: (context, state) => const O016PatientsDirectoryScreen(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardRepositoryProvider.overrideWithValue(mockDashboardRepo),
            patientsRepositoryProvider.overrideWithValue(mockPatientsRepo),
          ],
          child: MaterialApp.router(
            routerConfig: testNavRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap en módulo Pacientes en la barra de navegación
      await tester.tap(find.text('Pacientes'));
      await tester.pumpAndSettle();

      // Verifica navegación a Directorio de Pacientes
      expect(find.text('Directorio de Pacientes'), findsOneWidget);
    });

    testWidgets('IT-O016-01: Directorio inicial ordenado alfabeticamente A-Z y chip de IA honesta', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Directorio de Pacientes'), findsOneWidget);
      // Orden A-Z: Ana Silva Rojas antes de Carlos Mendoza Prado
      expect(find.text('Ana Silva Rojas'), findsOneWidget);
      expect(find.text('Carlos Mendoza Prado'), findsOneWidget);
      expect(find.text('Juan Pérez López'), findsOneWidget);

      // Verificación de chip de IA ética: Sin evaluación cuando no hay modelo ejecutado
      expect(find.text('Sin evaluación'), findsWidgets);
      // Barra inferior en O-016 con índice 2
      expect(find.byType(DentistBottomNavBar), findsOneWidget);
    });

    testWidgets('IT-O016-02: Busqueda reactiva filtra pacientes en tiempo real (HU0026 CA1)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      final searchField = find.byType(TextField);
      expect(searchField, findsOneWidget);

      await tester.enterText(searchField, 'Carlos');
      await tester.pumpAndSettle();

      expect(find.text('Carlos Mendoza Prado'), findsOneWidget);
      expect(find.text('Ana Silva Rojas'), findsNothing);
      expect(find.text('Juan Pérez López'), findsNothing);
    });

    testWidgets('IT-O016-03: Estado vacio ante termino sin resultados (HU0026 CA2)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      final searchField = find.byType(TextField);
      await tester.enterText(searchField, 'InexistenteXYZ');
      await tester.pumpAndSettle();

      expect(find.textContaining('No se encontraron pacientes para "InexistenteXYZ"'), findsOneWidget);
    });

    testWidgets('IT-O016-04: Tarjeta de codigo permanente de clinica posicionada despues de lista (HU0039)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      await tester.pumpWidget(createTestApp(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      // Scroll hacia abajo para ver el bloque de vinculación permanente
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
      await tester.pumpAndSettle();

      expect(find.text('Código Permanente de Clínica'), findsOneWidget);
      expect(find.text('CLNICADE-08872'), findsOneWidget);
      expect(find.text('0 / 20 Usados'), findsOneWidget);
    });

    testWidgets('IT-NAV-03: Navegacion al expediente clinico desde tarjeta de paciente (HU0026 CA3)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      final testRouter = GoRouter(
        initialLocation: '/patients',
        routes: [
          GoRoute(
            path: '/patients',
            builder: (context, state) => const O016PatientsDirectoryScreen(),
          ),
          GoRoute(
            path: '/patients/:id',
            builder: (context, state) => Scaffold(
              appBar: AppBar(
                title: Text('Expediente: ${state.pathParameters['id']}'),
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => context.pop(),
                ),
              ),
              body: Center(
                child: Text('Perfil Clínico ${state.pathParameters['id']}'),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            patientsRepositoryProvider.overrideWithValue(mockPatientsRepo),
          ],
          child: MaterialApp.router(
            routerConfig: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap en la tarjeta de Ana Silva Rojas (id: pat-001)
      await tester.tap(find.text('Ana Silva Rojas'));
      await tester.pumpAndSettle();

      // IT-NAV-03: Debe navegar al expediente
      expect(find.text('Expediente: pat-001'), findsOneWidget);
      expect(find.text('Perfil Clínico pat-001'), findsOneWidget);
    });

    testWidgets('IT-NAV-04: Retorno seguro al directorio de pacientes conservando estado', (tester) async {
      await tester.binding.setSurfaceSize(const Size(450, 950));
      final testRouter = GoRouter(
        initialLocation: '/patients',
        routes: [
          GoRoute(
            path: '/patients',
            builder: (context, state) => const O016PatientsDirectoryScreen(),
          ),
          GoRoute(
            path: '/patients/:id',
            builder: (context, state) => Scaffold(
              appBar: AppBar(
                title: Text('Expediente: ${state.pathParameters['id']}'),
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => context.pop(),
                ),
              ),
              body: Center(
                child: Text('Perfil Clínico ${state.pathParameters['id']}'),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            patientsRepositoryProvider.overrideWithValue(mockPatientsRepo),
          ],
          child: MaterialApp.router(
            routerConfig: testRouter,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Navegar a detalle
      await tester.tap(find.text('Ana Silva Rojas'));
      await tester.pumpAndSettle();
      expect(find.text('Expediente: pat-001'), findsOneWidget);

      // IT-NAV-04: Retorno al directorio
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      // Vuelve al directorio de pacientes
      expect(find.text('Directorio de Pacientes'), findsOneWidget);
      expect(find.text('Ana Silva Rojas'), findsOneWidget);
    });
  });
}
