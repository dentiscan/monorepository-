import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o072_clinical_report_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o132_report_prepared_screen.dart';
import 'package:frontend/features/patients/services/clinical_document_pdf_service.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BudgetRepository mockBudgetRepo;
  late CommunicationRepository mockCommRepo;

  setUp(() {
    mockBudgetRepo = BudgetRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
      isTest: true,
    );
    mockCommRepo = CommunicationRepository(isTest: true);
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
    });
  }

  group('Captura Visual Flujo PDF DentiScan: O-072, O-132, O-013', () {
    testWidgets('1. 42_o072_boton_compartir_pdf.png (O-072 con nuevo botón «Compartir PDF» e icono PDF en AppBar)', (tester) async {
      tester.view.physicalSize = const Size(800, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final keyO072 = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: keyO072,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O072ClinicalReportScreen(
              patientId: 'pat-real-001',
              patientName: 'Carlos Mendoza Prado',
              budgetRepository: mockBudgetRepo,
              communicationRepository: mockCommRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyO072, '42_o072_boton_compartir_pdf.png');
    });

    testWidgets('2. 44_o132_reporte_preparado_metadatos_reales.png (O-132 con tamaño real, hash SHA-256 e integridad verificada)', (tester) async {
      tester.view.physicalSize = const Size(800, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final keyO132 = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: keyO132,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O132ReportPreparedScreen(
              patientId: 'pat-real-001',
              patientName: 'Carlos Mendoza Prado',
              budgetRepository: mockBudgetRepo,
              communicationRepository: mockCommRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyO132, '44_o132_reporte_preparado_metadatos_reales.png');
    });

    testWidgets('3. 45_o013_chat_paciente_con_adjunto_pdf.png (O-013 con tarjeta de adjunto PDF visible)', (tester) async {
      tester.view.physicalSize = const Size(800, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Precargar mensaje con adjunto de reporte clínico
      await mockCommRepo.sendMessage(
        'pat-real-001',
        content: 'Reporte Clínico Oficial adjunto: Reporte_Clinico_pat-real-001.pdf',
        messageType: 'CLINICAL_REPORT',
        metadata: {
          'filename': 'Reporte_Clinico_pat-real-001.pdf',
          'document_url': '/api/v1/media/documents/Reporte_Clinico_pat-real-001.pdf',
          'size_bytes': 5734,
          'size_formatted': '5.6 KB',
          'mime': 'application/pdf',
          'sha256': '062ced4dc44132b41af6098d3b584e9c27ac8fbea79a2de0f2446ef7cae16a8f',
          'patient_id': 'pat-real-001',
        },
      );

      final keyO013 = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: keyO013,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O070PatientChatScreen(
              patientId: 'pat-real-001',
              patientName: 'Carlos Mendoza Prado',
              repository: mockCommRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyO013, '45_o013_chat_paciente_con_adjunto_pdf.png');
    });
  });
}
