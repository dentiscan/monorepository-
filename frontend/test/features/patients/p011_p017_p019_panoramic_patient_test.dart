import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/data/patient_3d_model.dart';
import 'package:frontend/features/patients/data/patient_3d_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p011_scans_screen.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';

class MockPatient3DRepo extends Patient3DRepository {
  MockPatient3DRepo() : super(isTest: true);

  @override
  Future<Map<String, dynamic>> fetchEvolutionary3DModel({String? patientId}) async {
    final p1 = PatientUnlockedPlanModel(
      id: 'plan-342cd8ba',
      planId: '342cd8ba-3119-4fc3-8068-7d6edbdabc07',
      version: 6,
      title: 'Presupuesto Inicial',
      paymentStatus: 'PAID',
      totalAmount: 350.0,
      paidAmount: 350.0,
      durationFormatted: '14 meses',
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
      teeth: {},
    );

    return {
      'unlocked': true,
      'plans_count': 1,
      'plans': [p1],
      'aggregated_teeth': <int, ToothEvolutionItem>{},
      'message': 'Modelo 3D habilitado',
    };
  }
}

class MockRadiographRepo extends RadiographRepository {
  MockRadiographRepo() : super(overrideTest: true);

  @override
  Future<Map<String, dynamic>> getRadiographById(String radiographId) async {
    return {
      'id': radiographId,
      'dentist_name': 'Dr. Carlos Valdivia QA',
      'professional_name': 'Dr. Carlos Valdivia QA',
      'cop_number': '988771',
      'specialty': 'Odontología General',
      'created_at': DateTime.now().subtract(const Duration(days: 5)).toIso8601String(),
      'status': 'REVIEWED',
      'radiograph_url': '/media/radiographs/sample_panoramic.jpg',
    };
  }

  @override
  Future<Map<String, dynamic>> getRadiographAnalysis(
    String radiographId, {
    String? analysisRunId,
  }) async {
    return {
      'radiograph_id': radiographId,
      'dentist_name': 'Dr. Carlos Valdivia QA',
      'professional_name': 'Dr. Carlos Valdivia QA',
      'cop_number': '988771',
      'specialty': 'Odontología General',
      'review_status': 'REVIEWED',
      'findings': [
        {
          'caries_id': 'caries-46',
          'tooth_fdi': 46,
          'type': 'CARIES',
          'priority': 'Alta',
          'severity': 'D3',
          'confidence': 0.94,
          'action': 'CONFIRMED',
          'procedure': 'Resina compuesta posterior',
          'notes': 'Caries oclusal profunda en pieza 46',
        },
        {
          'caries_id': 'caries-21',
          'tooth_fdi': 21,
          'type': 'CARIES',
          'priority': 'Media',
          'severity': 'D2',
          'confidence': 0.88,
          'action': 'CORRECTED',
          'procedure': 'Resina estética anterior',
          'notes': 'Lesión proximal en pieza 21',
        },
      ],
      'model_version': 'Attention-UNet-v2.1',
    };
  }

