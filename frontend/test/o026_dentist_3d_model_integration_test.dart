import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/patient_3d_model.dart';
import 'package:frontend/features/patients/data/patient_3d_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p049_tooth_clinical_detail_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p050_buccal_evolution_modal.dart';

class MockPatient3DRepository extends Patient3DRepository {
  final Map<String, dynamic> responseData;
  MockPatient3DRepository(this.responseData) : super(isTest: true);

  @override
  Future<Map<String, dynamic>> fetchEvolutionary3DModel({String? patientId}) async {
    return responseData;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final samplePlans = [
    PatientUnlockedPlanModel(
      id: 'budget-uuid-1',
      planId: 'TX-PLAN-001',
      version: 1,
      title: 'Ortodoncia Invisible',
      paymentStatus: 'PAID',
      totalAmount: 1200.0,
      paidAmount: 1200.0,
      paidInstallments: 1,
      totalInstallments: 1,
      durationValue: 12,
      durationUnit: 'meses',
      durationFormatted: '12 meses',
      teeth: {
        11: ToothEvolutionItem(
          fdi: 11,
          anatomicalName: 'Incisivo central superior derecho',
          maxilla: 'S',
          hasFindings: true,
          severity: ToothSeverity3D.d2,
          priority: 'ALTA',
          condition: 'Caries Oclusal Moderada',
          treatmentName: 'Alineación e Infiltración',
          dentistNotes: 'Requiere seguimiento en semana 4.',
        ),
      },
    ),
  ];

  final Map<int, ToothEvolutionItem> sampleAggregatedTeeth = {
    11: ToothEvolutionItem(
      fdi: 11,
      anatomicalName: 'Incisivo central superior derecho',
      maxilla: 'S',
      hasFindings: true,
      severity: ToothSeverity3D.d2,
      priority: 'ALTA',
      priorities: ['ALTA'],
      condition: 'Caries Oclusal Moderada',
      treatmentName: 'Alineación e Infiltración',
      dentistNotes: 'Requiere seguimiento en semana 4.',
      planEntries: [
        ToothPlanEntry(
          planId: 'TX-PLAN-001',
          planShortId: 'TXPLAN01',
          budgetId: 'budget-uuid-1',
          planVersion: 1,
          planTitle: 'Ortodoncia Invisible',
          severity: ToothSeverity3D.d2,
          priority: 'ALTA',
          condition: 'Caries Oclusal Moderada',
          treatmentName: 'Alineación e Infiltración',
          dentistNotes: 'Requiere seguimiento en semana 4.',
        ),
      ],
    ),
  };

  group('DentiScan - O-026 Modelo Dental 3D del Paciente desde Perfil Clínico', () {
    testWidgets('1. Carga O-026 con rol odontólogo y muestra título con nombre del paciente', (tester) async {
      final mockRepo = MockPatient3DRepository({
        'unlocked': true,
        'plans_count': 1,
        'plans': samplePlans,
        'aggregated_teeth': sampleAggregatedTeeth,
        'patient_id': 'patient-uuid-123',
        'patient_name': 'Juan Pérez Flores',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(
            patientId: 'patient-uuid-123',
            patientName: 'Juan Pérez Flores',
            isDentistView: true,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar el título adaptado al odontólogo con el nombre del paciente
      expect(find.text('Modelo 3D · Juan Pérez Flores'), findsOneWidget);

      // Debe mostrar los controles de arcada
      expect(find.text('Arcada Superior (16)'), findsOneWidget);
      expect(find.text('Arcada Inferior (16)'), findsOneWidget);

      // Debe mostrar la sección "Ver Plan de Tratamiento"
      expect(find.text('Ver Plan de Tratamiento'), findsOneWidget);
      expect(find.text('1 planes habilitados'), findsOneWidget);
    });

    testWidgets('2. Estado vacío en rol odontólogo: sin planes habilitados no muestra botones de paciente', (tester) async {
      final mockRepo = MockPatient3DRepository({
        'unlocked': false,
        'plans_count': 0,
        'plans': <PatientUnlockedPlanModel>[],
        'aggregated_teeth': <int, ToothEvolutionItem>{},
        'patient_id': 'patient-uuid-empty',
        'patient_name': 'Paciente Sin Planes',
      });

      bool backCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(
            patientId: 'patient-uuid-empty',
            patientName: 'Paciente Sin Planes',
            isDentistView: true,
            onBack: () => backCalled = true,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Debe mostrar estado vacío clínico
      expect(find.text('Sin Planes Clínicos Habilitados'), findsOneWidget);
      expect(find.text('Volver al Perfil Clínico'), findsOneWidget);

      // NO debe mostrar controles de paciente (chat de paciente o pagos de paciente)
      expect(find.text('Ir al Chat con tu Odontólogo'), findsNothing);
      expect(find.text('Ir a Planes y Pagos'), findsNothing);

      // Al pulsar "Volver al Perfil Clínico", se ejecuta el callback de retorno
      await tester.tap(find.text('Volver al Perfil Clínico'));
      await tester.pumpAndSettle();
      expect(backCalled, isTrue);
    });

    testWidgets('3. O-026 permite cambiar entre Arcada Superior e Inferior', (tester) async {
      final mockRepo = MockPatient3DRepository({
        'unlocked': true,
        'plans_count': 1,
        'plans': samplePlans,
        'aggregated_teeth': sampleAggregatedTeeth,
        'patient_id': 'patient-uuid-123',
        'patient_name': 'Juan Pérez Flores',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(
            patientId: 'patient-uuid-123',
            patientName: 'Juan Pérez Flores',
            isDentistView: true,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Inicialmente en Arcada Superior (Pieza 18 al frente)
      expect(find.text('Maxilar Superior'), findsOneWidget);

      // Cambiar a Arcada Inferior
      await tester.tap(find.text('Arcada Inferior (16)'));
      await tester.pumpAndSettle();

      // Ahora muestra Mandíbula Inferior (Pieza 48 al frente)
      expect(find.text('Mandíbula Inferior'), findsOneWidget);
    });

    testWidgets('4. Detalle clínico P-049 en modo odontólogo no redirige a recuperación de paciente', (tester) async {
      final tooth = sampleAggregatedTeeth[11]!;

      await tester.pumpWidget(
        MaterialApp(
          home: P049ToothClinicalDetailScreen(
            tooth: tooth,
            planId: 'TX-PLAN-001',
            budgetId: 'budget-uuid-1',
            patientId: 'patient-uuid-123',
            isDentistView: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pieza 11 · Detalle Clínico'), findsOneWidget);
      expect(find.text('Ver Plan de Tratamiento Completo'), findsOneWidget);
      expect(find.text('Volver al Modelo 3D'), findsOneWidget);
    });

    testWidgets('5. Aislamiento de pacientes: Patient A y Patient B cargan datos independientes', (tester) async {
      final repoPatientA = MockPatient3DRepository({
        'unlocked': true,
        'plans_count': 1,
        'plans': samplePlans,
        'aggregated_teeth': sampleAggregatedTeeth,
        'patient_id': 'patient-A',
        'patient_name': 'Paciente A',
      });

      final repoPatientB = MockPatient3DRepository({
        'unlocked': false,
        'plans_count': 0,
        'plans': <PatientUnlockedPlanModel>[],
        'aggregated_teeth': <int, ToothEvolutionItem>{},
        'patient_id': 'patient-B',
        'patient_name': 'Paciente B',
      });

      // Renderizar Paciente A
      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(
            patientId: 'patient-A',
            patientName: 'Paciente A',
            isDentistView: true,
            repository: repoPatientA,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Modelo 3D · Paciente A'), findsOneWidget);
      expect(find.text('1 planes habilitados'), findsOneWidget);

      // Renderizar Paciente B (debe mostrar su propio estado sin mezclar con A)
      await tester.pumpWidget(
        MaterialApp(
          home: P020Evolutionary3DModelScreen(
            patientId: 'patient-B',
            patientName: 'Paciente B',
            isDentistView: true,
            repository: repoPatientB,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sin Planes Clínicos Habilitados'), findsOneWidget);
      expect(find.text('1 planes habilitados'), findsNothing);
    });
  });
}
