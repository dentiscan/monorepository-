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

  testWidgets('Captura de pantalla P-081, P-074, P-076 y O-150', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final keyP081 = GlobalKey();

    final budget = await mockBudgetRepo.createBudget(
      patientId: 'pat-capture-01',
      title: 'Plan Odontológico Integral',
      treatmentDurationValue: 30,
      treatmentDurationUnit: 'minutos',
      items: [
        BudgetItemModel(
          id: 'item-curacion',
          procedureName: 'Curación Simple Resina',
          toothNumber: 35,
          unitPrice: 120.0,
          quantity: 1,
          subtotal: 120.0,
          notes: 'Caries oclusal incipiente',
        ),
        BudgetItemModel(
          id: 'item-destartraje',
          procedureName: 'Destartraje y Profilaxis',
          unitPrice: 80.0,
          quantity: 1,
          subtotal: 80.0,
          notes: 'Servicio clínico preventivo',
        ),
      ],
    );

    final sentBudget = await mockBudgetRepo.sendBudget(budget.id);

    final sentMsg = await mockCommRepo.sendMessage(
      'pat-capture-01',
      content: 'Presupuesto Final (v1) · S/ 200.00',
      messageType: 'TREATMENT_BUDGET',
      metadata: {
        'type': 'TREATMENT_BUDGET',
        'budget_id': sentBudget.id,
        'title': 'Plan de tratamiento odontológico',
        'version': 1,
        'patient_id': 'pat-capture-01',
        'patient_name': 'Paciente Vinculado QA',
        'status': 'SENT',
        'currency': 'PEN',
        'total_amount': 200.0,
        'subtotal': 200.0,
        'treatment_duration_value': 30,
        'treatment_duration_unit': 'minutos',
        'treatment_duration_formatted': '30 minutos',
        'sent_at': '2026-11-07T05:00:00Z',
        'items': [
          {
            'id': 'item-curacion',
            'procedure_name': 'Curación Simple Resina',
            'tooth_number': 35,
            'tooth_fdi': 35,
            'severity': 'D1',
            'priority': 'Media',
            'duration': '30 minutos',
            'unit_price': 120.0,
            'notes': 'Caries oclusal incipiente confirmada clínicamente',
            'is_general_service': false,
          },
          {
            'id': 'item-destartraje',
            'procedure_name': 'Destartraje y Profilaxis',
            'tooth_number': null,
            'tooth_fdi': null,
            'duration': '30 minutos',
            'unit_price': 80.0,
            'notes': 'Servicio clínico preventivo general',
            'is_general_service': true,
          },
        ],
      },
    );

    await tester.pumpWidget(
      RepaintBoundary(
        key: keyP081,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'Roboto',
            colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF007791)),
          ),
          home: O070PatientChatScreen(
            patientId: 'pat-capture-01',
            patientName: 'Paciente Vinculado QA',
            currentUserRole: 'PATIENT',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Capturar P-081 Tarjeta PLAN APROBADO en la sesión del paciente
    await saveScreenshot(tester, keyP081, '208_p081_patient_chat_plan_aprobado.png');

    // 2. Pulsar botón Aceptar Plan y Pagar para abrir el modal P-074 / P-075
    final acceptBtn = find.byKey(Key('p081_accept_and_pay_btn_${sentMsg.id}'));
    expect(acceptBtn, findsOneWidget);
    await tester.tap(acceptBtn);
    await tester.pumpAndSettle();

    // Capturar modal de revisión P-074 / P-075
    await saveScreenshot(tester, keyP081, '209_p074_plan_revision_modal.png');

    // 3. Confirmar aceptación del plan
    final confirmAcceptBtn = find.byKey(const Key('p081_confirm_acceptance_btn'));
    expect(confirmAcceptBtn, findsOneWidget);
    await tester.tap(confirmAcceptBtn);
    await tester.pumpAndSettle();

    // Capturar modal de confirmación formal P-076 / P-064
    await saveScreenshot(tester, keyP081, '210_p076_plan_accepted_modal.png');

    // 4. Cerrar modal y probar vista odontólogo (O-150 / O-012)
    final closeBtn = find.text('Cerrar');
    if (closeBtn.evaluate().isNotEmpty) {
      await tester.tap(closeBtn);
      await tester.pumpAndSettle();
    }

    final keyO150 = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: keyO150,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily: 'Roboto',
            colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF007791)),
          ),
          home: O070PatientChatScreen(
            patientId: 'pat-capture-01',
            patientName: 'Paciente Vinculado QA',
            currentUserRole: 'DENTIST',
            repository: mockCommRepo,
            budgetRepository: mockBudgetRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Capturar vista del odontólogo O-150 intacta
    await saveScreenshot(tester, keyO150, '211_o150_dentist_chat_preserved.png');
  });
}
