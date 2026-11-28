import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/finances/presentation/p022_payments_dashboard_screen.dart';
import 'package:frontend/features/finances/presentation/p083_payment_receipt_modal.dart';
import 'package:frontend/features/finances/services/payment_receipt_pdf_service.dart';

void main() {
  setUp(() {
    PatientPaymentRepository.setTestMode(true);
    PatientPaymentRepository.resetMocks();
  });

  Widget buildTestWidget({
    required PatientDashboardState state,
    VoidCallback? onBack,
    Future<void> Function()? onRefresh,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: P022PaymentsDashboardScreen(
          dashboardState: state,
          patientId: 'patient-test-uuid',
          patientName: 'Paciente Vinculado QA',
          clinicName: 'Clínica Dental Controlada QA',
          onBack: onBack ?? () {},
          onRefresh: onRefresh,
        ),
      ),
    );
  }

  testWidgets('P-022: Muestra tarjeta de Orden Clínica Pagada en Sección 1 e Historial con badge ORDEN CLÍNICA', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = PatientDashboardState(
      budgets: const [],
      clinicalOrders: [
        {
          'id': 'c19c1ea3-35a1-4483-9925-b4e6e9c41ef7',
          'order_number': 'ORD-2026-0002',
          'concept': 'Evaluación Inicial Completa',
          'procedure_name': 'Radiografía Panorámica',
          'status': 'PAGADA',
          'amount': 65.0,
          'created_at': '2026-11-11T11:00:00Z',
          'updated_at': '2026-11-11T11:02:48Z',
        },
      ],
      payments: [
        {
          'id': '03cb8580-1789-4b02-a091-9b8576a8f096',
          'order_id': 'c19c1ea3-35a1-4483-9925-b4e6e9c41ef7',
          'order_number': 'ORD-2026-0002',
          'receipt_number': 'REC-2026-00521-63E5',
          'amount': 65.0,
          'payment_method': 'YAPE',
          'status': 'COMPLETED',
          'notes': 'Orden Clínica Inicial — Radiografía Panorámica (ORD-2026-0002)',
          'payment_date': '2026-11-11T11:02:48Z',
        },
      ],
    );

    await tester.pumpWidget(buildTestWidget(state: state));
    await tester.pumpAndSettle();

    // 1. Verificación en Sección 1 (Órdenes Clínicas Pagadas)
    expect(find.text('ÓRDENES CLÍNICAS PAGADAS (1)'), findsOneWidget);
    expect(find.text('Radiografía Panorámica'), findsAtLeastNWidgets(1));
    expect(find.text('Orden #ORD-2026-0002'), findsAtLeastNWidgets(1));
    expect(find.text('ORDEN CLÍNICA INICIAL'), findsOneWidget);
    expect(find.text('PAGADO'), findsOneWidget);
    expect(find.text('S/ 65.00'), findsAtLeastNWidgets(1));
    expect(find.text('Ver comprobante de pago'), findsOneWidget);

    // 2. Verificación en Sección 2 (Historial Completados)
    expect(find.text('HISTORIAL (COMPLETADOS)'), findsOneWidget);
    expect(find.text('Orden #ORD-2026-0002 · REC-2026-00521-63E5'), findsOneWidget);
    expect(find.text('ORDEN CLÍNICA · APROBADO (YAPE)'), findsOneWidget);

    // 3. Abrir comprobante P-083 pulsando en "Recibo"
    final receiptBtn = find.widgetWithText(ElevatedButton, 'Recibo');
    expect(receiptBtn, findsOneWidget);
    await tester.tap(receiptBtn);
    await tester.pumpAndSettle();

    // 4. Verificación dentro del Modal P-083
    expect(find.byType(P083PaymentReceiptModal), findsOneWidget);
    expect(find.text('PAGO AL CONTADO · ORDEN CLÍNICA INICIAL'), findsOneWidget);
    expect(find.text('Orden Clínica'), findsOneWidget);
    expect(find.text('Orden #ORD-2026-0002'), findsAtLeastNWidgets(1));
    expect(find.text('Comprobante de Pago'), findsOneWidget);
    expect(find.text('Volver'), findsOneWidget);
  });

  test('PaymentReceiptPdfService: Genera binario PDF institucional para Orden Clínica', () async {
    final pdfBytes = await PaymentReceiptPdfService.generateReceiptPdf(
      planId: 'ORD-2026-0002',
      budgetId: 'c19c1ea3-35a1-4483-9925-b4e6e9c41ef7',
      version: 1,
      amountPaid: 65.0,
      remainingBalance: 0.0,
      receiptNumber: 'REC-2026-00521-63E5',
      paymentMethodTitle: 'Yape Autopago',
      patientName: 'Paciente Vinculado QA',
      clinicName: 'Clínica Dental Controlada QA',
      isClinicalOrder: true,
      orderNumber: 'ORD-2026-0002',
      concept: 'Orden Clínica Inicial — Radiografía Panorámica (ORD-2026-0002)',
    );

    expect(pdfBytes, isNotNull);
    expect(pdfBytes.length, greaterThan(1000));
    final header = utf8.decode(pdfBytes.sublist(0, 5));
    expect(header, equals('%PDF-'));
  });
}

