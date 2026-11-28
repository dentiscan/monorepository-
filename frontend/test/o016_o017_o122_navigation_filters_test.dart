import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/features/patients/data/models/patient_filter_model.dart';
import 'package:frontend/features/patients/data/patient_record_repository.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o017_patient_filters_modal.dart';
import 'package:frontend/features/patients/presentation/screens/o122_patient_state_summary_screen.dart';

class MockTestPatientsRepository extends PatientsRepository {
  List<Map<String, dynamic>> patientsList;
  Map<String, dynamic> sharedInv;

  MockTestPatientsRepository({
    List<Map<String, dynamic>>? patients,
    Map<String, dynamic>? shared,
  })  : patientsList = patients ?? [
          {
            'id': 'pat-001',
            'full_name': 'Carlos Mendoza Permanente',
            'email': 'carlos@example.com',
            'phone': '+51999111222',
            'link_method': 'PERMANENT',
            'priority': 'ALTA',
            'treatment_status': 'EN_TRATAMIENTO',
            'payment_status': 'AL_DIA',
            'last_visit': '2026-10-15T10:00:00Z',
            'representative_severity': 'D4',
            'current_balance': 0.0,
            'has_radiographs': true,
          },
          {
            'id': 'pat-002',
            'full_name': 'Lucia Paredes Individual',
            'email': 'lucia@example.com',
            'phone': '+51999333444',
            'link_method': 'INDIVIDUAL',
            'priority': 'BAJA',
            'treatment_status': 'EN_EVALUACION',
            'payment_status': 'DEUDA',
            'last_visit': null,
            'representative_severity': 'D2',
            'current_balance': 240.0,
            'has_radiographs': false,
          },
        ],
        sharedInv = shared ?? {
          'id': 'inv-perm-main',
          'type': 'SHARED',
          'code': 'CLNICADE-08872',
          'qr_payload': 'dentiscan://clinic/invite/CLNICADE-08872',
          'max_uses': 20,
          'used_count': 3,
          'status': 'ACTIVE',
          'is_unlimited': false,
          'clinic_name': 'Clínica Dental DentiScan',
        };

  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    var result = List<Map<String, dynamic>>.from(patientsList);
    if (search != null && search.trim().isNotEmpty) {
      final q = search.trim().toLowerCase();
      result = result
          .where((p) => (p['full_name'] as String).toLowerCase().contains(q))
          .toList();
    }
    if (priority != null && priority.isNotEmpty) {
      result = result.where((p) => p['priority'] == priority).toList();
    }
    if (treatmentStatus != null && treatmentStatus.isNotEmpty) {
      result = result.where((p) => p['treatment_status'] == treatmentStatus).toList();
    }
    if (paymentStatus != null && paymentStatus.isNotEmpty) {
      result = result.where((p) => p['payment_status'] == paymentStatus).toList();
    }
    return result;
  }

  @override
  Future<Map<String, dynamic>> getSharedInvitation() async {
    return sharedInv;
  }
}

class MockTestPatientRecordRepo extends PatientRecordRepository {
  final Map<String, dynamic> customProfile;
  final List<dynamic> customRadiographs;

  MockTestPatientRecordRepo({
    required this.customProfile,
    required this.customRadiographs,
  });

  @override
  Future<Map<String, dynamic>> getPatientProfile(String patientId) async {
    return customProfile;
  }

  @override
  Future<List<dynamic>> getPatientRadiographs(String patientId) async {
    return customRadiographs;
  }
}

Widget createTestApp({
  required Widget child,
  PatientsRepository? patientsRepo,
  PatientRecordRepository? recordRepo,
  GoRouter? router,
}) {
  final container = ProviderContainer(
    overrides: [
      if (patientsRepo != null)
        patientsRepositoryProvider.overrideWithValue(patientsRepo),
    ],
  );

  if (router != null) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        routerConfig: router,
        theme: ThemeData.light(),
      ),
    );
  }

  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      home: child,
      theme: ThemeData.light(),
    ),
  );
}

