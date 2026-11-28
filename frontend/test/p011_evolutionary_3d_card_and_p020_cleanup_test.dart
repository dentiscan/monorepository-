import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/data/patient_3d_model.dart';
import 'package:frontend/features/patients/data/patient_3d_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p011_scans_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart';

class MockPatient3DRepository extends Patient3DRepository {
  final bool returnUnlocked;
  final int planCount;

  MockPatient3DRepository({
    this.returnUnlocked = true,
    this.planCount = 3,
  }) : super(isTest: true);

  @override
  Future<Map<String, dynamic>> fetchEvolutionary3DModel({String? patientId}) async {
    if (!returnUnlocked) {
      return {
        'unlocked': false,
        'plans_count': 0,
        'plans': <PatientUnlockedPlanModel>[],
        'message': 'Sin planes habilitados',
      };
    }

    final p1 = PatientUnlockedPlanModel(
      id: 'plan-342cd8ba',
      planId: '342cd8ba-3119-4fc3-8068-7d6edbdabc07',
      version: 6,
      title: 'Presupuesto Inicial',
      paymentStatus: 'PAID',
      totalAmount: 350.0,
      paidAmount: 350.0,
      durationFormatted: '14 meses',
      createdAt: DateTime(2026, 11, 8, 7, 7),
      teeth: {},
    );

    final p2 = PatientUnlockedPlanModel(
      id: 'plan-3251e030',
      planId: '3251e030-bbe3-40bf-9731-637368b8c29b',
      version: 2,
      title: 'Plan Restaurador',
      paymentStatus: 'PAID',
      totalAmount: 120.0,
      paidAmount: 120.0,
      durationFormatted: '24 meses',
      createdAt: DateTime(2026, 11, 8, 6, 48),
      teeth: {},
    );

    final p3 = PatientUnlockedPlanModel(
      id: 'plan-b834e219',
      planId: 'b834e219-c012-4a56-8219-482910fedcba',
      version: 1,
      title: 'Plan Endodoncia y Cirugía',
      paymentStatus: 'PAID',
      totalAmount: 450.0,
      paidAmount: 450.0,
      durationFormatted: '18 meses',
      createdAt: DateTime(2026, 11, 6, 10, 0),
      teeth: {},
    );

    final list = [p1, p2, p3].take(planCount).toList();

    return {
      'unlocked': true,
      'plans_count': list.length,
      'plans': list,
      'aggregated_teeth': <int, ToothEvolutionItem>{},
      'message': 'Modelo 3D habilitado',
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DentiScan — Dos Ajustes Finales (P-020 y P-011)', () {
    testWidgets('1. P-020: Elimina los cuatro botones redundantes (Citas, Mi Clínica, Planes y Pagos, Escaneos)', (tester) async {
      final mockRepo = MockPatient3DRepository(returnUnlocked: true, planCount: 3);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P020Evolutionary3DModelScreen(
              patientId: '21c0b9e9-77e5-429f-8e17-c5a469137721',
              repository: mockRepo,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Confirma que "Ver Plan de Tratamiento" SÍ existe
      expect(find.text('Ver Plan de Tratamiento'), findsOneWidget);
      expect(find.text('3 planes habilitados'), findsOneWidget);

      // Confirma que los cuatro botones redundantes al final NO existen
      expect(find.text('Citas'), findsNothing);
      expect(find.text('Mi Clínica'), findsNothing);
      expect(find.text('Planes y Pagos'), findsNothing);
      expect(find.text('Escaneos'), findsNothing);
    });

    testWidgets('2. P-011: Muestra las tres categorías de historial (Intraoral, Radiografía y Modelo 3D Evolutivo)', (tester) async {
      final mockRepo = MockPatient3DRepository(returnUnlocked: true, planCount: 3);

      final state = PatientDashboardState(
        intraoralEvaluations: [
          IntraoralEvaluationModel(
            evaluationId: 'eval-001',
            patientId: '21c0b9e9',
            clinicId: 'clinic-01',
            createdAt: '2026-11-08T09:00:00Z',
            status: 'COMPLETED',
            reviewStatus: 'REVIEWED',
            views: {},
            patientNotes: 'Evaluación de control',
            summary: {'caries_detected': 0},
            clinicalGovernance: {},
          ),
        ],
        radiographs: [
          {
            'id': 'rad-001',
            'created_at': '2026-11-08T08:30:00Z',
            'notes': 'Radiografía panorámica inicial',
          },
        ],
        budgets: [
          {
            'id': 'plan-342cd8ba',
            'plan_id': '342cd8ba-3119-4fc3-8068-7d6edbdabc07',
            'version': 6,
            'status': 'PAID',
            'created_at': '2026-11-08T07:07:00Z',
          },
        ],
      );

      bool navigatedTo3D = false;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: P011ScansScreen(
                patientId: '21c0b9e9-77e5-429f-8e17-c5a469137721',
                dashboardState: state,
                patient3dRepository: mockRepo,
                onNavigateTo3D: () {
                  navigatedTo3D = true;
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verificar que los 3 tipos de registro están presentes en "Todos"
      expect(find.text('Evaluación Preliminar (Intraoral)'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Modelo 3D Evolutivo'), findsOneWidget);

      // Verificar contenido de la tarjeta Modelo 3D Evolutivo
      expect(find.text('Modelo disponible'), findsOneWidget);
      expect(find.textContaining('planes clínicos habilitados'), findsOneWidget);
      expect(find.text('Modelo 3D'), findsOneWidget);

      // Pulsar Ver en la tarjeta del Modelo 3D Evolutivo
      final ver3DButton = find.byKey(const Key('p011_card_view_model-3d-plan-342cd8ba'));
      expect(ver3DButton, findsOneWidget);
      await tester.tap(ver3DButton);
      await tester.pumpAndSettle();

      expect(navigatedTo3D, isTrue);
    });

    testWidgets('3. P-011: Filtros preservados (Todos, En Clínica, En Casa)', (tester) async {
      final mockRepo = MockPatient3DRepository(returnUnlocked: true, planCount: 3);

      final state = PatientDashboardState(
        intraoralEvaluations: [
          IntraoralEvaluationModel(
            evaluationId: 'eval-001',
            patientId: '21c0b9e9',
            clinicId: 'clinic-01',
            createdAt: '2026-11-08T09:00:00Z',
            status: 'COMPLETED',
            reviewStatus: 'REVIEWED',
            views: {},
            patientNotes: 'Evaluación en casa',
            summary: {'caries_detected': 0},
            clinicalGovernance: {},
          ),
        ],
        radiographs: [
          {
            'id': 'rad-001',
            'created_at': '2026-11-08T08:30:00Z',
            'notes': 'Radiografía panorámica',
          },
        ],
        budgets: [
          {
            'id': 'plan-342cd8ba',
            'plan_id': '342cd8ba-3119-4fc3-8068-7d6edbdabc07',
            'version': 6,
            'status': 'PAID',
            'created_at': '2026-11-08T07:07:00Z',
          },
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: P011ScansScreen(
                patientId: '21c0b9e9-77e5-429f-8e17-c5a469137721',
                dashboardState: state,
                patient3dRepository: mockRepo,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. En "Todos": los 3 tipos visibles
      expect(find.text('Evaluación Preliminar (Intraoral)'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Modelo 3D Evolutivo'), findsOneWidget);

      // 2. Al pulsar "En Clínica": tanto Radiografía Panorámica como Modelo 3D Evolutivo
      await tester.tap(find.byKey(const Key('p011_filter_en_clinica')));
      await tester.pumpAndSettle();

      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Modelo 3D Evolutivo'), findsOneWidget);
      expect(find.text('Evaluación Preliminar (Intraoral)'), findsNothing);

      // 3. Al pulsar "En Casa": sólo Evaluación Preliminar (Intraoral)
      await tester.tap(find.byKey(const Key('p011_filter_en_casa')));
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Preliminar (Intraoral)'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsNothing);
      expect(find.text('Modelo 3D Evolutivo'), findsNothing);

      // 4. Volver a "Todos"
      await tester.tap(find.byKey(const Key('p011_filter_todos')));
      await tester.pumpAndSettle();

      expect(find.text('Evaluación Preliminar (Intraoral)'), findsOneWidget);
      expect(find.text('Radiografía Panorámica'), findsOneWidget);
      expect(find.text('Modelo 3D Evolutivo'), findsOneWidget);
    });
  });
}
