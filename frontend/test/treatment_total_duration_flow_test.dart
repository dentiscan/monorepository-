import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:dio/dio.dart';

import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o072_clinical_report_screen.dart';
import 'package:frontend/features/patients/utils/procedure_duration_formatter.dart';
import 'package:frontend/features/patients/services/clinical_document_pdf_service.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final dio = Dio();
  const storage = FlutterSecureStorage();

  late BudgetRepository testBudgetRepo;
  late CommunicationRepository testCommRepo;

  setUp(() {
    testBudgetRepo = BudgetRepository(
      dio: dio,
      secureStorage: storage,
      isTest: true,
    );
    testCommRepo = CommunicationRepository(isTest: true);
  });

  group('DentiScan — Duración Total del Tratamiento en O-012, Chat O-013 y PDF', () {
    testWidgets('1. Escenario A: Registro de duración en O-012 editable (3 meses) y persistencia reactiva en BudgetRepository',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear presupuesto borrador sin duración inicial
      final draft = await testBudgetRepo.createBudget(
        patientId: 'patient-test-01',
        title: 'Presupuesto Integral Odontología',
        items: [
          BudgetItemModel(
            id: 'item-1',
            procedureName: 'Endodoncia Unirradicular',
            toothNumber: 22,
            unitPrice: 250.0,
            quantity: 1,
            subtotal: 250.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-test-01',
            patientName: 'Juan Pérez QA',
            budgetId: draft.id,
            budgetRepository: testBudgetRepo,
            communicationRepository: testCommRepo,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Verificar presencia de la sección «DURACIÓN DEL TRATAMIENTO»
      expect(find.byKey(const Key('o012_treatment_duration_section')), findsOneWidget);
      expect(find.text('DURACIÓN DEL TRATAMIENTO'), findsOneWidget);
      expect(find.text('Tiempo estimado para completar el plan de tratamiento'), findsOneWidget);

      // 2. Al no tener estimación previa, debe mostrar «Duración total no especificada»
      expect(find.text('Duración total no especificada'), findsOneWidget);

      // 3. Introducir cantidad «3» y seleccionar unidad «Meses»
      final inputField = find.byKey(const Key('treatment_duration_input'));
      expect(inputField, findsOneWidget);
      await tester.enterText(inputField, '3');
      await tester.pumpAndSettle();

      final unitDropdown = find.byType(DropdownButtonFormField<String>);
      await tester.tap(unitDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meses').last);
      await tester.pumpAndSettle();

      // 4. Verificar que la vista previa se actualiza dinámicamente a «Duración total estimada: 3 meses»
      expect(find.text('Duración total estimada: 3 meses'), findsOneWidget);

      // 5. Verificar que se persistió reactivamente en el repository
      final refreshed = await testBudgetRepo.getBudgetById(draft.id);
      expect(refreshed.treatmentDurationValue, 3);
      expect(refreshed.treatmentDurationUnit, 'meses');
    });

    test('2. Escenario B: Diferenciación entre duración individual de procedimientos y duración global del tratamiento', () {
      // Procedimiento 1: 60 minutos
      final proc1Duration = ProcedureDurationFormatter.format(60, 'minutos');
      expect(proc1Duration, '60 minutos');

      // Procedimiento 2: 45 minutos
      final proc2Duration = ProcedureDurationFormatter.format(45, 'minutos');
      expect(proc2Duration, '45 minutos');

      // Duración Total Global del Tratamiento definida por el odontólogo: 6 semanas (NO suma automática de 105 minutos)
      final treatmentTotalDuration = ProcedureDurationFormatter.format(6, 'semanas');
      expect(treatmentTotalDuration, '6 semanas');

      // Verificar que la duración total global NO es igual a la suma aritmética ni se confunde con los minutos de procedimientos
      expect(treatmentTotalDuration, isNot(equals('105 minutos')));
      expect(treatmentTotalDuration, isNot(equals(proc1Duration)));
      expect(treatmentTotalDuration, isNot(equals(proc2Duration)));
    });

    test('3. Escenario C: Formato y normalización de unidades sin límite artificial de 480 minutos', () {
      // Validación singular y plural
      expect(ProcedureDurationFormatter.format(1, 'meses'), '1 mes');
      expect(ProcedureDurationFormatter.format(3, 'meses'), '3 meses');
      expect(ProcedureDurationFormatter.format(1, 'semanas'), '1 semana');
      expect(ProcedureDurationFormatter.format(6, 'semanas'), '6 semanas');
      expect(ProcedureDurationFormatter.format(1, 'días'), '1 día');
      expect(ProcedureDurationFormatter.format(5, 'días'), '5 días');
      expect(ProcedureDurationFormatter.format(1, 'horas'), '1 hora');
      expect(ProcedureDurationFormatter.format(2, 'horas'), '2 horas');
      expect(ProcedureDurationFormatter.format(1, 'minutos'), '1 minuto');
      expect(ProcedureDurationFormatter.format(90, 'minutos'), '90 minutos');

      // Verificar que valores extensos (ej. 12 meses, 52 semanas, 600 minutos) NO se truncan ni se limitan a 480
      expect(ProcedureDurationFormatter.format(12, 'meses'), '12 meses');
      expect(ProcedureDurationFormatter.format(52, 'semanas'), '52 semanas');
      expect(ProcedureDurationFormatter.format(600, 'minutos'), '600 minutos');
    });

    testWidgets('4. Escenario D: Presupuesto histórico enviado (v7 en SENT) se muestra en modo solo lectura con duración guardada',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear presupuesto con estado SENT y duración ya guardada de 3 meses
      final sentBudget = await testBudgetRepo.createBudget(
        patientId: 'patient-test-sent',
        title: 'Presupuesto Histórico Enviado',
        treatmentDurationValue: 3,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'item-sent-1',
            procedureName: 'Profilaxis Dental Profunda',
            unitPrice: 120.0,
            quantity: 1,
            subtotal: 120.0,
          ),
        ],
      );

      // Marcar como SENT
      await testBudgetRepo.sendBudget(sentBudget.id);

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-test-sent',
            patientName: 'Rosa Flores QA',
            budgetId: sentBudget.id,
            budgetRepository: testBudgetRepo,
            communicationRepository: testCommRepo,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Badge superior debe indicar ENVIADO
      expect(find.textContaining('ENVIADO'), findsWidgets);

      // 2. Sección de duración debe mostrar «Duración total estimada: 3 meses»
      expect(find.text('Duración total estimada: 3 meses'), findsOneWidget);

      // 3. Al no ser DRAFT, NO deben mostrarse los campos editables de entrada
      expect(find.byKey(const Key('treatment_duration_input')), findsNothing);
      expect(find.byKey(const Key('treatment_duration_unit_selector')), findsNothing);
    });

    testWidgets('5. Escenario E: Tarjeta visual verde menta de presupuesto en Chat O-013 incluye «Duración total estimada: 3 meses»',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final freshComm = CommunicationRepository(isTest: true);

      // Mensaje de presupuesto en el chat con duración total estimada y duración individual de procedimiento
      await freshComm.sendMessage(
        'patient-test-chat-dur',
        content: 'Presupuesto Final (v1) · S/ 350.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'bud-dur-01',
          'version': 1,
          'status': 'SENT',
          'total_amount': 350.0,
          'treatment_duration_value': 3,
          'treatment_duration_unit': 'meses',
          'treatment_duration_formatted': '3 meses',
          'items': [
            {
              'id': 'it-1',
              'procedure_name': 'Endodoncia Unirradicular',
              'tooth_fdi': 22,
              'severity': 'D1',
              'duration': '60 minutos',
              'unit_price': 250.0,
              'subtotal': 250.0,
              'is_general_service': false,
            },
            {
              'id': 'it-2',
              'procedure_name': 'Limpieza y Destartraje',
              'duration': '45 minutos',
              'unit_price': 100.0,
              'subtotal': 100.0,
              'is_general_service': true,
            },
          ],
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O070PatientChatScreen(
            patientId: 'patient-test-chat-dur',
            patientName: 'Paciente Vinculado QA',
            repository: freshComm,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // 1. Comprobar que se renderiza la tarjeta de presupuesto
      expect(find.text('Presupuesto Final'), findsOneWidget);

      // 2. Comprobar que se muestran las duraciones individuales dentro de cada ítem
      expect(find.text('Duración: 60 minutos'), findsOneWidget);
      expect(find.text('Duración: 45 minutos'), findsOneWidget);

      // 3. Comprobar que se muestra la «Duración total estimada: 3 meses» a nivel de plan completo
      expect(find.text('Duración total estimada: 3 meses'), findsOneWidget);

      // 4. Comprobar que el total es correcto
      expect(find.text('S/ 350.00'), findsWidgets);
    });

    testWidgets('6. Escenario F: Generación de PDF oficial y vista previa O-072 incluye «Duración Total Estimada del Tratamiento: 3 meses» y SHA-256',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budgetModel = await testBudgetRepo.createBudget(
        patientId: 'patient-pdf-01',
        title: 'Presupuesto Integral PDF',
        treatmentDurationValue: 3,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-pdf-1',
            procedureName: 'Endodoncia Unirradicular',
            toothNumber: 22,
            unitPrice: 250.0,
            quantity: 1,
            subtotal: 250.0,
          ),
        ],
      );

      final reportModel = ClinicalReportModel(
        reportId: 'rep-dur-001',
        reportType: 'CLINICAL_TREATMENT_REPORT',
        patientId: 'patient-pdf-01',
        patientName: 'Paciente Prueba PDF',
        clinicName: 'Clínica Dental DentiScan',
        clinicAddress: 'Jr. San Martín 450, Huánuco',
        dentistName: 'Dr. Roberto Mendoza',
        dentistCop: 'COP 45892',
        generatedAt: DateTime.now().toIso8601String(),
        version: 1,
        hashSignature: 'DS-CLIN-DUR-TEST',
        disclaimer: 'Documento oficial DentiScan verificado.',
        budgetData: budgetModel,
        findings: [],
        downloadUrl: 'https://dentiscan.app/reports/patient-pdf-01.pdf',
      );

      // 1. Generar bytes reales del PDF
      final Uint8List pdfBytes = await ClinicalDocumentPdfService.generateClinicalReportPdf(
        report: reportModel,
        budget: budgetModel,
      );

      // 2. Validar cabecera PDF real %PDF-
      expect(pdfBytes.length, greaterThan(100));
      expect(pdfBytes[0], 0x25); // %
      expect(pdfBytes[1], 0x50); // P
      expect(pdfBytes[2], 0x44); // D
      expect(pdfBytes[3], 0x46); // F
      expect(pdfBytes[4], 0x2D); // -

      // 3. Validar cálculo de hash SHA-256 reproducible
      final shaHex = ClinicalDocumentPdfService.computeSha256(pdfBytes);
      expect(shaHex.length, 64);
      expect(ClinicalDocumentPdfService.computeSha256(pdfBytes), shaHex);

      // 4. Validar que la vista oficial de reporte clínico (O-072) muestra la duración total
      await tester.pumpWidget(
        MaterialApp(
          home: O072ClinicalReportScreen(
            patientId: 'patient-pdf-01',
            patientName: 'Paciente Prueba PDF',
            budgetId: budgetModel.id,
            budgetRepository: testBudgetRepo,
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(find.text('Duración Total Estimada:'), findsOneWidget);
      expect(find.text('3 meses'), findsWidgets);
    });

    testWidgets('7. Escenario G: Modificar la duración NO altera los totales económicos ni los precios unitarios',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Crear presupuesto con total S/ 500.00
      final draft = await testBudgetRepo.createBudget(
        patientId: 'patient-cost-check',
        title: 'Presupuesto Verificación Costos',
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'item-cost-1',
            procedureName: 'Corona de Porcelana',
            toothNumber: 11,
            unitPrice: 500.0,
            quantity: 1,
            subtotal: 500.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'patient-cost-check',
            patientName: 'Carlos Gómez QA',
            budgetId: draft.id,
            budgetRepository: testBudgetRepo,
            communicationRepository: testCommRepo,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Total inicial debe ser S/ 500.00
      expect(find.text('S/ 500.00'), findsWidgets);

      // Asignar duración de 6 meses
      final inputField = find.byKey(const Key('treatment_duration_input'));
      await tester.enterText(inputField, '6');
      await tester.pumpAndSettle();

      // Verificar que la duración se muestra correctamente
      expect(find.text('Duración total estimada: 6 meses'), findsOneWidget);

      // Verificar que el TOTAL SIGUE SIENDO EXACTAMENTE S/ 500.00 (sin alteraciones de precio)
      expect(find.text('S/ 500.00'), findsWidgets);

      final updatedBudget = await testBudgetRepo.getBudgetById(draft.id);
      expect(updatedBudget.totalAmount, 500.0);
      expect(updatedBudget.subtotal, 500.0);
      expect(updatedBudget.treatmentDurationValue, 6);
      expect(updatedBudget.treatmentDurationUnit, 'meses');
    });
  });
}
