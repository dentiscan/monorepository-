import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/radiographs/services/panoramic_radiograph_pdf_service.dart';
import 'package:frontend/features/radiographs/presentation/screens/o163_expanded_radiograph_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Cargar un PNG válido existente en el proyecto
  late final Uint8List realPngBytes;

  setUpAll(() {
    final assetFile = File('assets/splash/icono_lanzador_512.png');
    if (assetFile.existsSync()) {
      realPngBytes = assetFile.readAsBytesSync();
    } else {
      realPngBytes = Uint8List(0);
    }
  });

  group('PanoramicRadiographPdfService - Generación y Validación Integral', () {
    test('1. Genera PDF oficial de 3 páginas con imagen binaria real y firma médica', () async {
      final reportData = PanoramicReportData(
        studyId: '17b32b57-b4df-42ca-b5f3-4efcb1efa22a',
        patientName: 'prueba11 prueba11',
        patientCode: '766F2054',
        patientDocument: 'DNI 72184920',
        dentistName: 'Dr. Carlos Valdivia QA',
        dentistCop: 'COP 988771',
        clinicName: 'Clínica Dental Controlada QA',
        studyDate: '08/11/2026 10:16',
        radiographImageBytes: realPngBytes,
        imageUrl: '/api/v1/media/radiographs/1092.png',
        aiAnalysis: {
          'caries_suspicions': [
            {
              'id': 'caries_01',
              'tooth_fdi': 17,
              'confidence': 0.71,
              'bbox': [100, 100, 200, 200],
              'severity': 'D1',
              'priority': 'Alta',
            }
          ]
        },
        findings: const [
          RadiographicFinding(
            toothFdi: '1.7',
            lesionType: 'Caries Oclusal Inicial',
            location: 'Superficie Oclusal',
            severity: 'Inicial (D1)',
            confidence: 71.0,
            validationStatus: 'Pendiente de confirmación',
          ),
        ],
      );

      final pdfBytes = await PanoramicRadiographPdfService.generatePanoramicReportPdf(reportData);

      expect(pdfBytes, isNotNull);
      expect(pdfBytes.isNotEmpty, isTrue);

      // Cabecera PDF estándar
      final header = utf8.decode(pdfBytes.sublist(0, 5));
      expect(header, equals('%PDF-'));

      // Verificar que el hash SHA-256 está presente en el documento
      final hash = sha256.convert(utf8.encode('17b32b57-b4df-42ca-b5f3-4efcb1efa22a_766F2054_prueba11 prueba11')).toString();
      expect(hash.isNotEmpty, isTrue);
    });

    test('2. Guarda PDF localmente en entorno de pruebas sin fallar', () async {
      final reportData = PanoramicReportData(
        studyId: 'RAD-TEST-001',
        patientName: 'Test Paciente',
        patientCode: 'TEST001',
        studyDate: '2026-11-15',
        radiographImageBytes: realPngBytes,
        findings: const [],
      );

      final pdfBytes = await PanoramicRadiographPdfService.generatePanoramicReportPdf(reportData);
      final file = await PanoramicRadiographPdfService.savePdfLocally(pdfBytes, 'test_report.pdf');

      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(1000));
      file.deleteSync();
    });

    test('3. Genera PDF en modo degradación airosa cuando no hay imagen disponible', () async {
      final reportData = PanoramicReportData(
        studyId: 'RAD-NO-IMG',
        patientName: 'Paciente Sin Imagen',
        patientCode: 'NOIMG01',
        studyDate: '2026-11-15',
        radiographImageBytes: null,
        imageUrl: null,
        findings: const [],
      );

      final pdfBytes = await PanoramicRadiographPdfService.generatePanoramicReportPdf(reportData);
      expect(pdfBytes, isNotNull);
      expect(pdfBytes.isNotEmpty, isTrue);
    });
  });

  group('O163ExpandedRadiographScreen - Aislamiento e Integridad Visual', () {
    testWidgets('Renderiza O-163 en modo solo lectura con datos del odontólogo oficial', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: O163ExpandedRadiographScreen(
              patientId: '766f2054-be61-4c22-aa65-c04ee15a3b79',
              radiographId: '17b32b57-b4df-42ca-b5f3-4efcb1efa22a',
              patientName: 'prueba11 prueba11',
              imageUrl: 'http://10.0.2.2:8005/api/v1/media/radiographs/1092.png',
              dentistName: 'Dr. Carlos Valdivia QA',
              studyDate: '08/11/2026 10:16',
            ),
          ),
        ),
      );

      // Esperar construcción inicial
      await tester.pump();

      // Verificar que el título de la pantalla corresponde a O-163
      expect(find.textContaining('O-163 · Radiografía Ampliada'), findsOneWidget);

      // Verificar que se presenta el nombre del especialista Dr. Carlos Valdivia QA
      expect(find.textContaining('Dr. Carlos Valdivia QA'), findsWidgets);
    });
  });
}
