import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/presentation/screens/o046_visual_odontogram_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o009_add_treatment_screen.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';

class FakeTreatmentRepository extends Fake implements TreatmentRepository {
  @override
  Future<List<Map<String, dynamic>>> getCatalogTemplates() async => [];
}

class FakeBudgetRepository extends Fake implements BudgetRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleAnalysisData = {
    'analysis_id': 'pano_anal_test_123',
    'radiograph_id': 'rad_test_uuid_456',
    'teeth_detections': [
      {
        'fdi': 35,
        'label': '35',
        'confidence': 0.94,
        'box_normalized': {'x1_norm': 0.55, 'y1_norm': 0.60, 'x2_norm': 0.62, 'y2_norm': 0.75},
      },
      {
        'fdi': 46,
        'label': '46',
        'confidence': 0.91,
        'box_normalized': {'x1_norm': 0.25, 'y1_norm': 0.58, 'x2_norm': 0.35, 'y2_norm': 0.74},
      },
    ],
    'caries_suspicions': [
      {
        'caries_id': 'caries_ai_35',
        'associated_fdi': 35,
        'severity': 'moderada',
        'confidence': 0.88,
      }
    ],
    'reviewed_findings': [
      {
        'type': 'MANUAL_FINDING',
        'fdi': 46,
        'label': 'Pérdida ósea localizada',
        'origin': 'Odontólogo',
      }
    ]
  };

  testWidgets('O046VisualOdontogramScreen initializes with radiographId and renders teeth', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: O046VisualOdontogramScreen(
          patientId: 'patient_test_01',
          radiographId: 'rad_test_uuid_456',
          analysisId: 'pano_anal_test_123',
          radiographAnalysis: sampleAnalysisData,
          initialToothFdi: 35,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify header / title
    expect(find.text('Odontograma'), findsOneWidget);
    expect(find.text('Seleccionar Pieza'), findsOneWidget);

    // Verify Pieza 35 is selected and shows AI finding
    expect(find.textContaining('35'), findsWidgets);
    expect(find.text('Hallazgo IA Activo'), findsOneWidget);

    // Tap on tooth 46 in bottom odontogram
    final tooth46Finder = find.byKey(const Key('tooth_btn_46'));
    expect(tooth46Finder, findsOneWidget);
    await tester.tap(tooth46Finder);
    await tester.pumpAndSettle();

    // Should now display manual finding badge for tooth 46
    expect(find.text('Hallazgo Clínico (Manual)'), findsOneWidget);
  });

  testWidgets('O009AddTreatmentScreen forwards radiographId properly', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: O009AddTreatmentScreen(
          patientId: 'patient_test_01',
          analysisId: 'pano_anal_test_123',
          radiographId: 'rad_test_uuid_456',
          radiographAnalysis: sampleAnalysisData,
          initialToothFdi: 35,
          initialProcedureName: 'Extracción Simple',
          initialPrice: 100.0,
          treatmentRepository: FakeTreatmentRepository(),
          budgetRepository: FakeBudgetRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Tratamiento'), findsWidgets);
    expect(find.textContaining('35'), findsWidgets);
  });
}
