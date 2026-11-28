import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o065_findings_review_screen.dart';

class _V4ExpMockRadiographRepository extends RadiographRepository {
  final Map<String, dynamic> analysisPayload;
  Map<String, dynamic>? savedReview;
  Map<String, dynamic>? lastReviewPayload;

  _V4ExpMockRadiographRepository({
    required this.analysisPayload,
  });

  @override
  Future<Map<String, dynamic>> getRadiographAnalysis(
    String radiographId, {
    String? analysisRunId,
  }) async =>
      analysisPayload;

  @override
  Future<Map<String, dynamic>> analyzeRadiograph(String radiographId) async =>
      analysisPayload;

  @override
  Future<Map<String, dynamic>?> getRadiographReview(String radiographId) async =>
      savedReview;

  @override
  Future<Map<String, dynamic>> reviewRadiographFindings(
    String radiographId,
    Map<String, dynamic> payload,
  ) async {
    lastReviewPayload = payload;
    savedReview = payload;
    return payload;
  }

  @override
  Future<Uint8List?> getRadiographImageBytes(String imageUrlOrId) async {
    return Uint8List.fromList([
      137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
      0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137,
      0, 0, 0, 10, 73, 68, 65, 84, 120, 156, 99, 0, 1, 0, 0, 5,
      0, 1, 13, 10, 45, 180, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
    ]);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final expQaAnalysis = <String, dynamic>{
    'analysis_id': 'ana-v4-exp-01',
    'analysis_run_id': 'run-v4-exp-01',
    'contract_version': '2.0.0',
    'status': 'PARTIAL',
    'active_models_operational': 4,
    'image_url': '/api/v1/media/radiographs/qa_sample.png',
    'image_metadata': {'width': 1600, 'height': 800, 'aspect_ratio': 2.0},
    'teeth': [
      {'fdi': '36', 'confidence': 0.94, 'box': [300, 400, 420, 620]},
    ],
    'caries_suspicions': [
      {
        'caries_id': 'c_v4_36',
        'associated_fdi': '36',
        'confidence': 0.89,
        'box': [320, 430, 370, 490],
        'severity_assessment': {
          'status': 'BLOCKED_PROVENANCE',
          'classification_enabled': false,
          'predicted_severity': null,
          'clinical_use_blocked': true,
        },
      },
    ],
    'other_findings': <dynamic>[],
    'clinical_governance': {
      'severity_status': 'BLOCKED_PROVENANCE',
      'severity_classification_enabled': false,
      'clinical_certification': false,
    },
    'experimental_dual_roi_5ia': {
      'scope': 'EXPERIMENTAL_ISOLATED_UNVALIDATED_NOT_FOR_CLINICAL_USE',
      'qa_only': true,
      'clinical_certification': false,
      'policy_id': 'DUAL_ROI_MAX_SEVERITY_V1',
      'lesion_dual_roi_decisions': [
        {
          'detection_id': 'c_v4_36',
          'associated_fdi': '36',
          'policy_id': 'DUAL_ROI_MAX_SEVERITY_V1',
          'suggested_severity': 'D3',
          'concordance_status': 'MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW',
          'major_discrepancy_flag': true,
          'efficientnet_version': 'VERSION_A3_2_INTEGRACION_20261122',
          'efficientnet_sha256':
              '6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc',
          'experimental_status': 'EXPERIMENTAL_QA_ONLY_UNVALIDATED',
          'clinical_gate_preserved': 'BLOCKED_PROVENANCE',
          'roi_a': {
            'strategy': 'A_Tooth_Crown65',
            'predicted_class': 'D1',
            'confidence_uncalibrated': 0.62,
          },
          'roi_b': {
            'strategy': 'E_AttUNet_Mask_20pct',
            'predicted_class': 'D3',
            'confidence_uncalibrated': 0.78,
          },
        },
      ],
    },
  };

  test('Modalidad experimental QA en ApiConfig esta desactivada por defecto', () {
    expect(ApiConfig.experimental5iaQaEnabled, isFalse);
  });

  testWidgets(
      'O-006 muestra sugerencia experimental D3 conservando BLOCKED_PROVENANCE y permite correccion manual D2 con severity_source ODONTOLOGO',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final repo = _V4ExpMockRadiographRepository(analysisPayload: expQaAnalysis);
    const storage = FlutterSecureStorage();
    final budgetRepo =
        BudgetRepository(dio: Dio(), secureStorage: storage, isTest: true);
    final treatmentRepo = TreatmentRepository(dio: Dio(), secureStorage: storage);

    await tester.pumpWidget(
      MaterialApp(
        home: O032AiPanoramicViewerScreen(
          radiographId: 'rad-v4-01',
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA V4',
          imageUrl: '/api/v1/media/radiographs/qa_sample.png',
          repository: repo,
          treatmentRepository: treatmentRepo,
          budgetRepository: budgetRepo,
          initialAnalysis: expQaAnalysis,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Muestra estado clínico Fail-Closed + sugerencia experimental QA sin confirmar automáticamente
    expect(find.textContaining('referencia experimental QA Doble-ROI activa'),
        findsOneWidget);
    expect(find.text('Exp. D3 · Por validar'), findsWidgets);
    expect(find.textContaining('Sugerencia experimental QA (DUAL_ROI_MAX_SEVERITY_V1): D3'),
        findsOneWidget);
    expect(find.textContaining('ROI Dental: D1 · ROI Focal: D3'), findsOneWidget);

    // 2. El odontólogo edita en O-009, vincula procedimiento y corrige a D2 manualmente
    final editBtn = find.byIcon(Icons.edit_outlined).first;
    await tester.ensureVisible(editBtn);
    await tester.tap(editBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('o009_search_catalog_field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resina Compuesta').first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('o009_sev_D2')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('add_to_budget_btn')));
    await tester.tap(find.byKey(const Key('add_to_budget_btn')));
    await tester.pumpAndSettle();

    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save_review_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('approve_validation_btn')));
    await tester.pumpAndSettle();

    final savedList = repo.lastReviewPayload?['reviewed_findings'] as List<dynamic>?;
    expect(savedList, isNotNull);
    expect(savedList!.length, 1);
    final item = Map<String, dynamic>.from(savedList.first as Map);
    expect(item['caries_id'], 'c_v4_36');
    expect(item['severity'], 'D2');
    expect(item['ai_severity'], isNull); // Compuerta oficial intacta
    expect(item['severity_source'], 'ODONTOLOGO');
    expect(item['experimental_suggested_severity'], 'D3');
    expect(item['experimental_reference']?['roi_a_prediction'], 'D1');
    expect(item['experimental_reference']?['roi_b_prediction'], 'D3');
  });

  testWidgets(
      'O-065 diferencia claramente sugerencia experimental pendiente vs confirmada/corregida por odontologo',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(
      MaterialApp(
        home: O065FindingsReviewScreen(
          radiographId: 'rad-v4-01',
          patientId: 'pat-qa-01',
          patientName: 'Paciente QA V4',
          analysisData: expQaAnalysis,
          reviewedActions: const {
            'c_v4_36': {
              'caries_id': 'c_v4_36',
              'action': 'CORRECTED',
              'tooth_fdi': 36,
              'severity': 'D2',
              'ai_severity': null,
              'severity_status': 'PROFESSIONAL_CORRECTED',
              'severity_source': 'ODONTOLOGO',
              'experimental_suggested_severity': 'D3',
              'experimental_dentist_alignment':
                  'CORRECTED_VS_EXPERIMENTAL_SUGGESTION',
            },
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Severidad: D2 · Corregida (Odontólogo)'), findsOneWidget);
    expect(find.textContaining('ROI Dental: D1 · ROI Focal: D3'), findsOneWidget);
  });
}
