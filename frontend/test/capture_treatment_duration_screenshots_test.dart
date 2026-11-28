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
import 'package:frontend/features/patients/presentation/screens/o012_treatment_budget_screen.dart';
import 'package:frontend/features/patients/presentation/screens/o072_clinical_report_screen.dart';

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

  group('Captura Visual DentiScan: Duración Total del Tratamiento (O-012, O-013, O-072)', () {
    testWidgets('1. 48_o012_duracion_tratamiento_seccion.png (O-012 con la nueva sección «DURACIÓN DEL TRATAMIENTO»)',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'pat-capture-001',
        title: 'Presupuesto Integral Odontología',
        treatmentDurationValue: 3,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-c1',
            procedureName: 'Endodoncia Unirradicular',
            toothNumber: 22,
            unitPrice: 250.0,
            quantity: 1,
            subtotal: 250.0,
          ),
          BudgetItemModel(
            id: 'it-c2',
            procedureName: 'Limpieza y Destartraje',
            unitPrice: 100.0,
            quantity: 1,
            subtotal: 100.0,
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
              patientId: 'pat-capture-001',
              patientName: 'Juan Pérez QA',
              budgetId: budget.id,
              budgetRepository: mockBudgetRepo,
              communicationRepository: mockCommRepo,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyO012, '48_o012_duracion_tratamiento_seccion.png');
    });

    testWidgets('2. 49_o013_chat_tarjeta_con_duracion_total.png (O-013 con la tarjeta de presupuesto reflejando duración total)',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final freshComm = CommunicationRepository(isTest: true);

      await freshComm.sendMessage(
        'pat-capture-chat-01',
        content: 'Estimado paciente, adjunto la propuesta de tratamiento formal aprobada.',
        messageType: 'TEXT',
      );

      await freshComm.sendMessage(
        'pat-capture-chat-01',
        content: 'Presupuesto Final (v1) · S/ 350.00',
        messageType: 'TREATMENT_BUDGET',
        metadata: {
          'type': 'TREATMENT_BUDGET',
          'budget_id': 'bud-capture-01',
          'version': 1,
          'status': 'SENT',
          'total_amount': 350.0,
          'treatment_duration_value': 3,
          'treatment_duration_unit': 'meses',
          'treatment_duration_formatted': '3 meses',
          'items': [
            {
              'id': 'it-c1',
              'procedure_name': 'Endodoncia Unirradicular',
              'tooth_fdi': 22,
              'severity': 'D1',
              'duration': '60 minutos',
              'unit_price': 250.0,
              'subtotal': 250.0,
              'is_general_service': false,
            },
            {
              'id': 'it-c2',
              'procedure_name': 'Limpieza y Destartraje',
              'duration': '45 minutos',
              'unit_price': 100.0,
              'subtotal': 100.0,
              'is_general_service': true,
            },
          ],
        },
      );

      final keyO013 = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: keyO013,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O070PatientChatScreen(
              patientId: 'pat-capture-chat-01',
              patientName: 'Paciente Vinculado QA',
              repository: freshComm,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyO013, '49_o013_chat_tarjeta_con_duracion_total.png');
    });

    testWidgets('3. 50_o072_reporte_pdf_con_duracion_total.png (O-072 Reporte Clínico PDF con Duración Total Estimada)',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budget = await mockBudgetRepo.createBudget(
        patientId: 'pat-capture-pdf-01',
        title: 'Presupuesto Integral PDF',
        treatmentDurationValue: 3,
        treatmentDurationUnit: 'meses',
        items: [
          BudgetItemModel(
            id: 'it-p1',
            procedureName: 'Endodoncia Unirradicular',
            toothNumber: 22,
            unitPrice: 250.0,
            quantity: 1,
            subtotal: 250.0,
          ),
          BudgetItemModel(
            id: 'it-p2',
            procedureName: 'Limpieza y Destartraje',
            unitPrice: 100.0,
            quantity: 1,
            subtotal: 100.0,
          ),
        ],
      );

      final keyO072 = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: keyO072,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O072ClinicalReportScreen(
              patientId: 'pat-capture-pdf-01',
              patientName: 'Juan Pérez QA',
              budgetId: budget.id,
              budgetRepository: mockBudgetRepo,
              communicationRepository: mockCommRepo,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      await saveScreenshot(tester, keyO072, '50_o072_reporte_pdf_con_duracion_total.png');
    });

    testWidgets('4. 51_o012_advertencia_duracion_obligatoria.png (O-012 con modal de advertencia y validación obligatoria)',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final budgetWithoutDuration = await mockBudgetRepo.createBudget(
        patientId: 'pat-capture-val-01',
        title: 'Presupuesto Integral Odontología',
        items: [
          BudgetItemModel(
            id: 'it-val-1',
            procedureName: 'Endodoncia Unirradicular',
            toothNumber: 22,
            unitPrice: 250.0,
            quantity: 1,
            subtotal: 250.0,
          ),
          BudgetItemModel(
            id: 'it-val-2',
            procedureName: 'Limpieza y Destartraje',
            unitPrice: 100.0,
            quantity: 1,
            subtotal: 100.0,
          ),
        ],
      );

      final keyValO012 = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: keyValO012,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: O012TreatmentBudgetScreen(
              patientId: 'pat-capture-val-01',
              patientName: 'Juan Pérez QA',
              budgetId: budgetWithoutDuration.id,
              budgetRepository: mockBudgetRepo,
              communicationRepository: mockCommRepo,
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Reproducir el flujo del usuario: escribir 4, luego borrarlo completamente
      final durationInput = find.byKey(const Key('treatment_duration_input'));
      expect(durationInput, findsOneWidget);
      await tester.enterText(durationInput, '4');
      await tester.pumpAndSettle();

      await tester.enterText(durationInput, '');
      await tester.pumpAndSettle();

      // Pulsar Enviar Presupuesto al Paciente
      final sendBtn = find.byKey(const Key('send_budget_to_patient_btn'));
      expect(sendBtn, findsOneWidget);
      await tester.tap(sendBtn);
      await tester.pumpAndSettle();

      // Verificar que el diálogo de advertencia esté desplegado
      expect(find.byKey(const Key('duration_validation_dialog')), findsOneWidget);
      expect(find.text('No se puede enviar el presupuesto'), findsOneWidget);

      await saveScreenshot(tester, keyValO012, '51_o012_advertencia_duracion_obligatoria.png');
    });
  });
}