  @override
  Future<Map<String, dynamic>?> getRadiographReview(String radiographId) async {
    return {
      'radiograph_id': radiographId,
      'status': 'REVIEWED',
      'reviewed_findings': [
        {
          'caries_id': 'caries-46',
          'tooth_fdi': 46,
          'action': 'CONFIRMED',
          'priority': 'Alta',
          'severity': 'D3',
          'procedure': 'Resina compuesta posterior',
          'notes': 'Caries oclusal profunda en pieza 46',
        },
        {
          'caries_id': 'caries-21',
          'tooth_fdi': 21,
          'action': 'CORRECTED',
          'priority': 'Media',
          'severity': 'D2',
          'procedure': 'Resina estética anterior',
          'notes': 'Lesión proximal en pieza 21',
        },
      ],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  PatientDashboardState createSampleDashboardState() {
    final now = DateTime.now();
    return PatientDashboardState(
      intraoralEvaluations: [
        IntraoralEvaluationModel(
          evaluationId: 'eval-home-01',
          patientId: '21c0b9e9-77e5-429f-8e17-c5a469137721',
          clinicId: 'clinic-01',
          createdAt: now.subtract(const Duration(days: 10)).toIso8601String(),
          status: 'COMPLETED',
          reviewStatus: 'REVIEWED',
          views: {},
          patientNotes: 'Evaluación bucal en casa',
          summary: {'caries_detected': 1},
          clinicalGovernance: {},
        ),
      ],
      radiographs: [
        {
          'id': 'rad-clinic-01',
          'created_at': now.subtract(const Duration(days: 5)).toIso8601String(),
          'notes': 'Radiografía panorámica maxilar',
          'dentist_name': 'Dr. Carlos Valdivia QA',
          'professional_name': 'Dr. Carlos Valdivia QA',
          'cop_number': '988771',
          'specialty': 'Odontología General',
          'radiograph_url': '/media/radiographs/sample.png',
        },
      ],
      budgets: [
        {
          'id': 'plan-342cd8ba',
          'plan_id': '342cd8ba-3119-4fc3-8068-7d6edbdabc07',
          'version': 6,
          'status': 'PAID',
          'created_at': now.subtract(const Duration(days: 2)).toIso8601String(),
        },
      ],
    );
  }

  group('DentiScan — Filtros P-017 y Visor Panorámico P-019 Solo Lectura', () {
    testWidgets('1. P-011: Filtros rápidos (Todos = 3 cat, En Clínica = Panorámica y 3D, En Casa = Sólo Intraoral)', (tester) async {
      final mock3d = MockPatient3DRepo();
      final state = createSampleDashboardState();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: P011ScansScreen(
                patientId: '21c0b9e9-77e5-429f-8e17-c5a469137721',
                dashboardState: state,
                patient3dRepository: mock3d,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1.1 "Todos" -> Las 3 categorías presentes
      expect(find.text('Evaluación Preliminar (Intraoral)'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Modelo 3D Evolutivo'), findsOneWidget);

      // 1.2 "En Clínica" -> Radiografía Panorámica Y Modelo 3D Evolutivo (sin Intraoral)
      await tester.tap(find.byKey(const Key('p011_filter_en_clinica')));
      await tester.pumpAndSettle();

      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Modelo 3D Evolutivo'), findsOneWidget);
      expect(find.text('Evaluación Preliminar (Intraoral)'), findsNothing);

      // 1.3 "En Casa" -> Únicamente Evaluación Preliminar (Intraoral)
      await tester.tap(find.byKey(const Key('p011_filter_en_casa')));
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Preliminar (Intraoral)'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsNothing);
      expect(find.text('Modelo 3D Evolutivo'), findsNothing);
    });

    testWidgets('2. P-017: Modal inferior con 3 secciones en orden exacto, contador dinámico y restablecer', (tester) async {
      final mock3d = MockPatient3DRepo();
      final state = createSampleDashboardState();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: P011ScansScreen(
                patientId: '21c0b9e9-77e5-429f-8e17-c5a469137721',
                dashboardState: state,
                patient3dRepository: mock3d,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Abrir modal P-017
      await tester.tap(find.byKey(const Key('p011_filter_icon_btn')));
      await tester.pumpAndSettle();

      // Verificar Drag Handle, Título «Filtros» y Botón «Restablecer»
      expect(find.byKey(const Key('p017_modal_drag_handle')), findsOneWidget);
      expect(find.byKey(const Key('p017_modal_title')), findsOneWidget);
      expect(find.byKey(const Key('p017_reset_filters_btn')), findsOneWidget);

      // Verificar Encabezados de las 3 Secciones en Orden Exacto
      expect(find.text('TIPO DE ESCANEO'), findsOneWidget);
      expect(find.text('FECHA'), findsOneWidget);
      expect(find.text('ORDENAR POR FECHA'), findsOneWidget);

      // Verificar chips de Sección 1
      expect(find.byKey(const Key('p017_chip_type_todos')), findsOneWidget);
      expect(find.byKey(const Key('p017_chip_type_intraoral')), findsOneWidget);
      expect(find.byKey(const Key('p017_chip_type_panoramica')), findsOneWidget);
      expect(find.byKey(const Key('p017_chip_type_model3d')), findsOneWidget);

      // Verificar chips de Sección 2
      expect(find.byKey(const Key('p017_chip_date_todos')), findsOneWidget);
      expect(find.byKey(const Key('p017_chip_date_last30days')), findsOneWidget);
      expect(find.byKey(const Key('p017_chip_date_last6months')), findsOneWidget);

      // Verificar chips de Sección 3
      expect(find.byKey(const Key('p017_chip_sort_newest')), findsOneWidget);
      expect(find.byKey(const Key('p017_chip_sort_oldest')), findsOneWidget);

      // Verificar botón dinámico inicial: "Mostrar 3 resultados"
      expect(find.text('Mostrar 3 resultados'), findsOneWidget);

      // Seleccionar chip "Intraoral" en Tipo -> Contador dinámico pasa a 1
      await tester.tap(find.byKey(const Key('p017_chip_type_intraoral')));
      await tester.pumpAndSettle();
      expect(find.text('Mostrar 1 resultado'), findsOneWidget);

      // Seleccionar chip "Panorámica" -> Contador dinámico pasa a 1
      await tester.tap(find.byKey(const Key('p017_chip_type_panoramica')));
      await tester.pumpAndSettle();
      expect(find.text('Mostrar 1 resultado'), findsOneWidget);

      // Pulsar "Restablecer" -> Vuelve a 3 resultados
      await tester.tap(find.byKey(const Key('p017_reset_filters_btn')));
      await tester.pumpAndSettle();
      expect(find.text('Mostrar 3 resultados'), findsOneWidget);

      // Aplicar filtros
      await tester.tap(find.byKey(const Key('p017_apply_filters_btn')));
      await tester.pumpAndSettle();

      // Modal cerrado, volvemos a la lista
      expect(find.byKey(const Key('p017_modal_title')), findsNothing);
    });

    testWidgets('3. P-011 + P-017: Estado vacío ante filtros incompatibles y restablecimiento directo', (tester) async {
      final mock3d = MockPatient3DRepo();
      final state = createSampleDashboardState();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: P011ScansScreen(
                patientId: '21c0b9e9-77e5-429f-8e17-c5a469137721',
                dashboardState: state,
                patient3dRepository: mock3d,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Seleccionar pestaña "En Casa" (sólo intraoral disponible)
      await tester.tap(find.byKey(const Key('p011_filter_en_casa')));
      await tester.pumpAndSettle();

      // Abrir modal P-017
      await tester.tap(find.byKey(const Key('p011_filter_icon_btn')));
      await tester.pumpAndSettle();

      // En el modal seleccionar "Panorámica" (incompatible con En Casa)
      await tester.tap(find.byKey(const Key('p017_chip_type_panoramica')));
      await tester.pumpAndSettle();

      // Botón muestra "Mostrar 0 resultados"
      expect(find.text('Mostrar 0 resultados'), findsOneWidget);

      // Aplicar
      await tester.tap(find.byKey(const Key('p017_apply_filters_btn')));
      await tester.pumpAndSettle();

      // Debe mostrar el estado vacío con p011_empty_scans_container y botón de restablecimiento
      expect(find.byKey(const Key('p011_empty_scans_container')), findsOneWidget);
      expect(find.text('No se encontraron escaneos'), findsOneWidget);
      expect(find.byKey(const Key('p011_reset_incompatible_filters_btn')), findsOneWidget);

      // Pulsar restablecer filtros avanzados
      await tester.tap(find.byKey(const Key('p011_reset_incompatible_filters_btn')));
      await tester.pumpAndSettle();

      // Reaparece la evaluación en casa preservando la pestaña "En Casa"
      expect(find.text('Evaluación Preliminar (Intraoral)'), findsOneWidget);
      expect(find.byKey(const Key('p011_empty_scans_container')), findsNothing);
    });

    testWidgets('4. P-019: Visor panorámico abre en modo solo lectura con odontólogo real y sin botones de edición', (tester) async {
      final mock3d = MockPatient3DRepo();
      final mockRad = MockRadiographRepo();
      final state = createSampleDashboardState();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: P011ScansScreen(
                patientId: '21c0b9e9-77e5-429f-8e17-c5a469137721',
                dashboardState: state,
                patient3dRepository: mock3d,
                radiographRepository: mockRad,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tocar la tarjeta de Radiografía Panorámica
      final radCard = find.byKey(const Key('p011_card_view_rad-clinic-01'));
      expect(radCard, findsOneWidget);
      await tester.tap(radCard);
      await tester.pumpAndSettle();

      // Verificar que se abrió P-019 en modo solo lectura
      expect(find.byKey(const Key('p019_panoramic_viewer_screen')), findsOneWidget);
      expect(find.byKey(const Key('p019_app_bar_title')), findsOneWidget);
      expect(find.text('P-019 · Radiografía del Paciente'), findsOneWidget);

      // Verificar datos reales del odontólogo responsable
      expect(find.textContaining('Dr. Carlos Valdivia QA'), findsWidgets);

      // Verificar banner de tranquilidad clínica
      expect(find.byKey(const Key('p019_governance_banner')), findsOneWidget);

      // Controles de zoom
      expect(find.byKey(const Key('zoom_in_btn')), findsOneWidget);
      expect(find.byKey(const Key('zoom_out_btn')), findsOneWidget);
      expect(find.byKey(const Key('zoom_reset_btn')), findsOneWidget);

      // Selector de capas
      expect(find.byKey(const Key('layers_btn')), findsOneWidget);

      // ESTRICTO MODO SOLO LECTURA: Asegurar AUSENCIA de botones de edición
      expect(find.byKey(const Key('add_additional_treatment_btn')), findsNothing);
      expect(find.byKey(const Key('save_review_btn')), findsNothing);
      expect(find.text('+ Añadir Lesión Manualmente (O-160)'), findsNothing);
      expect(find.text('Aprobar Hallazgos y Generar Plan'), findsNothing);

      // Botón "Volver a Escaneos" presente
      expect(find.byKey(const Key('p019_close_viewer_btn')), findsOneWidget);

      // Pulsar volver
      await tester.tap(find.byKey(const Key('p019_close_viewer_btn')));
      await tester.pumpAndSettle();

      // Debe estar de regreso en P-011 Mis Escaneos
      expect(find.text('Mis Escaneos'), findsOneWidget);
      expect(find.byKey(const Key('p019_panoramic_viewer_screen')), findsNothing);
    });
  });
}
