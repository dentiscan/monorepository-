import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/presentation/screens/p015_patient_recovery_screen.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

Future<void> loadRealFonts() async {
  try {
    final arialBytes = await File(r'C:\Windows\Fonts\arial.ttf').readAsBytes();
    final robotoLoader = FontLoader('Roboto');
    robotoLoader.addFont(Future.value(ByteData.view(arialBytes.buffer)));
    await robotoLoader.load();

    final sansLoader = FontLoader('sans-serif');
    sansLoader.addFont(Future.value(ByteData.view(arialBytes.buffer)));
    await sansLoader.load();

    final iconFile = File(r'C:\dev\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf');
    if (await iconFile.exists()) {
      final iconBytes = await iconFile.readAsBytes();
      final iconLoader = FontLoader('MaterialIcons');
      iconLoader.addFont(Future.value(ByteData.view(iconBytes.buffer)));
      await iconLoader.load();
    }
  } catch (e) {
    debugPrint('Error loading fonts: $e');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await loadRealFonts();
  });

  Future<void> saveScreenshot(WidgetTester tester, GlobalKey key, String filename) async {
    await tester.runAsync(() async {
      final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData!.buffer.asUint8List();

      final fileArtifact = File('$artifactDir/$filename');
      await fileArtifact.writeAsBytes(bytes);

      final fileDocs = File('../docs/screenshots/$filename');
      await fileDocs.parent.create(recursive: true);
      await fileDocs.writeAsBytes(bytes);
      debugPrint('Saved screenshot to: $artifactDir/$filename and ../docs/screenshots/$filename');
    });
  }

  testWidgets('Capture 219 and 220: P-015 Mi Recuperación Dental and Selected Tooth Detail', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final keyFull = GlobalKey();

    final items = [
      {
        'id': 'it-1',
        'procedure_name': 'Restauración Oclusal Resina',
        'tooth_fdi': 35,
        'unit_price': 120.0,
        'status': 'COMPLETED',
        'severity': 'D3',
        'duration': '35 min',
        'notes': 'Curación con resina de alta estética completada en primera sesión.',
      },
      {
        'id': 'it-2',
        'procedure_name': 'Tratamiento de Conducto Unirradicular',
        'tooth_fdi': 46,
        'unit_price': 220.0,
        'status': 'PLANNED',
        'severity': 'D4',
        'duration': '50 min',
        'notes': 'Endodoncia molar programada para la siguiente cita.',
      },
      {
        'id': 'it-3',
        'procedure_name': 'Destartraje y Profilaxis Integral',
        'tooth_fdi': null,
        'is_general_service': true,
        'unit_price': 80.0,
        'status': 'PLANNED',
        'duration': '30 min',
        'notes': 'Limpieza dental ultrasónica en ambas arcadas.',
      },
    ];

    final reviewedFindings = [
      {
        'tooth_number': 16,
        'pathology': 'Caries incipiente esmalte',
        'severity': 'D1',
        'status': 'VALIDATED',
        'dentist_action': 'CONFIRMED',
        'notes': 'Control profiláctico y flúor tópico.',
      },
      {
        'tooth_number': 26,
        'pathology': 'Caries de dentina media',
        'severity': 'D2',
        'status': 'VALIDATED',
        'dentist_action': 'CONFIRMED',
        'notes': 'Restauración simple planificada.',
      },
      {
        'tooth_number': 35,
        'pathology': 'Caries oclusal profunda corregida a D3',
        'severity': 'D3',
        'status': 'VALIDATED',
        'dentist_action': 'MODIFIED',
        'dentist_notes': 'Ajuste de severidad por profundidad radiográfica.',
      },
      {
        'tooth_number': 46,
        'pathology': 'Lesión periapical y compromiso pulpar',
        'severity': 'D4',
        'status': 'VALIDATED',
        'dentist_action': 'CONFIRMED',
        'notes': 'Requiere endodoncia y reconstrucción.',
      },
      {
        'tooth_number': 48,
        'pathology': 'Falso positivo por superposición',
        'severity': 'D2',
        'status': 'DISCARDED',
        'dentist_action': 'DISCARDED',
        'notes': 'Descartado por odontólogo tratante.',
      },
    ];

    final realAppointment = {
      'id': 'app-2026',
      'appointment_date': '2026-11-12',
      'start_time': '10:00:00',
      'end_time': '10:45:00',
      'reason': 'Sesión 2: Endodoncia pieza 46 y control',
      'clinic_address': 'Av. Huánuco 742, Consultorio 302, Lima',
      'status': 'CONFIRMADA',
    };

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: 'sans-serif',
          colorSchemeSeed: const Color(0xFF0284C7),
        ),
        home: RepaintBoundary(
          key: keyFull,
          child: P015PatientRecoveryScreen(
            patientId: 'pat-capture-01',
            patientName: 'Carlos Mendoza',
            planId: 'TX-9021',
            version: 2,
            totalAmount: 420.0,
            items: items,
            reviewedFindings: reviewedFindings,
            upcomingAppointment: realAppointment,
            clinicName: 'Clínica Dental DentiScan Central',
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // 1. Capturar pantalla completa P-015
    await saveScreenshot(tester, keyFull, '219_p015_patient_recovery_screen.png');

    // 2. Tocar pieza 35 (Corregida D3) para enfocar detalle de pieza interactiva
    const seq = [
      18, 17, 16, 15, 14, 13, 12, 11,
      21, 22, 23, 24, 25, 26, 27, 28,
      48, 47, 46, 45, 44, 43, 42, 41,
      31, 32, 33, 34, 35, 36, 37, 38,
    ];
    final index = seq.indexOf(35);
    final scrollableFinder = find.byKey(const Key('p015_teeth_carousel_list'));
    final controller = tester.widget<ListView>(scrollableFinder).controller!;
    final targetOffset = (index * 74.0).clamp(0.0, controller.position.maxScrollExtent);
    controller.jumpTo(targetOffset);
    await tester.pumpAndSettle();

    final finder35 = find.byKey(const Key('p015_tooth_card_35'));
    await tester.tap(finder35);
    await tester.pumpAndSettle();

    // Scroll un poco para centrar la tarjeta de detalle de la pieza
    final toothDetailTitle = find.text('Pieza FDI 35');
    expect(toothDetailTitle, findsOneWidget);
    await tester.ensureVisible(toothDetailTitle);
    await tester.pumpAndSettle();

    // 2. Capturar vista con tarjeta de detalle de pieza interactiva activa
    await saveScreenshot(tester, keyFull, '220_p015_selected_tooth_detail.png');
  });
}
