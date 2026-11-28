import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';
import 'package:frontend/features/patients/data/treatment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/o011_treatment_plan_screen.dart';

const String artifactDir = 'C:/Users/bruce/.gemini/antigravity/brain/f7cb0eed-4b2a-4d4d-8929-2896fe19aa6d';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BudgetRepository mockBudgetRepo;
  late TreatmentRepository mockTreatmentRepo;

  setUp(() {
    mockBudgetRepo = BudgetRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
    );
    mockTreatmentRepo = TreatmentRepository(
      dio: Dio(),
      secureStorage: const FlutterSecureStorage(),
    );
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

  testWidgets('Captura de pantalla de O-011: Activos, Exclusión Reversible con Borde Rojo y Restauración', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final keyO011 = GlobalKey();
    final approvedFindings = [
      {
        'id': 'f_caries_35',
        'caries_id': 'f_caries_35',
        'tooth_fdi': 35,
        'associated_fdi': '35',
        'procedure': 'Curación Simple Resina',
        'price': 120.0,
        'severity': 'D1',
        'priority': 'Media',
        'notes': 'Caries oclusal incipiente confirmada clínicamente',
      },
      {
        'id': 'f_caries_14',
        'caries_id': 'f_caries_14',
        'tooth_fdi': 14,
        'associated_fdi': '14',
        'procedure': 'Incrustación Estética Onlay',
        'price': 350.0,
        'severity': 'D3',
        'priority': 'Alta',
        'notes': 'Lesión moderada con compromiso cuspídeo',
      },
    ];

    await tester.pumpWidget(
      RepaintBoundary(
        key: keyO011,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: O011TreatmentPlanScreen(
            patientId: 'pat-real-001',
            patientName: 'Paciente Vinculado QA',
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

    // 1. Captura estado inicial: 2 procedimientos activos con botones Editar Precio y Eliminar
    await saveScreenshot(tester, keyO011, '205_o011_plan_tratamiento_activos.png');

    // 2. Pulsar Eliminar en la primera tarjeta (f_caries_35)
    await tester.tap(find.byKey(const Key('p011_delete_item_btn_f_caries_35')));
    await tester.pumpAndSettle();

    // Captura estado excluido: contorno rojo, tachado, badge [Excluido del plan], botón Restaurar y total actualizado
    await saveScreenshot(tester, keyO011, '206_o011_plan_tratamiento_excluido_restaurar.png');

    // 3. Pulsar Restaurar en la tarjeta excluida
    await tester.tap(find.byKey(const Key('p011_restore_item_btn_f_caries_35')));
    await tester.pumpAndSettle();

    // Captura estado restaurado: reincorporado a total y botones originales
    await saveScreenshot(tester, keyO011, '207_o011_plan_tratamiento_restaurado.png');
  });
}

