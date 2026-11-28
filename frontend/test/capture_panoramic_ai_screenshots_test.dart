import 'dart:typed_data';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o058_processing_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o145_reassign_patient_screen.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o093_no_patient_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o056_incompatible_file_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o057_file_too_large_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o054_anonymization_failed_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o053_radiograph_protection_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o059_analysis_interrupted_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o135_anonymization_record_modal.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';

class FakeAuthController extends AuthController {
  @override
  AuthState build() => const AuthState(
        isAuthenticated: true,
        userData: {
          'user': {'email': 'dr.controlled.qa@dentiscan.pe', 'role': 'DENTIST'},
          'dentist': {'first_name': 'Dr. Carlos', 'last_name': 'Valdivia QA', 'cop_number': '988771'},
          'patient': {'clinic_name': 'Clínica Dental Controlada QA', 'clinic_id': '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8'},
        },
      );

  @override
  Future<void> fetchProfile() async {}
}

class MockTreatmentRepositoryForOdontogram extends TreatmentRepository {
  @override
  Future<List<Map<String, dynamic>>> getProcedures({
    bool activeOnly = true,
    String? category,
    String? search,
  }) async {
    return [
      {
        'id': 'proc-caries',
        'name': 'Restauración Resina Fotocurable',
        'category': 'OPERATORIA',
        'price': 120.0,
        'currency': 'PEN',
        'is_active': true,
      }
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> getPatientTreatments(
    String patientId, {
    String? statusFilter,
    int? toothNumber,
  }) async {
    return [
      {
        'id': 'treat-ai-34',
        'tooth_number': 34,
        'procedure_name': 'Caries Dental Esmalte D2 (Confirmada Odontólogo)',
        'price': 120.0,
        'surface': 'O',
        'status': 'PLANNED',
        'notes': 'Hallazgo IA validado por odontólogo (Confianza 94.2%, U-Net 1420 px)',
        'created_at': DateTime.now().toIso8601String(),
      }
    ];
  }
}

class MockRadiographRepositoryForAI extends RadiographRepository {
  @override
  Future<Map<String, dynamic>> reviewRadiographFindings(
    String radiographId,
    Map<String, dynamic> reviewPayload,
  ) async {
    return {
      'status': 'SUCCESS',
      'radiograph_id': radiographId,
      'patient_id': reviewPayload['patient_id'] ?? '573b3b70-75bd-4f65-9ff0-047fd3416f22',
      'reviewed_findings_count': (reviewPayload['findings_review'] as List?)?.length ?? 1,
      'clinical_notes': reviewPayload['clinical_notes'] ?? 'Confirmado por odontólogo',
    };
  }

  @override
  Future<Map<String, dynamic>> getAnonymizationRecord(String radiographId) async {
    return {
      'id': radiographId,
      'anonymized_filename': 'anon_rad_qa_control_sha256.png',
      'procedure_version': 'v1.2.0-PHI-REMOVAL-PILLOW-PYDICOM',
      'anonymization_status': 'COMPLETED',
      'pixel_hash_sha256': '4FA66BD44823DF34FE5DF3047F51A312CE9730F49EA5E9CFC00E415D8578A6A3',
      'created_at': '2026-11-02T03:30:00Z',
      'ai_status': 'COMPLETED',
    };
  }
}

Widget buildTestScreen({required GlobalKey key, required Widget child}) {
  return RepaintBoundary(
    key: key,
    child: ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(FakeAuthController.new),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          fontFamily: 'Roboto',
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF0288D1),
            brightness: Brightness.dark,
            primary: const Color(0xFF0288D1),
            surface: const Color(0xFF0F172A),
          ),
          scaffoldBackgroundColor: const Color(0xFF0F172A),
        ),
        home: child,
      ),
    ),
  );
}

