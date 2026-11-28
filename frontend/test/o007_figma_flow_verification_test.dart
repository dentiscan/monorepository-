import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o058_processing_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o145_reassign_patient_screen.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o053_radiograph_protection_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o054_anonymization_failed_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o056_incompatible_file_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o057_file_too_large_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o093_no_patient_dialog.dart';
import 'package:frontend/features/radiographs/presentation/widgets/o135_anonymization_record_modal.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';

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

class MockPatientsRepositoryForVerification extends PatientsRepository {
  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    final list = [
      {
        'id': 'patient-uuid-001',
        'first_name': 'Carlos',
        'last_name': 'Mendoza',
        'dni': '47891234',
        'priority': 'NORMAL',
      },
      {
        'id': 'patient-uuid-002',
        'first_name': 'Ana',
        'last_name': 'Gómez',
        'dni': '72341908',
        'priority': 'ALTA',
      },
    ];
    if (search != null && search.isNotEmpty) {
      return list.where((p) => '${p['first_name']} ${p['last_name']}'.toLowerCase().contains(search.toLowerCase())).toList();
    }
    return list;
  }
}

class MockRadiographRepositoryForVerification extends RadiographRepository {
  bool uploadCalled = false;
  bool previewCalled = false;
  bool analyzeCalled = false;
  bool shouldFailUpload = false;

  @override
  Future<Map<String, dynamic>> getRadiographPreview({
    required String filename,
    required List<int> fileBytes,
  }) async {
    previewCalled = true;
    final isDcm = filename.toLowerCase().endsWith('.dcm') || filename.toLowerCase().endsWith('.dicom');
    return {
      'status': 'success',
      'detected_format': isDcm ? 'DICOM' : 'JPEG',
      'filename': filename,
      'size_bytes': fileBytes.length,
      'dimensions': [640, 640],
      'dicom_modality': isDcm ? 'PX' : null,
      'preview_base64': null,
    };
  }

  @override
  Future<Map<String, dynamic>> uploadRadiograph({
    required String patientId,
    required String filename,
    required List<int> fileBytes,
    String? notes,
  }) async {
    uploadCalled = true;
    if (shouldFailUpload) {
      throw Exception('Error 422: Archivo corrupto o no procesable para anonimización.');
    }
    return {
      'id': 'rad-qa-verified-001',
      'patient_id': patientId,
      'original_filename': filename,
      'anonymized_filename': 'anon_rad_qa_verified_sha256.png',
      'file_format': filename.toLowerCase().endsWith('.dcm') ? 'DICOM' : 'JPEG',
      'file_size_bytes': fileBytes.length,
      'image_url': '/api/v1/media/radiographs/anon_rad_qa_verified_sha256.png',
      'is_anonymized': true,
      'ai_status': 'NO_AI_ANALYSIS',
      'notes': notes,
      'created_at': DateTime.now().toIso8601String(),
    };
  }

  @override
  Future<Map<String, dynamic>> analyzeRadiograph(String radiographId) async {
    analyzeCalled = true;
    return {
      'analysis_id': 'pano_anal_qa_verified',
      'request_id': 'req_qa_verified',
      'pipeline': 'PANORAMIC',
      'status': 'COMPLETED',
      'image_metadata': {'width': 2048, 'height': 1024, 'aspect_ratio': 2.0},
      'teeth': [
        {
          'fdi_number': 34,
          'label': 'tooth_34',
          'confidence': 0.98,
          'box_normalized': {'x1_norm': 0.65, 'y1_norm': 0.50, 'x2_norm': 0.75, 'y2_norm': 0.70},
        }
      ],
      'caries_suspicions': [
        {
          'caries_id': 'caries_1',
          'confidence': 0.942,
          'associated_fdi': '34',
          'association_status': 'CONFIRMED',
          'box_normalized': {'x1_norm': 0.67, 'y1_norm': 0.53, 'x2_norm': 0.73, 'y2_norm': 0.65},
        }
      ],
      'other_findings': [],
      'summary': {'teeth_count': 1, 'caries_count': 1, 'other_findings_count': 0},
      'clinical_governance': {
        'requires_odontological_confirmation': true,
        'severity_status': 'MODEL_NOT_READY',
      },
    };
  }

