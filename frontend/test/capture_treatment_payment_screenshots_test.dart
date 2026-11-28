import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/finances/data/clinical_duration_helper.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/finances/presentation/p025_link_yape_screen.dart';
import 'package:frontend/features/finances/presentation/p026_add_card_screen.dart';
import 'package:frontend/features/finances/presentation/p029_installment_plan_screen.dart';
import 'package:frontend/features/finances/presentation/p078_treatment_payment_screen.dart';
import 'package:frontend/features/finances/presentation/p082_payment_approved_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o086_payment_unauthorized_screen.dart';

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

  setUpAll(() async {
    await loadRealFonts();
    PatientPaymentRepository.setTestMode(true);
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
      debugPrint('Saved screenshot to: $artifactDir/$filename and ../docs/screenshots/$filename');
    });
  }

  // Captura 221: P-078 Pago de Tratamiento
  testWidgets('Capture 221: P-078 Treatment Payment Screen', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repaintKey = GlobalKey();

    PatientPaymentRepository.setMockState(
      card: PatientPaymentMethod(
        id: 'card-qa-1',
        type: 'TARJETA',
        brand: 'Visa',
        lastFour: '4242',
        holder: 'Carlos Mendoza Prado',
        expMonth: '12',
        expYear: '2028',
      ),
      yape: PatientPaymentMethod(
        id: 'yape-qa-1',
        type: 'YAPE',
        phoneNumber: '987654321',
        holder: 'Carlos Mendoza',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.light(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        ),
        home: RepaintBoundary(
          key: repaintKey,
          child: const P078TreatmentPaymentScreen(
            budgetId: 'bg-qa-001',
            planId: 'TX-01',
            version: 1,
            patientId: 'patient-qa-01',
            patientName: 'Carlos Mendoza Prado',
            totalAmount: 100.0,
            procedureCount: 1,
            items: [
              {
                'id': 'it-1',
                'procedure_name': 'Extracción Simple',
                'tooth_number': 35,
                'price': 100.0,
              }
            ],
            treatmentDurationValue: 4,
            treatmentDurationUnit: 'meses',
            clinicName: 'Clínica Dental DentiScan Central',
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await saveScreenshot(tester, repaintKey, '221_p078_treatment_payment_screen.png');
  });

  // Captura 222: P-026 Agregar Tarjeta
  testWidgets('Capture 222: P-026 Add Card Screen', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repaintKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.light(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        ),
        home: RepaintBoundary(
          key: repaintKey,
          child: const P026AddCardScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await saveScreenshot(tester, repaintKey, '222_p026_patient_add_card_screen.png');
  });

  // Captura 223: P-025 Vincular Yape
  testWidgets('Capture 223: P-025 Link Yape Screen', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repaintKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.light(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        ),
        home: RepaintBoundary(
          key: repaintKey,
          child: const P025LinkYapeScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await saveScreenshot(tester, repaintKey, '223_p025_patient_link_yape_screen.png');
  });

  // Captura 224: P-029 Pago en Cuotas
  testWidgets('Capture 224: P-029 Installment Plan Screen', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repaintKey = GlobalKey();

    final eligibility = ClinicalTreatmentDurationHelper.evaluateEligibility(
      durationValue: 12,
      durationUnit: 'meses',
      isCreditCard: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.light(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        ),
        home: RepaintBoundary(
          key: repaintKey,
          child: P029InstallmentPlanScreen(
            planId: 'TX-01',
            version: 1,
            totalAmount: 100.0,
            durationValue: 12,
            durationUnit: 'meses',
            initiallySelectedCount: 3,
            eligibility: eligibility,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await saveScreenshot(tester, repaintKey, '224_p029_installment_plan_screen.png');
  });

  // Captura 225: P-082 Pago Aprobado
  testWidgets('Capture 225: P-082 Payment Approved Screen', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repaintKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.light(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        ),
        home: RepaintBoundary(
          key: repaintKey,
          child: const P082PaymentApprovedScreen(
            planId: 'TX-01',
            version: 1,
            amountPaid: 33.34,
            remainingBalance: 66.66,
            totalInstallments: 3,
            paidInstallmentNumber: 1,
            receiptNumber: 'REC-2026-QA001',
            paymentMethodTitle: 'Tarjeta de Crédito (•••• 4242)',
            patientName: 'Carlos Mendoza Prado',
            clinicName: 'Clínica Dental DentiScan Central',
            transactionId: 'culqi_charge_qa_982734',
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await saveScreenshot(tester, repaintKey, '225_p082_payment_approved_screen.png');
  });

  // Captura 226: O-086 Pago No Autorizado (Modo Paciente)
  testWidgets('Capture 226: O-086 Patient Unauthorized Screen', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final repaintKey = GlobalKey();

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.light(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        ),
        home: RepaintBoundary(
          key: repaintKey,
          child: const O086PaymentUnauthorizedScreen(
            data: {
              'is_patient': true,
              'plan_title': 'Plan #TX-01 · Versión 1',
              'patient_name': 'Carlos Mendoza Prado',
              'treatment_amount': 100.0,
              'error_code': 'card_declined',
              'error_message': 'La entidad bancaria rechazó la transacción (código 0002).',
              'payment_method': 'card',
            },
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    await saveScreenshot(tester, repaintKey, '226_o086_patient_unauthorized_screen.png');
  });
}

