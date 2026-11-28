import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o016_patients_directory_screen.dart';

class MockPatientsRepoEtapaA extends PatientsRepository {
  final List<Map<String, dynamic>> mockData = [
    {
      'id': 'pat-101',
      'full_name': 'Anthony Loarte',
      'email': 'anthony.loarte@example.com',
      'phone': '+51987654321',
      'priority': 'ALTA',
      'treatment_status': 'EN_TRATAMIENTO',
      'payment_status': 'DEUDA',
      'severity': 'D1',
      'created_at': DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
      'last_visit': DateTime.now().subtract(const Duration(days: 10)).toIso8601String(),
    },
    {
      'id': 'pat-102',
      'full_name': 'Robert Fox',
      'email': 'robert.fox@example.com',
      'phone': '+51976543210',
      'priority': 'ALTA',
      'treatment_status': 'REQUIERE_RADIOGRAFIA',
      'payment_status': 'AL_DIA',
      'severity': 'D1',
      'created_at': DateTime.now().subtract(const Duration(days: 45)).toIso8601String(),
      'last_visit': DateTime.now().subtract(const Duration(days: 45)).toIso8601String(),
    },
    {
      'id': 'pat-103',
      'full_name': 'Arlene McCoy',
      'email': 'arlene.mccoy@example.com',
      'phone': '+51965432109',
      'priority': 'MEDIA',
      'treatment_status': 'EN_TRATAMIENTO',
      'payment_status': 'DEUDA',
      'severity': 'D2',
      'created_at': DateTime.now().subtract(const Duration(days: 120)).toIso8601String(),
      'last_visit': DateTime.now().subtract(const Duration(days: 120)).toIso8601String(),
    },
    {
      'id': 'pat-104',
      'full_name': 'Jacob Jones',
      'email': 'jacob.jones@example.com',
      'phone': '+51954321098',
      'priority': 'NORMAL',
      'treatment_status': 'COMPLETADO',
      'payment_status': 'AL_DIA',
      'severity': 'NO_CLASIFICADA',
      'created_at': DateTime.now().subtract(const Duration(days: 400)).toIso8601String(),
      'last_visit': DateTime.now().subtract(const Duration(days: 400)).toIso8601String(),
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
    var result = List<Map<String, dynamic>>.from(mockData);

    if (search != null && search.trim().isNotEmpty) {
      final q = search.trim().toLowerCase();
      result = result
          .where((p) => (p['full_name'] as String).toLowerCase().contains(q))
          .toList();
    }
    if (priority != null && priority != 'ALL') {
      result = result.where((p) => p['priority'] == priority).toList();
    }
    if (treatmentStatus != null && treatmentStatus != 'ALL') {
      result = result.where((p) => p['treatment_status'] == treatmentStatus).toList();
    }
    if (paymentStatus != null && paymentStatus != 'ALL') {
      result = result.where((p) => p['payment_status'] == paymentStatus).toList();
    }

    return result;
  }

  @override
  Future<Map<String, dynamic>> getSharedInvitation() async {
    return {
      'id': 'inv-clinic-01',
      'type': 'SHARED_CLINIC',
      'code': 'P852F6',
      'qr_payload': 'dentiscan://clinic/invite/P852F6',
      'max_uses': 20,
      'used_count': 0,
      'status': 'ACTIVE',
      'clinic_name': 'Consultorio Dental San Marcos',
    };
  }
}

void main() {
  late MockPatientsRepoEtapaA mockRepo;

  setUp(() {
    mockRepo = MockPatientsRepoEtapaA();
  });

  Widget buildApp(Widget child) {
    return ProviderScope(
      overrides: [
        patientsRepositoryProvider.overrideWithValue(mockRepo),
      ],
      child: MaterialApp(
        home: child,
      ),
    );
  }

  group('ETAPA A — O-016, O-017, O-120 y O-121 Pruebas de Directorio, Filtros y Búsqueda', () {
    testWidgets('O-016: Renderiza directorio, tarjetas con badges fidedignos y bloque de código permanente',
        (tester) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      // Header y buscador
      expect(find.text('Directorio de Pacientes'), findsOneWidget);
      expect(find.byKey(const Key('patient_search_input')), findsOneWidget);
      expect(find.byKey(const Key('directory_filter_button')), findsOneWidget);

      // Pacientes cargados
      expect(find.text('Anthony Loarte'), findsOneWidget);
      expect(find.text('Robert Fox'), findsOneWidget);
      expect(find.text('Arlene McCoy'), findsOneWidget);
      expect(find.text('Jacob Jones'), findsOneWidget);

      // Badges de Estado de Tratamiento
      expect(find.text('EN TRATAMIENTO'), findsNWidgets(2));
      expect(find.text('REQUIERE RADIOGRAFÍA'), findsOneWidget);
      expect(find.text('COMPLETADO'), findsOneWidget);

      // Badges de Prioridad (NORMAL no se convierte en BAJA)
      expect(find.text('Alta'), findsNWidgets(2));
      expect(find.text('Media'), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);

      // Badges de Severidad (Honesta, sin evaluaciones inventadas)
      expect(find.text('D1-Inicial'), findsNWidgets(2));
      expect(find.text('D2-Moderada'), findsOneWidget);
      expect(find.text('Sin evaluación'), findsOneWidget);

      // Badges de Estado Financiero (AL_DIA -> 'Al día', DEUDA -> 'Deuda')
      expect(find.text('Deuda'), findsNWidgets(2));
      expect(find.text('Al día'), findsNWidgets(2));

      // Bloque inferior O-016
      expect(find.text('Código Permanente de Clínica'), findsOneWidget);
      expect(find.text('P852F6'), findsOneWidget);
      expect(find.text('0 / 20 Usados'), findsOneWidget);
      expect(find.byKey(const Key('qr_clinic_code_button')), findsOneWidget);
    });

    testWidgets('O-121: Búsqueda dinámica en tiempo real y estado sin resultados', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      // Búsqueda por "Robert"
      await tester.enterText(find.byKey(const Key('patient_search_input')), 'Robert');
      await tester.pumpAndSettle();

      expect(find.text('Robert Fox'), findsOneWidget);
      expect(find.text('Anthony Loarte'), findsNothing);
      expect(find.text('Pacientes Vinculados (1)'), findsOneWidget);

      // Búsqueda sin resultados O-121
      await tester.enterText(find.byKey(const Key('patient_search_input')), 'Inexistente XYZ');
      await tester.pumpAndSettle();

      expect(find.text('No se encontraron pacientes para "Inexistente XYZ"'), findsOneWidget);
      expect(find.byKey(const Key('empty_search_clear_button')), findsOneWidget);

      // Limpiar búsqueda
      await tester.tap(find.byKey(const Key('empty_search_clear_button')));
      await tester.pumpAndSettle();

      expect(find.text('Anthony Loarte'), findsOneWidget);
      expect(find.text('Pacientes Vinculados (4)'), findsOneWidget);
    });

    testWidgets('O-017 & O-120: Modal de filtros, deshabilitación condicional y barra de chips activos',
        (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      // Abrir modal de filtros O-017
      await tester.tap(find.byKey(const Key('directory_filter_button')));
      await tester.pumpAndSettle();

      // Validar secciones del modal
      expect(find.text('Filtros de Pacientes'), findsOneWidget);
      expect(find.text('ESTADO DEL PACIENTE'), findsOneWidget);
      expect(find.text('PRIORIDAD'), findsOneWidget);
      expect(find.text('SEVERIDAD DIAGNÓSTICA'), findsOneWidget);
      expect(find.text('ÚLTIMA VISITA'), findsOneWidget);
      expect(find.text('ESTADO DE CUENTA'), findsOneWidget);

      // Validar opciones exactas Figma O-017 para Última Visita
      expect(find.text('Último mes'), findsOneWidget);
      expect(find.text('Últimos 3 meses'), findsOneWidget);
      expect(find.text('Últimos 6 meses'), findsOneWidget);
      expect(find.text('Más de 1 año'), findsOneWidget);

      // Seleccionar "Tratamiento en curso"
      await tester.tap(find.byKey(const Key('filter_chip_EN_TRATAMIENTO')));
      await tester.pumpAndSettle();

      // Aplicar filtros
      await tester.tap(find.byKey(const Key('filters_apply_button')));
      await tester.pumpAndSettle();

      // O-120: Barra de filtros activos visible
      expect(find.text('Filtros aplicados (1)'), findsOneWidget);
      expect(find.text('Tratamiento en curso'), findsOneWidget);
      expect(find.byKey(const Key('clear_all_filters_button')), findsOneWidget);

      // Pacientes filtrados
      expect(find.text('Anthony Loarte'), findsOneWidget);
      expect(find.text('Arlene McCoy'), findsOneWidget);
      expect(find.text('Robert Fox'), findsNothing);
      expect(find.text('Jacob Jones'), findsNothing);

      // Limpiar filtros desde O-120
      await tester.tap(find.byKey(const Key('clear_all_filters_button')));
      await tester.pumpAndSettle();

      expect(find.text('Filtros aplicados (1)'), findsNothing);
      expect(find.text('Robert Fox'), findsOneWidget);
      expect(find.text('Pacientes Vinculados (4)'), findsOneWidget);
    });

    testWidgets('O-017 variante: Solo Tratamiento en Curso habilita Prioridad y Severidad',
        (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      // Abrir modal (inicialmente con "Todos los pacientes")
      await tester.tap(find.byKey(const Key('directory_filter_button')));
      await tester.pumpAndSettle();

      // Con ALL, la advertencia debe estar presente
      expect(find.text('Habilitado únicamente para pacientes en Tratamiento en curso'), findsNWidgets(2));

      // Seleccionar "Tratamiento en curso"
      await tester.tap(find.byKey(const Key('filter_chip_EN_TRATAMIENTO')));
      await tester.pumpAndSettle();

      // Ahora NO debe haber advertencia de deshabilitación
      expect(find.text('Habilitado únicamente para pacientes en Tratamiento en curso'), findsNothing);

      // Cambiar a "Tratamiento completado"
      await tester.tap(find.byKey(const Key('filter_chip_COMPLETADO')));
      await tester.pumpAndSettle();

      // La advertencia reaparece
      expect(find.text('Habilitado únicamente para pacientes en Tratamiento en curso'), findsNWidgets(2));
    });

    testWidgets('O-017: Filtros de Última Visita con fechas reales', (tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildApp(const O016PatientsDirectoryScreen()));
      await tester.pumpAndSettle();

      // Abrir modal y seleccionar "Último mes" (10 días atrás = Anthony Loarte)
      await tester.tap(find.byKey(const Key('directory_filter_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('filter_chip_LAST_MONTH')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('filters_apply_button')));
      await tester.pumpAndSettle();

      expect(find.text('Anthony Loarte'), findsOneWidget);
      expect(find.text('Robert Fox'), findsNothing);
      expect(find.text('Arlene McCoy'), findsNothing);
      expect(find.text('Jacob Jones'), findsNothing);

      // Abrir modal y cambiar a "Más de 1 año" (400 días atrás = Jacob Jones)
      await tester.tap(find.byKey(const Key('directory_filter_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('filter_chip_MORE_THAN_YEAR')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('filters_apply_button')));
      await tester.pumpAndSettle();

      expect(find.text('Jacob Jones'), findsOneWidget);
      expect(find.text('Anthony Loarte'), findsNothing);
    });
  });
}