  @override
  Future<Map<String, dynamic>> getAnonymizationRecord(String radiographId) async {
    return {
      'id': radiographId,
      'anonymized_filename': 'anon_rad_qa_verified_sha256.png',
      'procedure_version': 'v1.2.0-PHI-REMOVAL-PILLOW-PYDICOM',
      'anonymization_status': 'COMPLETED',
      'pixel_hash_sha256': '4FA66BD44823DF34FE5DF3047F51A312CE9730F49EA5E9CFC00E415D8578A6A3',
      'created_at': '2026-11-02T10:00:00Z',
    };
  }
}

Widget createTestApp({required Widget child}) {
  return ProviderScope(
    overrides: [
      authControllerProvider.overrideWith(FakeAuthController.new),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(),
      home: child,
    ),
  );
}

final Uint8List validJpgBytes = Uint8List.fromList([
  0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46, 0x49, 0x46, 0x00, 0x01,
  0x01, 0x01, 0x00, 0x48, 0x00, 0x48, 0x00, 0x00, 0xFF, 0xDB, 0x00, 0x43,
  0xFF, 0xD9
]);

final Uint8List validDicomBytes = Uint8List.fromList(
  List.filled(128, 0) + [0x44, 0x49, 0x43, 0x4D] + List.filled(500, 0x10),
);