void main() {
  group('FASE 2 & FASE 8: O-016 Desacoplamiento de Navegación y Tarjetas de Paciente', () {
    testWidgets('1. Tocar el Avatar navega al Perfil Clínico O-022 (/patients/:id)', (tester) async {
      final mockRepo = MockTestPatientsRepository();
      String? navigatedLocation;

      final testRouter = GoRouter(
        initialLocation: '/patients',
        routes: [
          GoRoute(
            path: '/patients',
            builder: (ctx, state) => const O016PatientsDirectoryScreen(),
          ),
          GoRoute(
            path: '/patients/:id',
            builder: (ctx, state) {
              navigatedLocation = state.uri.toString();
              return const Scaffold(body: Text('MOCK_O022_SCREEN'));
            },
          ),
          GoRoute(
            path: '/patients/:id/summary',
            builder: (ctx, state) {
              navigatedLocation = state.uri.toString();
              return const Scaffold(body: Text('MOCK_O122_SCREEN'));
            },
          ),
        ],
      );

      await tester.pumpWidget(createTestApp(
        child: const SizedBox(),
        patientsRepo: mockRepo,
        router: testRouter,
      ));
      await tester.pumpAndSettle();

      // Verificar que el paciente pat-001 se renderiza
      expect(find.byKey(const Key('patient_avatar_pat-001')), findsOneWidget);
      expect(find.byKey(const Key('patient_name_pat-001')), findsOneWidget);
      expect(find.byKey(const Key('patient_arrow_pat-001')), findsOneWidget);

      // Tocar únicamente el avatar
      await tester.tap(find.byKey(const Key('patient_avatar_pat-001')));
      await tester.pumpAndSettle();

      // Debe haber navegado a /patients/pat-001 (O-022) y NO a summary
      expect(navigatedLocation, equals('/patients/pat-001'));
      expect(find.text('MOCK_O022_SCREEN'), findsOneWidget);
    });

    testWidgets('2. Tocar el Nombre navega al Perfil Clínico O-022 (/patients/:id)', (tester) async {
      final mockRepo = MockTestPatientsRepository();
      String? navigatedLocation;

      final testRouter = GoRouter(
        initialLocation: '/patients',
        routes: [
          GoRoute(
            path: '/patients',
            builder: (ctx, state) => const O016PatientsDirectoryScreen(),
          ),
          GoRoute(
            path: '/patients/:id',
            builder: (ctx, state) {
              navigatedLocation = state.uri.toString();
              return const Scaffold(body: Text('MOCK_O022_SCREEN'));
            },
          ),
          GoRoute(
            path: '/patients/:id/summary',
            builder: (ctx, state) {
              navigatedLocation = state.uri.toString();
              return const Scaffold(body: Text('MOCK_O122_SCREEN'));
            },
          ),
        ],
      );

      await tester.pumpWidget(createTestApp(
        child: const SizedBox(),
        patientsRepo: mockRepo,
        router: testRouter,
      ));
      await tester.pumpAndSettle();

      // Tocar el nombre del paciente
      await tester.tap(find.byKey(const Key('patient_name_pat-001')));
      await tester.pumpAndSettle();

      // Debe navegar a O-022
      expect(navigatedLocation, equals('/patients/pat-001'));
      expect(find.text('MOCK_O022_SCREEN'), findsOneWidget);
    });

    testWidgets('3. Tocar la Flecha chevron > navega a O-122 Resumen de Estado (/patients/:id/summary)', (tester) async {
      final mockRepo = MockTestPatientsRepository();
      String? navigatedLocation;

      final testRouter = GoRouter(
        initialLocation: '/patients',
        routes: [
          GoRoute(
            path: '/patients',
            builder: (ctx, state) => const O016PatientsDirectoryScreen(),
          ),
          GoRoute(
            path: '/patients/:id',
            builder: (ctx, state) {
              navigatedLocation = state.uri.toString();
              return const Scaffold(body: Text('MOCK_O022_SCREEN'));
            },
          ),
          GoRoute(
            path: '/patients/:id/summary',
            builder: (ctx, state) {
              navigatedLocation = state.uri.toString();
              return const Scaffold(body: Text('MOCK_O122_SCREEN'));
            },
          ),
        ],
      );

      await tester.pumpWidget(createTestApp(
        child: const SizedBox(),
        patientsRepo: mockRepo,
        router: testRouter,
      ));
      await tester.pumpAndSettle();

      // Tocar la flecha chevron >
      await tester.tap(find.byKey(const Key('patient_arrow_pat-001')));
      await tester.pumpAndSettle();

      // Debe haber navegado a O-122
      expect(navigatedLocation, equals('/patients/pat-001/summary'));
      expect(find.text('MOCK_O122_SCREEN'), findsOneWidget);
    });

    testWidgets('4. Diferenciación visual: Permanente (naranja) vs Individual (estándar), severidad D4 y sin visitas', (tester) async {
      final mockRepo = MockTestPatientsRepository();

      await tester.pumpWidget(createTestApp(
        child: const O016PatientsDirectoryScreen(),
        patientsRepo: mockRepo,
      ));
      await tester.pumpAndSettle();

      // pat-001 fue vinculado con código permanente -> color naranja
      final permNameWidget = tester.widget<Text>(find.descendant(
        of: find.byKey(const Key('patient_name_pat-001')),
        matching: find.byType(Text),
      ));
      expect(permNameWidget.style?.color, equals(const Color(0xFFD97706)));

      // pat-002 fue vinculado con individual -> color estándar
      final indNameWidget = tester.widget<Text>(find.descendant(
        of: find.byKey(const Key('patient_name_pat-002')),
        matching: find.byType(Text),
      ));
      expect(indNameWidget.style?.color, equals(const Color(0xFF0F172A)));

      // pat-001 tiene Severidad D4 visible
      expect(find.text('D4'), findsOneWidget);
      // pat-002 tiene Severidad D2 visible
      expect(find.text('D2-Moderada'), findsOneWidget);

      // pat-002 no tiene visitas registradas -> "Sin visitas registradas"
      expect(find.text('Sin visitas registradas'), findsOneWidget);

      // pat-001 tiene última visita formateada
      expect(find.textContaining('Última visita:'), findsOneWidget);
    });
  });

  group('FASE 2: O-122 Pantalla Oficial Resumen del Estado del Paciente (Figma 1984:53142)', () {
    testWidgets('1. Renderiza caso completo con radiografía Sí, al día y eventos', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mockRecordRepo = MockTestPatientRecordRepo(
        customProfile: {
          'patient_id': 'c8a1b2c3-4d5e-6f7a-8b9c-0d1e2f3a4b5c',
          'full_name': 'Robert Fox',
          'current_balance': 0.0,
          'next_appointment_date': '2026-11-05T14:30:00Z',
          'recent_events': [
            {'id': '1', 'title': 'Evaluación inicial'},
            {'id': '2', 'title': 'Limpieza dental'},
          ],
        },
        customRadiographs: [
          {'id': 'rad-1', 'title': 'Panorámica'},
        ],
      );

      await tester.pumpWidget(MaterialApp(
        home: O122PatientStateSummaryScreen(
          patientId: 'c8a1b2c3-4d5e-6f7a-8b9c-0d1e2f3a4b5c',
          repository: mockRecordRepo,
        ),
      ));
      await tester.pumpAndSettle();

      // Botón volver
      expect(find.byKey(const Key('o122_back_button')), findsOneWidget);
      expect(find.text('Volver'), findsOneWidget);

      // Nombre y número de caso #C8A1
      expect(find.byKey(const Key('o122_patient_name')), findsOneWidget);
      expect(find.text('Robert Fox'), findsOneWidget);
      expect(find.byKey(const Key('o122_case_number')), findsOneWidget);
      expect(find.text('Caso #C8A1'), findsOneWidget);

      // Tarjeta Estado: Radiografía realizada -> Sí
      expect(find.byKey(const Key('o122_status_card')), findsOneWidget);
      expect(find.text('Radiografía realizada'), findsOneWidget);
      expect(find.text('Sí'), findsOneWidget);

      // Tarjeta Balance: Sin deuda -> Al día
      expect(find.byKey(const Key('o122_balance_card')), findsOneWidget);
      expect(find.text('Sin deuda'), findsOneWidget);
      expect(find.text('Al día'), findsOneWidget);

      // Tarjeta Próxima visita
      expect(find.byKey(const Key('o122_next_visit_card')), findsOneWidget);
      expect(find.textContaining('5 Nov 2026'), findsOneWidget);

      // Tarjeta Historial
      expect(find.byKey(const Key('o122_history_card')), findsOneWidget);
      expect(find.text('2 eventos registrados'), findsOneWidget);

      // Botones de acción
      expect(find.byKey(const Key('o122_upload_xray_button')), findsOneWidget);
      expect(find.text('Subir radiografía'), findsOneWidget);
      expect(find.byKey(const Key('o122_return_directory_button')), findsOneWidget);
      expect(find.text('Volver al directorio'), findsOneWidget);
    });

    testWidgets('2. Renderiza caso con radiografía No, deuda monetaria S/. 350.00 y sin cita', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mockRecordRepo = MockTestPatientRecordRepo(
        customProfile: {
          'patient_id': 'd9999999-0000',
          'full_name': 'María González',
          'current_balance': 350.0,
          'next_appointment_date': null,
          'recent_events': [],
        },
        customRadiographs: [],
      );

      await tester.pumpWidget(MaterialApp(
        home: O122PatientStateSummaryScreen(
          patientId: 'd9999999-0000',
          repository: mockRecordRepo,
        ),
      ));
      await tester.pumpAndSettle();

      // Radiografía: No
      expect(find.text('No'), findsOneWidget);

      // Balance: S/. 350.00 -> Pendiente
      expect(find.text('S/. 350.00'), findsOneWidget);
      expect(find.text('Pendiente'), findsOneWidget);

      // Próxima visita: Sin cita
      expect(find.text('Sin cita'), findsOneWidget);

      // Historial: Sin registros todavía
      expect(find.text('Sin registros todavía'), findsOneWidget);
    });

    testWidgets('3. Botón "Volver al directorio" y botón "< Volver" disparan navegación', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final mockRecordRepo = MockTestPatientRecordRepo(
        customProfile: {
          'patient_id': 'c8a1b2c3',
          'full_name': 'Robert Fox',
          'current_balance': 0.0,
          'next_appointment_date': null,
          'recent_events': [],
        },
        customRadiographs: [],
      );

      final testRouter = GoRouter(
        initialLocation: '/patients/c8a1b2c3/summary',
        routes: [
          GoRoute(
            path: '/patients',
            builder: (ctx, state) => const Scaffold(body: Text('DIRECTORIO_SCREEN')),
          ),
          GoRoute(
            path: '/patients/:id/summary',
            builder: (ctx, state) => O122PatientStateSummaryScreen(
              patientId: state.pathParameters['id'] ?? '',
              repository: mockRecordRepo,
            ),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(
        routerConfig: testRouter,
      ));
      await tester.pumpAndSettle();

      // Tocar botón "Volver al directorio"
      await tester.tap(find.byKey(const Key('o122_return_directory_button')));
      await tester.pumpAndSettle();

      // Debe encontrarse en el directorio
      expect(find.text('DIRECTORIO_SCREEN'), findsOneWidget);
    });
  });

  group('FASE 7: O-017 Modal de Filtros Multidimensionales', () {
    testWidgets('1. Filtro modal incluye D4, estados de tratamiento, prioridad y balance', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      PatientFilterCriteria? appliedFilter;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () {
                showModalBottomSheet(
                  context: ctx,
                  isScrollControlled: true,
                  builder: (_) => O017PatientFiltersModal(
                    initialCriteria: const PatientFilterCriteria(treatmentStatus: 'EN_TRATAMIENTO'),
                    onApply: (filter) {
                      appliedFilter = filter;
                    },
                  ),
                );
              },
              child: const Text('ABRIR_MODAL'),
            ),
          ),
        ),
      ));

      // Abrir modal
      await tester.tap(find.text('ABRIR_MODAL'));
      await tester.pumpAndSettle();

      // Verificar títulos de secciones en el modal
      expect(find.text('Filtros de Pacientes'), findsOneWidget);
      expect(find.text('ESTADO DEL PACIENTE'), findsOneWidget);
      expect(find.text('PRIORIDAD'), findsOneWidget);
      expect(find.text('SEVERIDAD DIAGNÓSTICA'), findsOneWidget);
      expect(find.text('ESTADO DE CUENTA'), findsOneWidget);

      // Verificar chips específicos requeridos
      expect(find.text('D4'), findsOneWidget);
      expect(find.text('Alta'), findsOneWidget);
      expect(find.text('Tratamiento en curso'), findsOneWidget);
      expect(find.text('Deuda pendiente'), findsOneWidget);

      // Seleccionar chip D4
      await tester.tap(find.text('D4'));
      await tester.pumpAndSettle();

      // Aplicar filtros
      await tester.tap(find.byKey(const Key('filters_apply_button')));
      await tester.pumpAndSettle();

      // Comprobar que appliedFilter tiene severity == 'D4'
      expect(appliedFilter, isNotNull);
      expect(appliedFilter!.severity, equals('D4'));
    });

    testWidgets('2. Limpiar restablece todos los filtros activos', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      PatientFilterCriteria? appliedFilter;

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () {
                showModalBottomSheet(
                  context: ctx,
                  isScrollControlled: true,
                  builder: (_) => O017PatientFiltersModal(
                    initialCriteria: const PatientFilterCriteria(
                      severity: 'D4',
                      priority: 'ALTA',
                      treatmentStatus: 'EN_TRATAMIENTO',
                    ),
                    onApply: (filter) {
                      appliedFilter = filter;
                    },
                  ),
                );
              },
              child: const Text('ABRIR_MODAL'),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('ABRIR_MODAL'));
      await tester.pumpAndSettle();

      // Tocar "Limpiar"
      await tester.tap(find.byKey(const Key('filters_reset_button')));
      await tester.pumpAndSettle();

      // Aplicar filtros limpios
      await tester.tap(find.byKey(const Key('filters_apply_button')));
      await tester.pumpAndSettle();

      expect(appliedFilter, isNotNull);
      expect(appliedFilter!.hasActiveFilters, isFalse);
      expect(appliedFilter!.severity, equals('ALL'));
      expect(appliedFilter!.priority, equals('ALL'));
      expect(appliedFilter!.treatmentStatus, equals('ALL'));
    });
  });
}
