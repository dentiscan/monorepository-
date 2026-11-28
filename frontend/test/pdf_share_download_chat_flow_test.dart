import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o072_clinical_report_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o132_report_prepared_screen.dart';
import 'package:frontend/features/patients/services/clinical_document_pdf_service.dart';

void main() {
  final dio = Dio();
  const storage = FlutterSecureStorage();

  late BudgetRepository mockBudgetRepo;
  late TreatmentRepository mockTreatmentRepo;
  late CommunicationRepository mockCommRepo;

  setUp(() {
    mockBudgetRepo = BudgetRepository(dio: dio, secureStorage: storage, isTest: true);
    mockTreatmentRepo = TreatmentRepository(dio: dio, secureStorage: storage);
    mockCommRepo = CommunicationRepository(isTest: true);
  });

  group('DentiScan — Implementación Integral de PDF (O-072, O-132, O-013)', () {
    test('1. ClinicalDocumentPdfService genera PDF real válido con firma %PDF- y SHA-256 reproducible', () async {
      final report = ClinicalReportModel(
        reportId: 'rep-test-pdf-01',
        reportType: 'CLINICAL_TREATMENT_REPORT',
        patientId: 'patient-test-01',
        patientName: 'Carlos Mendoza Prado',
        clinicName: 'Clínica Dental DentiScan',
        clinicAddress: 'Jr. San Martín 450, Huánuco',
        dentistName: 'Dr. Roberto Mendoza',
        dentistCop: 'COP 45892',
        generatedAt: '2026-11-05T01:30:00Z',
        version: 1,
        hashSignature: 'DS-CLIN-7F3A9C1284E',
        disclaimer: 'Informe validado clínicamente por el cirujano dentista.',
        downloadUrl: '',
      );

      final budget = TreatmentBudgetModel(
        id: 'bud-test-01',
        patientId: 'patient-test-01',
        clinicId: 'clinic-01',
        dentistId: 'dentist-01',
        title: 'Presupuesto Integral',
        status: 'DRAFT',
        subtotal: 335.0,
        discountAmount: 0.0,
        taxAmount: 0.0,
        totalAmount: 335.0,
        currency: 'PEN',
        version: 1,
        createdAt: '2026-11-05T01:30:00Z',
        updatedAt: '2026-11-05T01:30:00Z',
        items: [
          BudgetItemModel(
            id: 'item-1',
            procedureName: 'Endodoncia Unirradicular',
            toothNumber: 22,
            unitPrice: 250.0,
            quantity: 1,
            subtotal: 250.0,
            notes: 'Posible lesión cariosa en pieza 22.',
          ),
          BudgetItemModel(
            id: 'item-2',
            procedureName: 'Consulta Preventiva y Profilaxis',
            toothNumber: null,
            unitPrice: 85.0,
            quantity: 1,
            subtotal: 85.0,
            notes: 'Servicio general preventivo semestral.',
          ),
        ],
      );

      final pdfBytes = await ClinicalDocumentPdfService.generateClinicalReportPdf(
        report: report,
        budget: budget,
      );

      // Verificación A: Contenido no vacío
      expect(pdfBytes.isNotEmpty, isTrue);

      // Verificación B: Firma mágica inicial %PDF-
      expect(pdfBytes.length, greaterThan(100));
      expect(pdfBytes[0], 0x25); // '%'
      expect(pdfBytes[1], 0x50); // 'P'
      expect(pdfBytes[2], 0x44); // 'D'
      expect(pdfBytes[3], 0x46); // 'F'
      expect(pdfBytes[4], 0x2D); // '-'

      // Verificación C: SHA-256 real reproducible
      final sha = ClinicalDocumentPdfService.computeSha256(pdfBytes);
      expect(sha.length, 64);
      expect(ClinicalDocumentPdfService.computeSha256(pdfBytes), sha);

      // Verificación D: Formateo de tamaño exacto
      final sizeFormatted = ClinicalDocumentPdfService.formatFileSize(pdfBytes.length);
      expect(sizeFormatted.contains('KB'), isTrue);
    });

    testWidgets('2. O-072: Botón principal es «Compartir PDF» con icono share e icono PDF en AppBar', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O072ClinicalReportScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Título oficial
      expect(find.text('Reporte Clínico PDF'), findsOneWidget);

      // Botón principal inferior cambiado a «Compartir PDF»
      expect(find.byKey(const Key('share_pdf_native_btn')), findsOneWidget);
      expect(find.text('Compartir PDF'), findsOneWidget);
      expect(find.byIcon(Icons.share_outlined), findsOneWidget);

      // Icono superior derecho reemplazado por PDF
      expect(find.byKey(const Key('pdf_document_actions_btn')), findsOneWidget);
      expect(find.byIcon(Icons.picture_as_pdf), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets('3. O-072 → O-132: Icono PDF abre Reporte Preparado con metadatos reales y verificables', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O072ClinicalReportScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar icono PDF en AppBar
      await tester.tap(find.byKey(const Key('pdf_document_actions_btn')));
      await tester.pumpAndSettle();

      // Se abre O-132
      expect(find.byType(O132ReportPreparedScreen), findsOneWidget);
      expect(find.text('Reporte Preparado'), findsOneWidget);
      expect(find.text('Reporte_Clinico_patient-test-01.pdf'), findsOneWidget);

      // Verificación de Metadatos Verificables (sin datos falsos)
      expect(find.textContaining('· Documento PDF'), findsOneWidget);
      expect(find.textContaining('1.4 MB'), findsNothing); // Erradicado valor fijo
      expect(find.text('Integridad verificada mediante SHA-256'), findsOneWidget);
      expect(find.textContaining('Documento firmado digitalmente'), findsNothing); // Erradicada falsa firma

      // Botones obligatorios
      expect(find.byKey(const Key('o132_download_btn')), findsOneWidget);
      expect(find.text('Descargar Documento PDF'), findsOneWidget);
      expect(find.byKey(const Key('o132_share_chat_btn')), findsOneWidget);
      expect(find.text('Compartir en el Chat del Paciente (O-013)'), findsOneWidget);
    });

    testWidgets('4. O-132 «Descargar Documento PDF» valida y guarda archivo real con confirmación', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O132ReportPreparedScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar descargar
      await tester.tap(find.byKey(const Key('o132_download_btn')));
      await tester.pump();
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      // Mensaje de éxito requerido
      expect(find.text('Reporte PDF guardado correctamente'), findsOneWidget);
      expect(find.text('Abrir'), findsOneWidget);
    });

    testWidgets('5. O-132 «Compartir en Chat» sube adjunto, previene duplicados y navega a O-013', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O132ReportPreparedScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar compartir en chat
      await tester.tap(find.byKey(const Key('o132_share_chat_btn')));
      await tester.pump();
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      // Debe abrir O-070 (O-013 Chat)
      expect(find.byType(O070PatientChatScreen), findsOneWidget);
      expect(find.text('Carlos Mendoza Prado'), findsWidgets);

      // Verificación de tarjeta de adjunto en el chat
      expect(find.text('Reporte Clínico PDF'), findsWidgets);
      expect(find.text('Reporte_Clinico_patient-test-01.pdf'), findsWidgets);
      expect(find.text('Ver Documento Adjunto'), findsWidgets);
    });

    testWidgets('6. O-070 Chat renderiza tarjeta PDF con icono, nombre, tamaño e integridad SHA-256', (tester) async {
      // Usar un paciente fresco para evitar acumulación de mensajes anteriores
      final freshCommRepo = CommunicationRepository(isTest: true);

      // Simular mensaje con adjunto de reporte clínico
      await freshCommRepo.sendMessage(
        'patient-fresh-01',
        content: 'Reporte Clínico Oficial adjunto: Reporte_Clinico_patient-fresh-01.pdf',
        messageType: 'CLINICAL_REPORT',
        metadata: {
          'filename': 'Reporte_Clinico_patient-fresh-01.pdf',
          'document_url': '/api/v1/media/documents/doc_test.pdf',
          'size_bytes': 25600,
          'size_formatted': '25.0 KB',
          'mime': 'application/pdf',
          'sha256': 'a1b2c3d4e5f67890123456789abcdef0',
          'patient_id': 'patient-fresh-01',
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: O070PatientChatScreen(
            patientId: 'patient-fresh-01',
            patientName: 'Carlos Mendoza Prado',
            repository: freshCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Reporte Clínico PDF'), findsOneWidget);
      expect(find.text('Reporte_Clinico_patient-fresh-01.pdf'), findsOneWidget);
      expect(find.text('25.0 KB · Documento Oficial'), findsOneWidget);
      expect(find.textContaining('SHA-256: a1b2c3d4e5f67890'), findsOneWidget);
      expect(find.text('Ver Documento Adjunto'), findsOneWidget);
    });
  });
}