final Uint8List maliciousExeBytes = Uint8List.fromList([
  0x4D, 0x5A, 0x90, 0x00, 0x03, 0x00, 0x00, 0x00, 0x04, 0x00, 0x00, 0x00,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DENTISCAN — VERIFICACIÓN RIGUROSA DE LOS 16 CASOS DEL FLUJO O-007 (FIGMA)', () {
    late MockRadiographRepositoryForVerification mockRepo;
    late MockPatientsRepositoryForVerification mockPatientsRepo;

    setUp(() {
      mockRepo = MockRadiographRepositoryForVerification();
      mockPatientsRepo = MockPatientsRepositoryForVerification();
    });

    void setScreen(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    }

    // -------------------------------------------------------------------------
    // Caso 1: O-007 inicial sin paciente seleccionado
    // -------------------------------------------------------------------------
    testWidgets('Caso 1: O-007 inicial sin paciente muestra advertencia y botón Elegir', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('O-007 · Subir Radiografía'), findsOneWidget);
      expect(find.text('Ningún paciente seleccionado'), findsOneWidget);
      expect(find.text('Elegir'), findsOneWidget);
      expect(find.text('Toca para seleccionar una radiografía'), findsOneWidget);
      expect(find.text('Analizar con Inteligencia Artificial'), findsOneWidget);

      // Regla estricta: NO debe existir el botón viejo «Confirmar y Guardar Radiografía»
      expect(find.text('Confirmar y Guardar Radiografía'), findsNothing);
      expect(find.byKey(const Key('confirm_save_radiograph_btn')), findsNothing);
    });

    // -------------------------------------------------------------------------
    // Caso 2: Tocar «Analizar con IA» sin paciente dispara O-093
    // -------------------------------------------------------------------------
    testWidgets('Caso 2: Tocar Analizar con IA sin paciente asociado dispara modal O-093', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O093NoPatientDialog), findsOneWidget);
      expect(find.text('O-093 · Radiografía sin paciente'), findsOneWidget);
      expect(find.byKey(const Key('o093_choose_patient_btn')), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 3: En O-093, pulsar «Elegir paciente» abre O-123
    // -------------------------------------------------------------------------
    testWidgets('Caso 3: En O-093, pulsar Elegir paciente navega a O-123', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('o093_choose_patient_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O145ReassignPatientScreen), findsOneWidget);
      expect(find.text('Seleccionar Paciente'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 4: Seleccionar paciente actualiza a O-145 conservando estado
    // -------------------------------------------------------------------------
    testWidgets('Caso 4: Seleccionar paciente retorna a O-007 y actualiza tarjeta a O-145', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      // Abrir selector
      await tester.tap(find.byKey(const Key('change_patient_btn')));
      await tester.pumpAndSettle();

      // Seleccionar a Carlos Mendoza
      await tester.tap(find.byKey(const Key('o145_patient_tile_patient-uuid-001')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('o145_confirm_button')));
      await tester.pumpAndSettle();

      expect(find.text('Paciente Asociado (O-145)'), findsOneWidget);
      expect(find.text('Carlos Mendoza'), findsOneWidget);
      expect(find.text('Cambiar'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 5: Archivo inválido / ejecutable dispara O-056
    // -------------------------------------------------------------------------
    testWidgets('Caso 5: Archivo inválido (.exe / script) dispara modal O-056', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('malware.exe', maliciousExeBytes, maliciousExeBytes.length);
      await tester.pumpAndSettle();

      expect(find.byType(O056IncompatibleFileDialog), findsOneWidget);
      expect(find.text('O-056 · Archivo incompatible'), findsOneWidget);
      expect(find.byKey(const Key('o056_select_another_btn')), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 6: Archivo mayor a 20 MB dispara O-057
    // -------------------------------------------------------------------------
    testWidgets('Caso 6: Archivo mayor a 20 MB dispara modal O-057', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      final bigBytes = Uint8List(100);
      const int bigSize = 25 * 1024 * 1024; // 25 MB
      state.processSelectedFile('placa_gigante.jpg', bigBytes, bigSize);
      await tester.pumpAndSettle();

      expect(find.byType(O057FileTooLargeDialog), findsOneWidget);
      expect(find.text('O-057 · Archivo demasiado grande'), findsOneWidget);
      expect(find.text('25.0 MB'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 7: Imagen JPG/PNG válida genera previsualización y botón Cambiar archivo
    // -------------------------------------------------------------------------
    testWidgets('Caso 7: Selección de imagen JPG válida genera previsualización real', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('panoramica_control.jpg', validJpgBytes, validJpgBytes.length);
      await tester.pumpAndSettle();

      expect(find.text('Previsualización de la Placa'), findsOneWidget);
      expect(find.text('panoramica_control.jpg'), findsOneWidget);
      expect(find.byKey(const Key('change_file_btn')), findsOneWidget);
      expect(find.text('Formato: JPEG'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 8: Placa DICOM genera previsualización y modalidad DICOM (PX)
    // -------------------------------------------------------------------------
    testWidgets('Caso 8: Selección de DICOM genera previsualización y modalidad PX', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('estudio_dental.dcm', validDicomBytes, validDicomBytes.length);
      await tester.pumpAndSettle();

      expect(find.text('Previsualización de la Placa'), findsOneWidget);
      expect(find.text('estudio_dental.dcm'), findsOneWidget);
      expect(find.text('Modalidad DICOM: PX'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 9: Cambiar archivo preserva paciente y notas clínicas
    // -------------------------------------------------------------------------
    testWidgets('Caso 9: Cambiar archivo preserva paciente y notas clínicas', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      // Ingresar notas clínicas
      await tester.enterText(find.byType(TextField), 'Sospecha de caries interproximal pieza 34');
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('placa_1.jpg', validJpgBytes, validJpgBytes.length);
      await tester.pumpAndSettle();

      // Cambiar a placa_2.dcm
      state.processSelectedFile('placa_2.dcm', validDicomBytes, validDicomBytes.length);
      await tester.pumpAndSettle();

      expect(find.text('placa_2.dcm'), findsOneWidget);
      expect(find.text('Carlos Mendoza'), findsOneWidget);
      expect(find.text('Sospecha de caries interproximal pieza 34'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 10: Cambiar paciente preserva archivo seleccionado y notas
    // -------------------------------------------------------------------------
    testWidgets('Caso 10: Cambiar paciente preserva archivo y notas clínicas', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Control anual general');
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('panoramica.jpg', validJpgBytes, validJpgBytes.length);
      await tester.pumpAndSettle();

      // Reasignar a Ana Gómez
      await tester.tap(find.byKey(const Key('change_patient_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('o145_patient_tile_patient-uuid-002')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('o145_confirm_button')));
      await tester.pumpAndSettle();

      expect(find.text('Ana Gómez'), findsOneWidget);
      expect(find.text('panoramica.jpg'), findsOneWidget);
      expect(find.text('Control anual general'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 11: Analizar con IA ejecuta upload y protección en backend
    // -------------------------------------------------------------------------
    testWidgets('Caso 11: Analizar con IA ejecuta subida y protección en backend', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('panoramica.jpg', validJpgBytes, validJpgBytes.length);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();

      expect(mockRepo.uploadCalled, isTrue);
    });

    // -------------------------------------------------------------------------
    // Caso 12: Falla de anonimización dispara O-054
    // -------------------------------------------------------------------------
    testWidgets('Caso 12: Anonimización fallida dispara modal O-054', (tester) async {
      setScreen(tester);
      mockRepo.shouldFailUpload = true;

      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('corrupta.dcm', validDicomBytes, validDicomBytes.length);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O054AnonymizationFailedDialog), findsOneWidget);
      expect(find.text('O-054 · Anonimización fallida'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 13: Anonimización exitosa presenta O-053
    // -------------------------------------------------------------------------
    testWidgets('Caso 13: Anonimización exitosa presenta modal O-053', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('placa_valida.jpg', validJpgBytes, validJpgBytes.length);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O053RadiographProtectionDialog), findsOneWidget);
      expect(find.text('O-053 · Protección de radiografía'), findsOneWidget);
      expect(find.text('anon_rad_qa_verified_sha256.png'), findsOneWidget);
      expect(find.byKey(const Key('o053_continue_ai_btn')), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 14: En O-053, pulsar Ver registro de anonimización abre O-135
    // -------------------------------------------------------------------------
    testWidgets('Caso 14: En O-053, pulsar Ver registro de anonimización abre O-135', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('placa_valida.jpg', validJpgBytes, validJpgBytes.length);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('o053_view_record_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O135AnonymizationRecordModal), findsOneWidget);
      expect(find.text('O-135 · Registro de anonimización'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 15: En O-053, pulsar Cancelar retorna a O-007 manteniendo estado
    // -------------------------------------------------------------------------
    testWidgets('Caso 15: En O-053, pulsar Cancelar retorna a O-007 manteniendo estado', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Nota de control');
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('placa_valida.jpg', validJpgBytes, validJpgBytes.length);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O053RadiographProtectionDialog), findsOneWidget);

      await tester.tap(find.byKey(const Key('o053_cancel_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(O053RadiographProtectionDialog), findsNothing);
      expect(find.text('Carlos Mendoza'), findsOneWidget);
      expect(find.text('placa_valida.jpg'), findsOneWidget);
      expect(find.text('Nota de control'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // Caso 16: En O-053, Continuar al Análisis navega a O-058 e infiere a O-006
    // -------------------------------------------------------------------------
    testWidgets('Caso 16: Continuar al análisis navega a O-058 y completa hacia O-006', (tester) async {
      setScreen(tester);
      await tester.pumpWidget(createTestApp(
        child: O030UploadRadiographScreen(
          patientId: 'patient-uuid-001',
          patientName: 'Carlos Mendoza',
          repository: mockRepo,
          patientsRepository: mockPatientsRepo,
        ),
      ));
      await tester.pumpAndSettle();

      final state = tester.state(find.byType(O030UploadRadiographScreen)) as dynamic;
      state.processSelectedFile('placa_valida.jpg', validJpgBytes, validJpgBytes.length);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('upload_and_analyze_ai_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('o053_continue_ai_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(O058ProcessingRadiographScreen), findsOneWidget);

      // Simular progreso de pipeline e inferencia
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 400));

      expect(mockRepo.analyzeCalled, isTrue);
      expect(find.byType(O032AiPanoramicViewerScreen), findsOneWidget);
      expect(find.text('O-006 · Visor de Hallazgos IA'), findsOneWidget);
    });
  });
}
