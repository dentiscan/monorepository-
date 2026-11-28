import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o064_add_treatment_condition_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o072_clinical_report_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o132_report_prepared_screen.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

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

  group('Captura Visual Flujo Oficial Figma: O-011, O-064, O-012, O-072, O-132', () {
    testWidgets('1. O-011 · Generar Plan de Tratamiento', (tester) async {
      tester.view.physicalSize = const Size(800, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final keyO011 = GlobalKey();
      final approvedFindings = [
        {
          'id': 'f_caries_22',
          'caries_id': 'f_caries_22',
          'tooth_fdi': 22,
          'procedure': 'Endodoncia Unirradicular',
          'price': 250.0,
          'severity': 'D1',
          'priority': 'Alta',
          'notes': 'Posible lesión cariosa en pieza 22 con endodoncia confirmada por odontólogo.',
          'duration_value': 30,
          'duration_unit': 'minutos',
        }
      ];

      await tester.pumpWidget(
        RepaintBoundary(
          key: keyO011,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O011TreatmentPlanScreen(
              patientId: 'pat-real-001',
              patientName: 'Carlos Mendoza Prado',
              radiographId: 'rad-pano-001',
              analysisId: 'ana-001',
              approvedFindings: approvedFindings,
              budgetRepository: mockBudgetRepo,
              treatmentRepository: mockTreatmentRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyO011, '32_o011_generar_plan_de_tratamiento.png');
    });

    testWidgets('2. O-064 · Agregar Tratamiento por Condición', (tester) async {
      tester.view.physicalSize = const Size(800, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final keyO064 = GlobalKey();
      final approvedFindings = [
        {
          'id': 'f_caries_22',
          'caries_id': 'f_caries_22',
          'tooth_fdi': 22,
          'procedure': 'Endodoncia Unirradicular',
          'price': 250.0,
          'severity': 'D1',
          'priority': 'Alta',
          'notes': 'Posible lesión cariosa en pieza 22 con endodoncia confirmada por odontólogo.',
        }
      ];

      await tester.pumpWidget(
        RepaintBoundary(
          key: keyO064,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O064AddTreatmentConditionScreen(
              patientId: 'pat-real-001',
              patientName: 'Carlos Mendoza Prado',
              availableFindings: approvedFindings,
              treatmentRepository: mockTreatmentRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyO064, '33_o064_agregar_tratamiento_por_condicion.png');
    });

    testWidgets('3. O-012 · Presupuesto de Tratamiento', (tester) async {
      tester.view.physicalSize = const Size(800, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final draftBudget = await mockBudgetRepo.createBudget(
        patientId: 'pat-real-001',
        title: 'Presupuesto Integral · Carlos Mendoza Prado',
        items: [
          BudgetItemModel(
            id: 'f_caries_22',
            procedureName: 'Endodoncia Unirradicular',
            toothNumber: 22,
            unitPrice: 250.0,
            quantity: 1,
            subtotal: 250.0,
            notes: 'Posible lesión cariosa en pieza 22 con endodoncia confirmada por odontólogo.',
          ),
        ],
      );

      final keyO012 = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: keyO012,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O012TreatmentBudgetScreen(
              patientId: 'pat-real-001',
              patientName: 'Carlos Mendoza Prado',
              budgetId: draftBudget.id,
              budgetRepository: mockBudgetRepo,
              communicationRepository: mockCommRepo,
              itemMetadata: {
                'f_caries_22': {
                  'tooth_fdi': 22,
                  'procedure': 'Endodoncia Unirradicular',
                  'severity': 'D1',
                  'priority': 'Alta',
                  'duration': '30 minutos',
                  'catalog_price': 250.0,
                  'notes': 'Posible lesión cariosa en pieza 22 con endodoncia confirmada por odontólogo.',
                }
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyO012, '34_o012_presupuesto_de_tratamiento.png');
    });

    testWidgets('4. O-072 · Reporte Clínico PDF', (tester) async {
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
      await saveScreenshot(tester, keyO072, '35_o072_reporte_clinico_pdf.png');
    });

    testWidgets('5. O-132 · Reporte Preparado', (tester) async {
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
      await saveScreenshot(tester, keyO132, '36_o132_reporte_preparado.png');
    });
  });
}
