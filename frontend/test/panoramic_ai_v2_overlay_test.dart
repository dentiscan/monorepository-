import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';
import 'package:frontend/features/radiographs/utils/dental_spanish_nomenclature.dart';

void main() {
  test('DentalSpanishNomenclature maps all representative Findings V29 classes cleanly', () {
    expect(DentalSpanishNomenclature.translateFinding('bone_loss'), 'Pérdida ósea');
    expect(DentalSpanishNomenclature.translateFinding('abcess'), 'Absceso (abcess)');
    expect(DentalSpanishNomenclature.translateFinding('condyle'), 'Cóndilo mandibular');
    expect(DentalSpanishNomenclature.translateFinding('furcation_involvement'), 'Compromiso de furca');
    expect(DentalSpanishNomenclature.translateFinding('grossly_decayed_tooth'), 'Destrucción cariosa extensa');
    expect(DentalSpanishNomenclature.translateFinding('shortened_rct'), 'Endodoncia subobturada / acortada');
    expect(DentalSpanishNomenclature.translateFinding('root_canal_beyond_apex'), 'Sobreobturación endodóntica');
    expect(DentalSpanishNomenclature.translateFinding('residual_root'), 'Resto radicular');
    expect(DentalSpanishNomenclature.translateFinding('missing_teeth'), 'Espacio edéntulo / ausencia');
  });

  testWidgets('PanoramicOverlayPainter renders Tooth V12 polygons, Findings polygons, Attention masks, and null FDI without crashing', (tester) async {
    final ctrl = TransformationController();
    final teeth = [
      {
        'fdi': '36',
        'confidence': 0.91,
        'box_normalized': {'x1_norm': 0.2, 'y1_norm': 0.55, 'x2_norm': 0.28, 'y2_norm': 0.78},
        'polygon_normalized': [
          [0.21, 0.56],
          [0.27, 0.56],
          [0.27, 0.77],
          [0.21, 0.77],
        ],
      }
    ];
    final caries = [
      {
        'caries_id': 'c1',
        'associated_fdi': null,
        'confidence': 0.68,
        'box_normalized': {'x1_norm': 0.45, 'y1_norm': 0.60, 'x2_norm': 0.49, 'y2_norm': 0.66},
        'segmentation_mask': {
          'polygons_normalized': [
            [
              [0.46, 0.61],
              [0.48, 0.61],
              [0.48, 0.65],
              [0.46, 0.65],
            ]
          ]
        },
        'severity_assessment': {
          'status': 'BLOCKED_PROVENANCE',
          'classification_enabled': false,
          'predicted_severity': null,
        }
      }
    ];
    final findings = [
      {
        'finding_id': 'f1',
        'finding_type': 'bone_loss',
        'display_name_es': 'Perdida osea',
        'confidence': 0.74,
        'box_normalized': {'x1_norm': 0.18, 'y1_norm': 0.62, 'x2_norm': 0.30, 'y2_norm': 0.80},
        'polygon_normalized': [
          [0.19, 0.63],
          [0.29, 0.63],
          [0.29, 0.79],
          [0.19, 0.79],
        ],
      }
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 400,
            child: CustomPaint(
              painter: PanoramicOverlayPainter(
                teeth: teeth,
                caries: caries,
                cariesForMasks: caries,
                showMasks: true,
                otherFindings: findings,
                imageWidth: 1000,
                imageHeight: 500,
                transformationController: ctrl,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CustomPaint), findsWidgets);
    ctrl.dispose();
  });
}
