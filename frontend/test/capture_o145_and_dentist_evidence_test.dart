import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/account/presentation/o038_professional_settings_screen.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o031_radiographs_gallery_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o145_reassign_patient_screen.dart';

class MockPatientsRepoCaptures extends PatientsRepository {
  @override
  Future<List<Map<String, dynamic>>> getPatientsDirectory({
    String? search,
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) async {
    return [
      {
        'id': 'pat-101',
        'first_name': 'Ana',
        'last_name': 'Torres',
        'name': 'Ana Torres',
        'dni': '71234567',
        'priority': 'ALTA',
        'treatment_status': 'EN_TRATAMIENTO',
      },
      {
        'id': 'pat-102',
        'first_name': 'Carlos',
        'last_name': 'Gomez',
        'name': 'Carlos Gomez',
        'dni': '42345678',
        'priority': 'MEDIA',
        'treatment_status': 'EN_EVALUACION',
      },
      {
        'id': 'pat-103',
        'first_name': 'Elena',
        'last_name': 'Rivas',
        'name': 'Elena Rivas',
        'dni': '10987654',
        'priority': 'BAJA',
        'treatment_status': 'ALTA_CLINICA',
      },
      {
        'id': 'pat-104',
        'first_name': 'Rodrigo',
        'last_name': 'Silva',
        'name': 'Rodrigo Silva',
        'dni': '76543210',
        'priority': 'ALTA',
        'treatment_status': 'REQUIERE_RADIOGRAFIA',
      },
    ];
  }
}

class MockRadRepoCaptures extends RadiographRepository {
  @override
  Future<List<dynamic>> getPatientRadiographs(String patientId, {int? year}) async {
    return [
      {
        'id': 'rad-01',
        'patient_id': patientId,
        'original_filename': 'panoramica_control_2026.jpg',
        'anonymized_filename': 'anon_rad_a81f_9b2e.png',
        'file_format': 'JPEG',
        'file_size_bytes': 2850000,
        'image_url': '/api/v1/media/radiographs/anon_rad_a81f_9b2e.png',
        'is_anonymized': true,
        'ai_status': 'NO_AI_ANALYSIS',
        'notes': 'Control anual de terceros molares.',
        'created_at': '2026-10-15T09:30:00Z',
      },
      {
        'id': 'rad-02',
        'patient_id': patientId,
        'original_filename': 'estudio_prequirurgico.png',
        'anonymized_filename': 'anon_rad_3c4d_12ae.png',
        'file_format': 'PNG',
        'file_size_bytes': 3450000,
        'image_url': '/api/v1/media/radiographs/anon_rad_3c4d_12ae.png',
        'is_anonymized': true,
        'ai_status': 'NO_AI_ANALYSIS',
        'notes': 'Evaluación previa a implantes.',
        'created_at': '2026-06-20T11:00:00Z',
      },
    ];
  }
}

Widget buildScreen({
  required GlobalKey key,
  required Widget child,
  ThemeMode mode = ThemeMode.light,
}) {
  return ProviderScope(
    child: RepaintBoundary(
      key: key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: mode,
        home: child,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 1.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('../docs/screenshots/$filename');
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(byteData!.buffer.asUint8List());
    });
  }

  group('Capturas de Evidencia Odontólogo: O-145, O-030, O-031 y Push O-038', () {
    testWidgets('1. Captura O-145 Reasignación de Paciente (Modo Claro)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final key = GlobalKey();
      final mockPatients = MockPatientsRepoCaptures();

      await tester.pumpWidget(
        buildScreen(
          key: key,
          mode: ThemeMode.light,
          child: O145ReassignPatientScreen(
            currentPatientId: 'pat-101',
            currentPatientName: 'Ana Torres',
            patientsRepository: mockPatients,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o145_reassign_patient_light.png');
    });

    testWidgets('2. Captura O-145 Reasignación de Paciente (Modo Oscuro)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final key = GlobalKey();
      final mockPatients = MockPatientsRepoCaptures();

      await tester.pumpWidget(
        buildScreen(
          key: key,
          mode: ThemeMode.dark,
          child: O145ReassignPatientScreen(
            currentPatientId: 'pat-101',
            currentPatientName: 'Ana Torres',
            patientsRepository: mockPatients,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o145_reassign_patient_dark.png');
    });

    testWidgets('3. Captura O-030 Carga de Radiografía con Paciente Reasignado', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final key = GlobalKey();
      final mockPatients = MockPatientsRepoCaptures();
      final mockRad = MockRadRepoCaptures();

      await tester.pumpWidget(
        buildScreen(
          key: key,
          mode: ThemeMode.light,
          child: O030UploadRadiographScreen(
            patientId: 'pat-103',
            patientName: 'Elena Rivas',
            repository: mockRad,
            patientsRepository: mockPatients,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o030_upload_radiograph_reassigned.png');
    });

    testWidgets('4. Captura O-031 Galería Radiográfica con Filtro y Estado Honesto IA', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final key = GlobalKey();
      final mockRad = MockRadRepoCaptures();

      await tester.pumpWidget(
        buildScreen(
          key: key,
          mode: ThemeMode.dark,
          child: O031RadiographsGalleryScreen(
            patientId: 'pat-101',
            patientName: 'Ana Torres',
            repository: mockRad,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o031_radiographs_gallery_dark.png');
    });

    testWidgets('5. Captura O-038 Ajustes Profesionales con Push Activado', (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final key = GlobalKey();

      await tester.pumpWidget(
        buildScreen(
          key: key,
          mode: ThemeMode.light,
          child: const O038ProfessionalSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await saveScreenshot(tester, key, 'o038_push_notifications_toggle.png');
    });
  });
}

