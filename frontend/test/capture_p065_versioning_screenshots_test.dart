import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';
import 'package:frontend/features/communications/presentation/o070_patient_chat_screen.dart';
import 'package:frontend/features/communications/presentation/p065_outdated_plan_modal.dart';
import 'package:frontend/features/patients/data/budget_repository.dart';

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

  late BudgetRepository mockBudgetRepo;
  late CommunicationRepository mockCommRepo;

  setUpAll(() async {
    await loadRealFonts();
  });

  setUp(() {
    CommunicationRepository.resetMocks();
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

  testWidgets('Captura de pantallas: Odontólogo O-013 botones, Paciente P-081 versión sustituida, Modal P-065 y consulta histórica', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // 1. CAPTURA VISTA ODONTÓLOGO (O-013 / O-150): Presupuesto Final con botones «Enviar Plan (PDF)» y «Editar plan»
    final keyDentist = GlobalKey();
    final budget1 = await mockBudgetRepo.createBudget(
      patientId: 'pat-cap-01',
      title: 'Plan Restaurador Integral V1',
      treatmentDurationValue: 30,
      treatmentDurationUnit: 'minutos',
      items: [
        BudgetItemModel(
          id: 'item-1',
          procedureName: 'Curación Simple Resina',
          toothNumber: 35,
          unitPrice: 120.0,
          subtotal: 120.0,
        ),
      ],
    );
    final sent1 = await mockBudgetRepo.sendBudget(budget1.id);

    final msgDentist = await mockCommRepo.sendMessage(
      'pat-cap-01',
      content: 'Presupuesto Final (v1) · S/ 120.00',
      messageType: 'TREATMENT_BUDGET',
      metadata: {
        'type': 'TREATMENT_BUDGET',
        'budget_id': sent1.id,
        'plan_id': sent1.planId,
        'title': sent1.title,
        'version': sent1.version,
        'patient_id': 'pat-cap-01',
        'status': 'SENT',
        'currency': 'PEN',
        'total_amount': 120.0,
        'subtotal': 120.0,
        'treatment_duration_formatted': '30 minutos',
        'is_current': true,
        'items': [
          {
            'id': 'item-1',
            'procedure_name': 'Curación Simple Resina',
            'tooth_fdi': 35,
            'unit_price': 120.0,
            'duration': '30 minutos',
          }
        ],
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        home: RepaintBoundary(
          key: keyDentist,
          child: Scaffold(
            body: O070PatientChatScreen(
              patientId: 'pat-cap-01',
              patientName: 'Carlos Mendoza Prado',
              currentUserRole: 'DENTIST',
              repository: mockCommRepo,
              budgetRepository: mockBudgetRepo,
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await saveScreenshot(tester, keyDentist, '212_o013_dentist_chat_buttons.png');

    // 2. CAPTURA VISTA PACIENTE (P-081): Con V1 sustituida por V2
    final keyPatient = GlobalKey();
    CommunicationRepository.resetMocks();

    final v2 = await mockBudgetRepo.createBudget(
      patientId: 'pat-cap-02',
      planId: sent1.planId,
      parentBudgetId: sent1.id,
      title: 'Plan Restaurador Modificado V2',
      treatmentDurationValue: 45,
      treatmentDurationUnit: 'minutos',
      items: [
        BudgetItemModel(
          id: 'item-1',
          procedureName: 'Curación Simple Resina',
          toothNumber: 35,
          unitPrice: 100.0,
          subtotal: 100.0,
        ),
        BudgetItemModel(
          id: 'item-2',
          procedureName: 'Limpieza Profiláctica',
          unitPrice: 50.0,
          subtotal: 50.0,
        ),
      ],
    );
    final sent2 = await mockBudgetRepo.sendBudget(v2.id);

    // Mensaje V1 superseded
    final msgV1 = await mockCommRepo.sendMessage(
      'pat-cap-02',
      content: 'Presupuesto Final (v1) · S/ 120.00',
      messageType: 'TREATMENT_BUDGET',
      metadata: {
        'type': 'TREATMENT_BUDGET',
        'budget_id': sent1.id,
        'plan_id': sent1.planId,
        'title': sent1.title,
        'version': 1,
        'status': 'SUPERSEDED',
        'total_amount': 120.0,
        'treatment_duration_formatted': '30 minutos',
        'is_current': false,
        'items': [
          {
            'id': 'item-1',
            'procedure_name': 'Curación Simple Resina',
            'tooth_fdi': 35,
            'unit_price': 120.0,
          }
        ],
      },
    );

    // Mensaje V2 vigente
    final msgV2 = await mockCommRepo.sendMessage(
      'pat-cap-02',
      content: 'Presupuesto Final (v2) · S/ 150.00',
      messageType: 'TREATMENT_BUDGET',
      metadata: {
        'type': 'TREATMENT_BUDGET',
        'budget_id': sent2.id,
        'plan_id': sent2.planId,
        'title': sent2.title,
        'version': 2,
        'status': 'SENT',
        'total_amount': 150.0,
        'treatment_duration_formatted': '45 minutos',
        'is_current': true,
        'items': [
          {
            'id': 'item-1',
            'procedure_name': 'Curación Simple Resina',
            'tooth_fdi': 35,
            'unit_price': 100.0,
          },
          {
            'id': 'item-2',
            'procedure_name': 'Limpieza Profiláctica',
            'unit_price': 50.0,
          }
        ],
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        builder: (context, child) => RepaintBoundary(
          key: keyPatient,
          child: child ?? const SizedBox(),
        ),
        home: Scaffold(
          body: O070PatientChatScreen(
            patientId: 'pat-cap-02',
            patientName: 'Carlos Mendoza Prado',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await saveScreenshot(tester, keyPatient, '213_p081_patient_chat_superseded_card.png');

    // 3. CAPTURA MODAL P-065: «Hay una nueva versión del presupuesto»
    final supersededBtn = find.byKey(Key('p081_superseded_version_btn_${msgV1.id}'));
    await tester.tap(supersededBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await saveScreenshot(tester, keyPatient, '214_p065_outdated_plan_modal.png');

    // 4. CAPTURA MODAL DE CONSULTA HISTÓRICA (Solo Consulta)
    final viewHistBtn = find.byKey(const Key('p065_view_historical_plan_btn'));
    await tester.tap(viewHistBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await saveScreenshot(tester, keyPatient, '215_p065_historical_plan_readonly_modal.png');

    // Cerrar diálogo para teardown limpio
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();

    // 5. CAPTURA MODAL DE REVISIÓN PREVIA (Estado A - Figma P-075 / P-074) con los 3 botones
    final acceptV2Btn = find.byKey(Key('p081_accept_and_pay_btn_${msgV2.id}'));
    await tester.tap(acceptV2Btn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await saveScreenshot(tester, keyPatient, '217_p074_pre_acceptance_review_modal.png');

    // 5.1 CAPTURA PANTALLA COMPLETA P-074 (Figma P-074: Plan de tratamiento)
    final openDocBtn = find.byKey(const Key('p075_open_document_btn'));
    await tester.tap(openDocBtn);
    await tester.pumpAndSettle();
    await saveScreenshot(tester, keyPatient, '218_p074_treatment_plan_document_screen.png');

    // 5.2 RETORNAR AL MODAL MEDIANTE «Revisar y aceptar»
    final reviewAndAcceptBtn = find.byKey(const Key('p074_review_and_accept_btn'));
    await tester.tap(reviewAndAcceptBtn);
    await tester.pumpAndSettle();

    // 6. CAPTURA MODAL OFICIAL P-064 (Estado B - Figma P-064: ¡Plan de tratamiento aceptado!)
    final confirmAcceptBtn = find.byKey(const Key('p081_confirm_acceptance_btn'));
    await tester.tap(confirmAcceptBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await saveScreenshot(tester, keyPatient, '216_p064_treatment_accepted_modal.png');

    // Cerrar modal P-064
    await tester.tap(find.byKey(const Key('p064_continue_to_payment_btn')));
    await tester.pumpAndSettle();
  });
}

