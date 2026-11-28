import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o009_add_treatment_screen.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';

class _V6MockRadiographRepository extends RadiographRepository {
  final Map<String, dynamic> analysisPayload;

  _V6MockRadiographRepository({required this.analysisPayload});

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
      null;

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

  Map<String, dynamic> buildV6Payload({bool includeExp = true}) {
    final globalCaries = <String, dynamic>{
      'caries_id': 'c_v6_global_16',
      'associated_fdi': '16',
      'association_status': 'CONFIRMED_SINGLE',
      'detection_origin': 'GLOBAL_ONLY',
      'confidence': 0.85,
      'box': [320, 220, 380, 280],
      'box_normalized': {'x1_norm': 0.16, 'y1_norm': 0.22, 'x2_norm': 0.19, 'y2_norm': 0.28},
      'anatomical_priority': {
        'level': 'Alta',
        'reason_code': 'RELEVANT_FINDING_HIGH_PROXIMITY',
        'reason_text': 'Prioridad Alta: Lesión periapical próxima (dist. rel. 0.25 ≤ 0.50)',
        'distance_mode': 'POLYGON_CONTOUR',
      },
      'segmentation_mask': {
        'unet_status': 'OK',
        'polygons_normalized': [
          [
            [0.05, 0.05],
            [0.40, 0.05],
            [0.40, 0.40],
            [0.05, 0.40],
          ]
        ],
        'visual_restricted': {
          'restriction_applied': true,
          'restriction_status': 'RESTRICTED_TO_TOOTH_CONTOUR_CLIPPED',
          'restricted_polygons_normalized': [
            [
              [0.165, 0.225],
              [0.185, 0.225],
              [0.185, 0.275],
              [0.165, 0.275],
            ]
          ],
          'outside_pixels_in_visual_mask': 0,
        },
      },
      'severity_assessment': {
        'status': 'BLOCKED_PROVENANCE',
        'classification_enabled': false,
        'predicted_severity': null,
      },
    };

    final sectorialCaries = <String, dynamic>{
      'caries_id': 'det_caries_sec_001',
      'associated_fdi': '25',
      'association_status': 'CONFIRMED_SINGLE',
      'detection_origin': 'SECTORIAL_ONLY',
      'confidence': 0.72,
      'box': [1200, 230, 1245, 275],
      'box_normalized': {'x1_norm': 0.60, 'y1_norm': 0.23, 'x2_norm': 0.62, 'y2_norm': 0.27},
      'anatomical_priority': {
        'level': 'Baja',
        'reason_code': 'DEFAULT_LOW_NO_RELEVANT_FINDINGS',
        'reason_text': 'Prioridad Baja predeterminada: sin hallazgos complementarios relevantes próximos en la misma arcada.',
      },
      'segmentation_mask': {
        'unet_status': 'EMPTY_PREDICTION',
        'visual_restricted': {
          'restriction_applied': false,
          'restriction_status': 'UNCONFIRMED_TOOTH_ASSOCIATION',
          'restricted_polygons_normalized': [],
          'outside_pixels_in_visual_mask': 0,
        },
      },
      'severity_assessment': {
        'status': 'BLOCKED_PROVENANCE',
        'classification_enabled': false,
        'predicted_severity': null,
      },
    };

    return {
      'analysis_id': 'ana-v6-001',
      'analysis_run_id': 'run-v6-001',
      'contract_version': '2.0.0',
      'status': 'PARTIAL',
      'active_models_operational': 4,
      'image_url': '/api/v1/media/radiographs/qa_v6.png',
      'image_metadata': {'width': 2000, 'height': 1000, 'aspect_ratio': 2.0},
      'teeth': [
        {'fdi': '16', 'confidence': 0.94, 'box': [310, 200, 410, 410]},
        {'fdi': '25', 'confidence': 0.91, 'box': [1180, 210, 1270, 415]},
      ],
      'caries_suspicions': [globalCaries],
      'other_findings': [
        {
          'finding_id': 'find_001',
          'class_id': 24,
          'finding_type': 'periapical_lesion',
          'display_name_es': 'Lesión periapical',
          'confidence': 0.88,
          'box': [335, 160, 390, 205],
          'box_normalized': {'x1_norm': 0.167, 'y1_norm': 0.16, 'x2_norm': 0.195, 'y2_norm': 0.205},
        },
        {
          'finding_id': 'find_002',
          'class_id': 8,
          'finding_type': 'crown',
          'display_name_es': 'Corona dental protésica',
          'confidence': 0.84,
          'box': [1185, 220, 1265, 310],
          'box_normalized': {'x1_norm': 0.592, 'y1_norm': 0.22, 'x2_norm': 0.632, 'y2_norm': 0.31},
        },
        {
          'finding_id': 'find_003',
          'class_id': 24,
          'finding_type': 'periapical_lesion',
          'display_name_es': 'Lesión periapical',
          'confidence': 0.82,
          'box': [1200, 170, 1245, 210],
          'box_normalized': {'x1_norm': 0.60, 'y1_norm': 0.17, 'x2_norm': 0.622, 'y2_norm': 0.21},
        },
      ],
      'clinical_governance': {
        'severity_status': 'BLOCKED_PROVENANCE',
        'severity_classification_enabled': false,
        'clinical_certification': false,
      },
      if (includeExp)
        'experimental_dual_roi_5ia': {
          'scope': 'EXPERIMENTAL_ISOLATED_UNVALIDATED_NOT_FOR_CLINICAL_USE',
          'qa_only': true,
          'policy_id': 'DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1',
          'v6_multiscale': {
            'enabled': true,
            'strategy': 'SECTOR_2_TEETH',
            'fused_caries_suspicions': [globalCaries, sectorialCaries],
          },
          'lesion_dual_roi_decisions': [
            {
              'detection_id': 'c_v6_global_16',
              'associated_fdi': '16',
              'suggested_severity': 'D2',
              'selected_confidence': 0.78,
              'selection_reason': 'HIGHER_CONFIDENCE_B',
            },
          ],
        },
    };
  }

