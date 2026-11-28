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

class _V5ExpMockRadiographRepository extends RadiographRepository {
  final Map<String, dynamic> analysisPayload;
  Map<String, dynamic>? savedReview;
  Map<String, dynamic>? lastReviewPayload;

  _V5ExpMockRadiographRepository({required this.analysisPayload});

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

  test('ApiConfig.isExperimental5iaQaAllowedForConfig exige simultáneamente flag, host QA autorizado y puerto 8005', () {
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: true,
        url: 'http://10.0.2.2:8005',
        envName: 'testing',
      ),
      isTrue,
    );
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: true,
        url: 'http://127.0.0.1:8005',
        envName: 'qa',
      ),
      isTrue,
    );
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: true,
        url: 'http://localhost:8005',
        envName: 'development',
      ),
      isTrue,
    );

    // Rechaza host arbitrario aunque utilice puerto 8005 (defecto V4 corregido)
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: true,
        url: 'http://api.dentiscan.pe:8005',
        envName: 'testing',
      ),
      isFalse,
    );
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: true,
        url: 'http://192.168.1.50:8005',
        envName: 'testing',
      ),
      isFalse,
    );

    // Rechaza puerto incorrecto, esquema https, bandera desactivada o entorno productivo/desconocido
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: true,
        url: 'http://10.0.2.2:8000',
        envName: 'testing',
      ),
      isFalse,
    );
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: true,
        url: 'https://10.0.2.2:8005',
        envName: 'testing',
      ),
      isFalse,
    );
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: false,
        url: 'http://10.0.2.2:8005',
        envName: 'testing',
      ),
      isFalse,
    );
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: true,
        url: 'http://10.0.2.2:8005',
        envName: 'production',
      ),
      isFalse,
    );
    expect(
      ApiConfig.isExperimental5iaQaAllowedForConfig(
        flagEnabled: true,
        url: 'http://10.0.2.2:8005',
        envName: 'staging_unknown',
      ),
      isFalse,
    );
  });

  Map<String, dynamic> buildV5ExperimentalAnalysis({
    required String suggestedSev,
    required String roiAPred,
    required double roiAConf,
    required String roiBPred,
    required double roiBConf,
    required String reason,
  }) {
    final bool isTie = roiAConf == roiBConf;
    final double selConf = roiAConf >= roiBConf ? roiAConf : roiBConf;
    final String selBranch = roiAConf > roiBConf
        ? 'ROI_A'
        : (roiBConf > roiAConf ? 'ROI_B' : 'ROI_B');
    return {
      'status': 'PARTIAL',
      'active_models_operational': 4,
      'analysis_id': 'anal_v5_ui_001',
      'analysis_run_id': '11111111-1111-1111-1111-111111111111',
      'image_url': '/api/v1/media/radiographs/qa_sample.png',
      'image_metadata': {'width': 1600, 'height': 800, 'aspect_ratio': 2.0},
      'clinical_governance': {'severity_status': 'BLOCKED_PROVENANCE'},
      'teeth': [
        {
          'fdi': '36',
          'confidence': 0.92,
          'box': [200, 200, 320, 420],
        },
      ],
      'caries_suspicions': [
        {
          'caries_id': 'c1',
          'associated_fdi': '36',
          'confidence': 0.78,
          'box': [230, 250, 280, 310],
          'severity_assessment': {
            'classification_enabled': false,
            'status': 'BLOCKED_PROVENANCE',
            'predicted_severity': null,
            'clinical_use_blocked': true,
          },
        },
      ],
      'other_findings': <dynamic>[],
      'experimental_dual_roi_5ia': {
        'qa_only': true,
        'clinical_certification': false,
        'policy_id': 'DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1',
        'policy_version': '1.0.0',
        'experimental_internal_run_id': 'exp5ia_ui001',
        'lesion_dual_roi_decisions': [
          {
            'detection_id': 'c1',
            'associated_fdi': '36',
            'analysis_run_id': '11111111-1111-1111-1111-111111111111',
            'experimental_internal_run_id': 'exp5ia_ui001',
            'policy_id': 'DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1',
            'policy_version': '1.0.0',
            'suggested_severity': suggestedSev,
            'selected_confidence': selConf,
            'selected_branch': selBranch,
            'selection_reason': reason,
            'is_confidence_tie': isTie,
            'major_discrepancy_flag': true,
            'concordance_status': 'MAJOR_DISCREPANCY_GE2_REQUIRES_REVIEW',
            'efficientnet_version': 'VERSION_A3_2_INTEGRACION_20261122',
            'efficientnet_sha256':
                '6554f71223d0438d4c4f908e66eca2e2a89fe7125fda38f7a46c83bb380c1adc',
            'roi_a': {
              'strategy': 'A_Tooth_Crown65',
              'predicted_class': roiAPred,
              'confidence_uncalibrated': roiAConf,
            },
            'roi_b': {
              'strategy': 'E_AttUNet_Mask_20pct',
              'predicted_class': roiBPred,
              'confidence_uncalibrated': roiBConf,
            },
          },
        ],
      },
    };
  }

  testWidgets('Consistencia O-006, O-009 y O-065 al corregir sugerencia experimental (D2 · Corregida (Odontólogo))', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final analysis = buildV5ExperimentalAnalysis(
      suggestedSev: 'D1',
      roiAPred: 'D1',
      roiAConf: 0.90,
      roiBPred: 'D4',
      roiBConf: 0.65,
      reason: 'HIGHER_CONFIDENCE_A',
    );
    final repo = _V5ExpMockRadiographRepository(analysisPayload: analysis);
    const storage = FlutterSecureStorage();
    final budgetRepo = BudgetRepository(dio: Dio(), secureStorage: storage, isTest: true);
    final txRepo = TreatmentRepository(dio: Dio(), secureStorage: storage);

    await tester.pumpWidget(
      MaterialApp(
        home: O032AiPanoramicViewerScreen(
          patientId: 'pat_v5',
          patientName: 'Paciente QA V5',
          radiographId: 'rad_v5',
          imageUrl: '/api/v1/media/radiographs/qa_sample.png',
          initialAnalysis: analysis,
          repository: repo,
          treatmentRepository: txRepo,
          budgetRepository: budgetRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1'), findsOneWidget);
    expect(find.textContaining('mayor confianza ROI Dental'), findsOneWidget);
    expect(find.text('Exp. D1 · Por validar'), findsWidgets);

    final editBtn = find.byIcon(Icons.edit_outlined).first;
    await tester.ensureVisible(editBtn);
    await tester.tap(editBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('o009_sev_D2')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('add_to_budget_btn')));
    await tester.tap(find.byKey(const Key('add_to_budget_btn')));
    await tester.pumpAndSettle();

    // En V4 mostraba erróneamente "D2 · Confirmado"; en V5 O-006 muestra exactamente "D2 · Corregida (Odontólogo)"
    expect(find.text('D2 · Corregida (Odontólogo)'), findsWidgets);

    // Renderizar O-065 con el mismo dictamen guardado y validar coincidencia exacta de etiqueta
    await tester.pumpWidget(
      MaterialApp(
        home: O065FindingsReviewScreen(
          patientId: 'pat_v5',
          patientName: 'Paciente QA V5',
          radiographId: 'rad_v5',
          analysisData: analysis,
          reviewedActions: const {
            'c1': {
              'caries_id': 'c1',
              'action': 'CORRECTED',
              'visual_status': 'EDITED',
              'tooth_fdi': 36,
              'severity': 'D2',
              'ai_severity': null,
              'severity_status': 'PROFESSIONAL_CORRECTED',
              'severity_source': 'ODONTOLOGO',
              'experimental_suggested_severity': 'D1',
              'experimental_dentist_alignment': 'CORRECTED_VS_EXPERIMENTAL_SUGGESTION',
            },
          },
          manualLesions: const [],
          additionalTreatments: const [],
          manualSeverity: const {'c1': 'D2'},
          severityStatus: const {'c1': 'PROFESSIONAL_CORRECTED'},
          manualPriority: const {'c1': 'MEDIA'},
          customDescriptions: const {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Severidad: D2 · Corregida (Odontólogo)'), findsOneWidget);
    expect(find.textContaining('DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1'), findsOneWidget);
    expect(find.text('Severidad IA: Sin severidad IA · Por definir'), findsOneWidget);
  });

  testWidgets('Consistencia O-006 y O-065 cuando el odontólogo confirma exactamente la sugerencia experimental', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final analysis = buildV5ExperimentalAnalysis(
      suggestedSev: 'D3',
      roiAPred: 'D1',
      roiAConf: 0.30,
      roiBPred: 'D3',
      roiBConf: 0.30,
      reason: 'EQUAL_CONFIDENCE_HIGHER_SEVERITY_B',
    );
    final repo = _V5ExpMockRadiographRepository(analysisPayload: analysis);
    const storage = FlutterSecureStorage();
    final budgetRepo = BudgetRepository(dio: Dio(), secureStorage: storage, isTest: true);
    final txRepo = TreatmentRepository(dio: Dio(), secureStorage: storage);

    await tester.pumpWidget(
      MaterialApp(
        home: O032AiPanoramicViewerScreen(
          patientId: 'pat_v5_conf',
          patientName: 'Paciente QA V5',
          radiographId: 'rad_v5_conf',
          imageUrl: '/api/v1/media/radiographs/qa_sample.png',
          initialAnalysis: analysis,
          repository: repo,
          treatmentRepository: txRepo,
          budgetRepository: budgetRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('empate de confianza -> mayor severidad'), findsOneWidget);
    final editBtn = find.byIcon(Icons.edit_outlined).first;
    await tester.ensureVisible(editBtn);
    await tester.tap(editBtn);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('o009_sev_D3')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('add_to_budget_btn')));
    await tester.tap(find.byKey(const Key('add_to_budget_btn')));
    await tester.pumpAndSettle();

    expect(find.text('D3 · Confirmada (Odontólogo)'), findsWidgets);

    await tester.pumpWidget(
      MaterialApp(
        home: O065FindingsReviewScreen(
          patientId: 'pat_v5_conf',
          patientName: 'Paciente QA V5',
          radiographId: 'rad_v5_conf',
          analysisData: analysis,
          reviewedActions: const {
            'c1': {
              'caries_id': 'c1',
              'action': 'CONFIRMED',
              'visual_status': 'ACCEPTED',
              'tooth_fdi': 36,
              'severity': 'D3',
              'ai_severity': null,
              'severity_status': 'PROFESSIONAL_CONFIRMED',
              'severity_source': 'ODONTOLOGO',
              'experimental_suggested_severity': 'D3',
            },
          },
          manualLesions: const [],
          additionalTreatments: const [],
          manualSeverity: const {'c1': 'D3'},
          severityStatus: const {'c1': 'PROFESSIONAL_CONFIRMED'},
          manualPriority: const {'c1': 'MEDIA'},
          customDescriptions: const {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Severidad: D3 · Confirmada (Odontólogo)'), findsOneWidget);
  });
}