final Map<String, dynamic> sampleAnalysisData = {
  'analysis_id': 'pano_anal_qa_001',
  'request_id': 'req_qa_001',
  'pipeline': 'PANORAMIC',
  'status': 'COMPLETED',
  'image_metadata': {
    'width': 2048,
    'height': 1024,
    'aspect_ratio': 2.0,
  },
  'teeth': [
    {
      'fdi_number': 34,
      'label': 'tooth_34',
      'confidence': 0.98,
      'box_normalized': {'x1_norm': 0.65, 'y1_norm': 0.50, 'x2_norm': 0.75, 'y2_norm': 0.70},
    },
    {
      'fdi_number': 35,
      'label': 'tooth_35',
      'confidence': 0.97,
      'box_normalized': {'x1_norm': 0.55, 'y1_norm': 0.50, 'x2_norm': 0.64, 'y2_norm': 0.70},
    },
    {
      'fdi_number': 36,
      'label': 'tooth_36',
      'confidence': 0.96,
      'box_normalized': {'x1_norm': 0.44, 'y1_norm': 0.48, 'x2_norm': 0.54, 'y2_norm': 0.72},
    },
    {
      'fdi_number': 46,
      'label': 'tooth_46',
      'confidence': 0.95,
      'box_normalized': {'x1_norm': 0.25, 'y1_norm': 0.48, 'x2_norm': 0.35, 'y2_norm': 0.72},
    },
  ],
  'caries_suspicions': [
    {
      'caries_id': 'caries_1',
      'confidence': 0.942,
      'box_normalized': {
        'x1_norm': 0.67,
        'y1_norm': 0.53,
        'x2_norm': 0.73,
        'y2_norm': 0.65,
      },
      'associated_fdi': '34',
      'association_confidence': 0.96,
      'association_status': 'CONFIRMED',
      'segmentation_mask': {
        'polygons_normalized': [
          [
            [0.675, 0.540],
            [0.720, 0.545],
            [0.725, 0.630],
            [0.690, 0.645],
            [0.672, 0.600],
          ]
        ],
        'mask_area_pixels': 1420,
      },
      'severity_assessment': {
        'status': 'MODEL_NOT_READY',
        'classification_enabled': false,
        'disclaimer': 'EfficientNet-B0 en gobernanza fail-closed.',
      },
    },
  ],
  'other_findings': [
    {
      'finding_id': 'finding_1',
      'finding_type': 'periapical_lesion',
      'confidence': 0.88,
      'box_normalized': {
        'x1_norm': 0.68,
        'y1_norm': 0.72,
        'x2_norm': 0.73,
        'y2_norm': 0.80,
      },
      'clinical_status': 'PROVISIONAL_FINDING_REQUIRES_CONFIRMATION',
    },
  ],
  'summary': {
    'teeth_count': 4,
    'caries_count': 1,
    'other_findings_count': 1,
  },
  'clinical_governance': {
    'requires_odontological_confirmation': true,
    'severity_status': 'MODEL_NOT_READY',
  },
};

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData!.buffer.asUint8List();

      // Guardar en docs/screenshots
      final fileDocs = File('../docs/screenshots/$filename');
      fileDocs.parent.createSync(recursive: true);
      fileDocs.writeAsBytesSync(bytes);

      // Guardar en artifactDir para visualización directa en artifacts
      final fileArtifact = File('$artifactDir/$filename');
      fileArtifact.parent.createSync(recursive: true);
      fileArtifact.writeAsBytesSync(bytes);
    });
  }

  group('TAREA 19-PC: Evidencia Visual de los 12 Diseños Oficiales de Figma', () {
    // -------------------------------------------------------------------------
    // 1. O-123: Asociar radiografía (Búsqueda y selección de paciente)
    // -------------------------------------------------------------------------
    testWidgets('1. O-123 · Asociar radiografía (Figma 1984:83153)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O145ReassignPatientScreen(
            currentPatientId: '',
            currentPatientName: '',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o123_asociar_paciente.png');
    });

    // -------------------------------------------------------------------------
    // 2. O-145: Radiografía con paciente cambiado
    // -------------------------------------------------------------------------
    testWidgets('2. O-145 · Radiografía con paciente cambiado (Figma 1984:74231)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O030UploadRadiographScreen(
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            patientName: 'Carlos Mendoza',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o145_paciente_cambiado.png');
    });

    // -------------------------------------------------------------------------
    // 3. O-007: Subir Radiografía (Formulario principal)
    // -------------------------------------------------------------------------
    testWidgets('3. O-007 · Subir Radiografía (Figma 1984:73966)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const O030UploadRadiographScreen(
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            patientName: 'Carlos Mendoza',
          ),
        ),
      );
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen));
      (state as dynamic).processSelectedFile(
        'panoramica_clinica.jpg',
        Uint8List.fromList([
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
          0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
          0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
          0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
          0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
          0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
          0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
          0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
          0x42, 0x60, 0x82,
        ]),
        3400000,
      );
      await tester.pumpAndSettle();

      final notesField = find.byType(TextField);
      if (notesField.evaluate().isNotEmpty) {
        await tester.enterText(notesField.first, 'Control pre-ortodoncia cuadrante 3 - sospecha caries 34');
        await tester.pumpAndSettle();
      }

      await saveScreenshot(tester, key, 'figma_o007_subir_radiografia.png');
    });

    // -------------------------------------------------------------------------
    // 4. O-053: Protección de radiografía (Anonimización exitosa)
    // -------------------------------------------------------------------------
    testWidgets('4. O-053 · Protección de radiografía (Figma 1984:74030)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: O053RadiographProtectionDialog(
                  radiographId: 'rad-qa-5501',
                  anonymizedFilename: 'anon_rad_qa_control_sha256.png',
                  patientName: 'Carlos Mendoza',
                  onContinueToAi: () {},
                  onViewRecord: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o053_proteccion_radiografia.png');
    });

    // -------------------------------------------------------------------------
    // 5. O-058: Procesando radiografía (Pipeline IA)
    // -------------------------------------------------------------------------
    testWidgets('5. O-058 · Procesando radiografía (Figma 1984:74141)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      final mockRepo = MockRadiographRepositoryForAI();

      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: O058ProcessingRadiographScreen(
            radiographId: 'rad-qa-5501',
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            patientName: 'Carlos Mendoza',
            imageUrl: '/api/v1/media/radiographs/sample.png',
            repository: mockRepo,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await saveScreenshot(tester, key, 'figma_o058_procesando_radiografia.png');
      await tester.pump(const Duration(seconds: 2));
    });

    // -------------------------------------------------------------------------
    // 6. O-059: Análisis interrumpido (Recuperación)
    // -------------------------------------------------------------------------
    testWidgets('6. O-059 · Análisis interrumpido (Figma 1984:74167)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const Scaffold(
            body: Center(
              child: O059AnalysisInterruptedDialog(
                failedStage: 'YOLO11-Findings Multiclase',
                errorMessage: 'Timeout en microservicio de inferencia de IA (:8008).',
                onRetry: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o059_analisis_interrumpido.png');
    });

    // -------------------------------------------------------------------------
    // 7. O-054: Anonimización fallida (Bloqueo de seguridad)
    // -------------------------------------------------------------------------
    testWidgets('7. O-054 · Anonimización fallida (Figma 1984:74061)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const Scaffold(
            body: Center(
              child: O054AnonymizationFailedDialog(
                errorMessage: 'No se pudieron despojar las etiquetas DICOM PHI (0010,0010 PatientName). Se bloquea el análisis.',
                onRetry: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o054_anonimizacion_fallida.png');
    });

    // -------------------------------------------------------------------------
    // 8. O-057: Archivo demasiado grande (> 20 MB)
    // -------------------------------------------------------------------------
    testWidgets('8. O-057 · Archivo demasiado grande (Figma 1984:74115)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const Scaffold(
            body: Center(
              child: O057FileTooLargeDialog(
                currentSizeMB: 24.8,
                onSelectAnother: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o057_archivo_demasiado_grande.png');
    });

    // -------------------------------------------------------------------------
    // 9. O-006: Visor de hallazgos IA
    // -------------------------------------------------------------------------
    testWidgets('9. O-006 · Visor de hallazgos IA (Figma 1984:83017)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockRepo = MockRadiographRepositoryForAI();
      final key = GlobalKey();

      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: O032AiPanoramicViewerScreen(
            radiographId: 'rad-qa-5501',
            patientId: '573b3b70-75bd-4f65-9ff0-047fd3416f22',
            patientName: 'Carlos Mendoza',
            imageUrl: '/api/v1/media/radiographs/sample.png',
            initialAnalysis: sampleAnalysisData,
            repository: mockRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o006_visor_hallazgos_ia.png');
    });

    // -------------------------------------------------------------------------
    // 10. O-135: Registro de anonimización (Trazabilidad PHI)
    // -------------------------------------------------------------------------
    testWidgets('10. O-135 · Registro de anonimización (Figma 1984:74217)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockRepo = MockRadiographRepositoryForAI();
      final key = GlobalKey();

      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: Scaffold(
            body: O135AnonymizationRecordModal(
              radiographId: 'rad-qa-5501',
              repository: mockRepo,
              initialRecord: const {
                'id': 'rad-qa-5501',
                'anonymized_filename': 'anon_rad_qa_control_sha256.png',
                'procedure_version': 'v1.2.0-PHI-REMOVAL-PILLOW-PYDICOM',
                'anonymization_status': 'COMPLETED',
                'pixel_hash_sha256': '4FA66BD44823DF34FE5DF3047F51A312CE9730F49EA5E9CFC00E415D8578A6A3',
                'created_at': '2026-11-02T03:30:00Z',
                'ai_status': 'COMPLETED',
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o135_registro_anonimizacion.png');
    });

    // -------------------------------------------------------------------------
    // 11. O-093: Radiografía sin paciente (Asociación obligatoria)
    // -------------------------------------------------------------------------
    testWidgets('11. O-093 · Radiografía sin paciente (Figma 1984:74192)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const Scaffold(
            body: Center(
              child: O093NoPatientDialog(
                onChoosePatient: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o093_radiografia_sin_paciente.png');
    });

    // -------------------------------------------------------------------------
    // 12. O-056: Archivo incompatible (Validación de formato)
    // -------------------------------------------------------------------------
    testWidgets('12. O-056 · Archivo incompatible (Figma 1984:74087)', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final key = GlobalKey();
      await tester.pumpWidget(
        buildTestScreen(
          key: key,
          child: const Scaffold(
            body: Center(
              child: O056IncompatibleFileDialog(
                filename: 'informe_clinico_externo.pdf',
                onSelectAnother: _noop,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, key, 'figma_o056_archivo_incompatible.png');
    });
  });
}

void _noop() {}