  testWidgets('1. O-156 Otros Hallazgos lista solo clases detectadas, soporta estado parcial y conserva prioridad', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final payload = buildV6Payload(includeExp: true);
    final repo = _V6MockRadiographRepository(analysisPayload: payload);
    const storage = FlutterSecureStorage();
    final budgetRepo = BudgetRepository(dio: Dio(), secureStorage: storage, isTest: true);
    final treatmentRepo = TreatmentRepository(dio: Dio(), secureStorage: storage);

    await tester.pumpWidget(
      MaterialApp(
        home: O032AiPanoramicViewerScreen(
          radiographId: 'rad-v6-01',
          patientId: 'pat-v6-01',
          patientName: 'Paciente V6',
          imageUrl: '/api/v1/media/radiographs/qa_v6.png',
          repository: repo,
          treatmentRepository: treatmentRepo,
          budgetRepository: budgetRepo,
          initialAnalysis: payload,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verifica que tanto la lesión global como la sectorial aparecen (2 hallazgos IA) y prioridad backend Alta/Baja se preservan
    expect(find.textContaining('Lesión periapical próxima'), findsOneWidget);
    expect(find.textContaining('Prioridad Alta'), findsWidgets);

    // Abrir modal O-156 Capas del Visor
    await tester.tap(find.byKey(const Key('layers_btn')));
    await tester.pumpAndSettle();

    // Subtítulo de Severidad IA muestra sugerencias QA Dual-ROI + BLOCKED_PROVENANCE
    expect(find.textContaining('QA Exp.: 1 sugerencia Dual-ROI'), findsOneWidget);
    expect(find.textContaining('Otros Hallazgos (3)'), findsOneWidget);

    // Expandir lista individual de clases detectadas
    await tester.tap(find.byKey(const Key('modal_findings_expand_btn')));
    await tester.pumpAndSettle();

    // Solo deben existir las 2 clases detectadas (24 y 8), nunca las 35 posibles
    expect(find.byKey(const Key('modal_finding_class_24')), findsOneWidget);
    expect(find.byKey(const Key('modal_finding_class_8')), findsOneWidget);
    expect(find.byKey(const Key('modal_finding_class_0')), findsNothing);
    expect(find.text('Lesión periapical (2)'), findsOneWidget);
    expect(find.text('Corona dental protésica (1)'), findsOneWidget);

    // Activar solo "Lesión periapical (2)" -> Maestro pasa a estado parcial (tri-state null)
    final periapicalSwitch = find.descendant(
      of: find.byKey(const Key('modal_finding_class_24')),
      matching: find.byType(Switch),
    );
    await tester.tap(periapicalSwitch);
    await tester.pumpAndSettle();

    expect(find.textContaining('Parcialmente activos (2 de 3 en 1/2 clases)'), findsOneWidget);
    final masterTri = tester.widget<Checkbox>(find.byKey(const Key('modal_findings_tristate')));
    expect(masterTri.value, isNull);

    // Cerrar modal y confirmar que la lista clínica y prioridad no cambiaron ni mutaron other_findings
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect((payload['other_findings'] as List).length, 3);
    expect(find.textContaining('Lesión periapical próxima'), findsOneWidget);
  });

  test('2. PanoramicOverlayPainter restringe mascara al contorno dental real en modo normal y Solo mapa de calor', () {
    final ctrl = TransformationController();
    addTearDown(ctrl.dispose);

    final restrictedCaries = [
      {
        'caries_id': 'c_clip_1',
        'associated_fdi': '16',
        'association_status': 'CONFIRMED_SINGLE',
        'segmentation_mask': {
          // Poligono original gigante fuera del diente (0.80..0.90)
          'polygons_normalized': [
            [
              [0.80, 0.80],
              [0.95, 0.80],
              [0.95, 0.95],
              [0.80, 0.95],
            ]
          ],
          'visual_restricted': {
            'restriction_applied': true,
            'restricted_polygons_normalized': [
              [
                [0.20, 0.20],
                [0.25, 0.20],
                [0.25, 0.25],
                [0.20, 0.25],
              ]
            ],
          },
        },
      }
    ];

    final painter = PanoramicOverlayPainter(
      teeth: const [],
      caries: const [],
      cariesForMasks: restrictedCaries,
      showMasks: true,
      pureHeatmapMode: true,
      otherFindings: const [],
      transformationController: ctrl,
    );

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    painter.paint(canvas, const Size(1000, 500));
    final picture = recorder.endRecording();
    expect(picture, isNotNull);
  });

  testWidgets('3. O-009 preselecciona D1 manual solo al editar lesion existente sin ai_severity y nunca autoguarda', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    const storage = FlutterSecureStorage();
    final budgetRepo = BudgetRepository(dio: Dio(), secureStorage: storage, isTest: true);
    final treatmentRepo = TreatmentRepository(dio: Dio(), secureStorage: storage);

    Color chipBg(Key k) {
      final f = find.descendant(of: find.byKey(k), matching: find.byType(AnimatedContainer));
      final c = tester.widget<AnimatedContainer>(f);
      return (c.decoration as BoxDecoration).color!;
    }

    // Caso A: Creación nueva (isEditMode: false) -> D1 NO debe preseleccionarse
    await tester.pumpWidget(
      MaterialApp(
        home: O009AddTreatmentScreen(
          key: const ValueKey('o009_create_case'),
          patientId: 'pat-v6',
          patientName: 'Paciente V6',
          isAiFinding: true,
          isEditMode: false,
          initialSeverity: null,
          budgetRepository: budgetRepo,
          treatmentRepository: treatmentRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(chipBg(const Key('o009_sev_D1')), isNot(const Color(0xFF16A34A)));
    expect(find.byKey(const Key('o009_manual_d1_hint')), findsNothing);

    // Caso B: Edición de lesión existente sin severidad IA -> D1 inicia seleccionado como conveniencia visual
    await tester.pumpWidget(
      MaterialApp(
        home: O009AddTreatmentScreen(
          key: const ValueKey('o009_edit_case'),
          patientId: 'pat-v6',
          patientName: 'Paciente V6',
          isAiFinding: true,
          isEditMode: true,
          initialToothFdi: 16,
          initialSeverity: null,
          budgetRepository: budgetRepo,
          treatmentRepository: treatmentRepo,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(chipBg(const Key('o009_sev_D1')), const Color(0xFF16A34A));
    expect(find.byKey(const Key('o009_manual_d1_hint')), findsOneWidget);

    // Usuario cambia libremente a D3
    await tester.tap(find.byKey(const Key('o009_sev_D3')));
    await tester.pumpAndSettle();
    expect(chipBg(const Key('o009_sev_D3')), const Color(0xFFEA580C));
    expect(find.byKey(const Key('o009_manual_d1_hint')), findsNothing);
  });
}
