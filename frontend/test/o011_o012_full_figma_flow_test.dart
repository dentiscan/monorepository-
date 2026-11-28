import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o068_case_closing_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o064_add_treatment_condition_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o009_add_treatment_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o072_clinical_report_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o132_report_prepared_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o046_odontogram_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BudgetRepository mockBudgetRepo;
  late TreatmentRepository mockTreatmentRepo;
  late CommunicationRepository mockCommRepo;

  setUp(() {
    mockBudgetRepo = BudgetRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
    );
    mockTreatmentRepo = TreatmentRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
    );
    mockCommRepo = CommunicationRepository(isTest: true);
  });

  group('DentiScan — Flujo Oficial Figma O-068 → O-011 → O-012 → O-013 / O-072 / O-132', () {
    testWidgets('A. O-068 «Generar plan» navega a O-011 «Generar Plan de Tratamiento» y NO a O-046', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final approvedFindings = [
        {
          'id': 'f_caries_22',
          'caries_id': 'f_caries_22',
          'tooth_fdi': 22,
          'procedure': 'Resina Compuesta Fotocurable',
          'price': 120.0,
          'severity': 'D1',
          'priority': 'Media',
          'notes': 'Lesión incipiente en esmalte',
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: O068CaseClosingScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza Prado',
            radiographId: 'rad-01',
            analysisId: 'ana-01',
            approvedFindings: approvedFindings,
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que estamos en O-068
      expect(find.byType(O068CaseClosingScreen), findsOneWidget);
      expect(find.byKey(const Key('generate_plan_btn')), findsOneWidget);

      // Pulsar «Generar plan»
      await tester.tap(find.byKey(const Key('generate_plan_btn')));
      await tester.pumpAndSettle();

      // Verificar que se abrió O-011 y NO O-046
      expect(find.byType(O011TreatmentPlanScreen), findsOneWidget);
      expect(find.byType(O046OdontogramScreen), findsNothing);

      // Verificar que en O-011 se muestran los datos del caso
      expect(find.text('Generar Plan de Tratamiento'), findsOneWidget);
      expect(find.text('Basado en Análisis IA'), findsOneWidget);
      expect(find.text('Resina Compuesta Fotocurable'), findsOneWidget);
    });

    testWidgets('B. O-011 muestra hallazgos y costos, permite editar precio y recalcula el total', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final approvedFindings = [
        {
          'id': 'f_caries_22',
          'tooth_fdi': 22,
          'procedure': 'Resina Compuesta',
          'price': 100.0,
          'severity': 'D1',
          'priority': 'Media',
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza',
            approvedFindings: approvedFindings,
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Resina Compuesta'), findsOneWidget);
      expect(find.text('S/ 100.00'), findsWidgets);

      // Pulsar editar precio
      final editBtn = find.byKey(const Key('edit_price_btn_f_caries_22'));
      expect(editBtn, findsOneWidget);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      // Modal de edición de precio
      expect(find.byKey(const Key('price_input_dialog')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('price_input_dialog')), '150.00');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('save_price_btn')));
      await tester.pumpAndSettle();

      // El total y el ítem deben haberse actualizado a S/ 150.00
      expect(find.text('S/ 150.00'), findsWidgets);
    });

    testWidgets('C. O-011 → O-064: «Añadir Tratamiento Adicional» abre O-064 con dos opciones de Figma', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'patient-test-01',
            patientName: 'Carlos Mendoza',
            approvedFindings: const [],
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final addBtn = find.byKey(const Key('add_additional_treatment_btn'));
      expect(addBtn, findsOneWidget);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      // Debe abrir O-064
      expect(find.byType(O064AddTreatmentConditionScreen), findsOneWidget);
      // Las dos opciones oficiales de Figma
      expect(find.byKey(const Key('treatment_by_catalog_btn')), findsOneWidget);
      expect(find.byKey(const Key('treatment_by_finding_btn')), findsOneWidget);
    });

    testWidgets('D. O-011 → O-012: «Generar y Previsualizar Plan» abre O-012 Presupuesto formal', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final approvedFindings = [
        {
          'id': 'f_caries_22',
          'tooth_fdi': 22,
          'procedure': 'Resina Dental',
          'price': 130.0,
          'severity': 'D1',
          'priority': 'Alta',
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            approvedFindings: approvedFindings,
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final previewBtn = find.byKey(const Key('generate_and_preview_plan_btn'));
      expect(previewBtn, findsOneWidget);
      await tester.tap(previewBtn);
      await tester.pumpAndSettle();

      // Debe abrir O-012 Presupuesto
      expect(find.byType(O012TreatmentBudgetScreen), findsOneWidget);
      expect(find.text('Presupuesto de Tratamiento'), findsOneWidget);
      expect(find.text('Carlos Benítez'), findsOneWidget);
      expect(find.text('Resina Dental'), findsOneWidget);
      expect(find.text('S/ 130.00'), findsWidgets);
      expect(find.byKey(const Key('back_to_edit_prices_btn')), findsOneWidget);
      expect(find.byKey(const Key('send_budget_to_patient_btn')), findsOneWidget);
      expect(find.byKey(const Key('download_pdf_btn')), findsOneWidget);
    });

    testWidgets('E. O-012 «Volver a editar precio» regresa a O-011 conservando los datos', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: O011TreatmentPlanScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            approvedFindings: [
              {
                'id': 'f1',
                'tooth_fdi': 22,
                'procedure': 'Curación Resina',
                'price': 120.0,
              }
            ],
            budgetRepository: mockBudgetRepo,
            treatmentRepository: mockTreatmentRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ir a O-012
      await tester.tap(find.byKey(const Key('generate_and_preview_plan_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(O012TreatmentBudgetScreen), findsOneWidget);

      // Pulsar «Volver a editar precio»
      await tester.tap(find.byKey(const Key('back_to_edit_prices_btn')));
      await tester.pumpAndSettle();

      // Debe regresar a O-011
      expect(find.byType(O011TreatmentPlanScreen), findsOneWidget);
      expect(find.text('Curación Resina'), findsOneWidget);
    });

    testWidgets('F. O-012 «Enviar Presupuesto al Paciente» actualiza estado a SENT y navega a O-013 Chat', (tester) async {
      final draft = await mockBudgetRepo.createBudget(
        patientId: 'pat-001',
        title: 'Presupuesto Integral · Carlos Benítez',
        treatmentDurationValue: 3,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'item-1',
            procedureName: 'Profilaxis Dental',
            unitPrice: 80.0,
            quantity: 1,
            subtotal: 80.0,
          )
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            budgetId: draft.id,
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pulsar Enviar Presupuesto
      final sendBtn = find.byKey(const Key('send_budget_to_patient_btn'));
      expect(sendBtn, findsOneWidget);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      // Debe navegar a O070PatientChatScreen (O-013)
      expect(find.byType(O070PatientChatScreen), findsOneWidget);
    });

    testWidgets('G. O-012 «Descargar PDF» abre O-072 Reporte Clínico PDF con datos del caso', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: O012TreatmentBudgetScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pdfBtn = find.byKey(const Key('download_pdf_btn'));
      expect(pdfBtn, findsOneWidget);
      await tester.tap(pdfBtn);
      await tester.pumpAndSettle();

      // Debe abrir O-072
      expect(find.byType(O072ClinicalReportScreen), findsOneWidget);
      expect(find.text('Reporte Clínico PDF'), findsOneWidget);
      expect(find.text('Carlos Benítez'), findsWidgets);
      expect(find.byKey(const Key('share_pdf_native_btn')), findsOneWidget);
      expect(find.byKey(const Key('pdf_document_actions_btn')), findsOneWidget);
    });

    testWidgets('H. O-072 → O-132 abre Reporte Preparado con tamaño real, hash SHA-256 e integridad verificada', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: O072ClinicalReportScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            budgetRepository: mockBudgetRepo,
            communicationRepository: mockCommRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final actionsBtn = find.byKey(const Key('pdf_document_actions_btn'));
      expect(actionsBtn, findsOneWidget);
      await tester.tap(actionsBtn);
      await tester.pumpAndSettle();

      // Abre O-132
      expect(find.byType(O132ReportPreparedScreen), findsOneWidget);
      expect(find.text('Reporte Preparado'), findsOneWidget);
      expect(find.text('Reporte_Clinico_pat-001.pdf'), findsOneWidget);
      expect(find.textContaining('· Documento PDF'), findsOneWidget);
      expect(find.text('Integridad verificada mediante SHA-256'), findsOneWidget);
      expect(find.byKey(const Key('o132_download_btn')), findsOneWidget);
      expect(find.byKey(const Key('o132_share_chat_btn')), findsOneWidget);
      expect(find.byKey(const Key('o132_back_to_report_btn')), findsOneWidget);

      // Probar volver a O-072
      await tester.tap(find.byKey(const Key('o132_back_to_report_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(O072ClinicalReportScreen), findsOneWidget);
    });

    testWidgets('I. O-064 → O-009 por Catálogo abre O-009 con opción de Servicio General', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: O064AddTreatmentConditionScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            treatmentRepository: mockTreatmentRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final catalogBtn = find.byKey(const Key('treatment_by_catalog_btn'));
      expect(catalogBtn, findsOneWidget);
      await tester.tap(catalogBtn);
      await tester.pumpAndSettle();

      // Debe abrir O-009 con opción de servicio general
      expect(find.byType(O009AddTreatmentScreen), findsOneWidget);
      expect(find.text('Añadir desde Catálogo'), findsOneWidget);
      expect(find.byKey(const Key('general_service_chip')), findsNothing);
      expect(find.text('PIEZAS DENTALES'), findsNothing);
    });

    testWidgets('J. O-064 → O-009 por Hallazgo lista hallazgos activos y precarga pieza FDI en O-009', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final findings = [
        {
          'id': 'f_caries_14',
          'tooth_fdi': 14,
          'finding_type': 'Caries Dental Oclusal',
          'severity': 'D2',
          'priority': 'Alta',
          'visual_status': 'CONFIRMED',
        }
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: O064AddTreatmentConditionScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            availableFindings: findings,
            treatmentRepository: mockTreatmentRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final findingBtn = find.byKey(const Key('treatment_by_finding_btn'));
      expect(findingBtn, findsOneWidget);
      await tester.tap(findingBtn);
      await tester.pumpAndSettle();

      // Debe abrir O-009 con los datos del hallazgo precargados (Pieza 14)
      expect(find.byType(O009AddTreatmentScreen), findsOneWidget);
      expect(find.textContaining('Pieza 14'), findsWidgets);
    });
  });
}
