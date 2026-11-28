import 'dart:convert';
import 'dart:io';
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

  group('DentiScan — P-083 Comprobante de Pago: Descarga PDF Real e Identificación de Planes', () {
    test('1. PaymentReceiptPdfService genera PDF binario válido (%PDF-) con leyenda de simulación académica y datos exactos', () async {
      final pdfBytes = await PaymentReceiptPdfService.generateReceiptPdf(
        planId: 'b834e219-c012-4a56-8219-482910fedcba',
        budgetId: 'b834e219-c012-4a56-8219-482910fedcba',
        version: 1,
        amountPaid: 450.0,
        remainingBalance: 0.0,
        totalInstallments: 1,
        paidInstallmentNumber: 1,
        receiptNumber: 'REC-20261108-B834E2',
        paymentMethodTitle: 'Tarjeta Visa terminada en 4242',
        patientName: 'prueba10 prueba10',
        clinicName: 'Clínica Dental DentiScan QA',
        clinicAddress: 'Jr. San Martín 450, Huánuco',
        paymentDate: '07/11/2026 00:44',
        items: [
          {
            'procedure_name': 'Endodoncia Multirradicular',
            'tooth_number': 46,
            'quantity': 1,
            'unit_price': 350.0,
            'subtotal': 350.0,
          },
          {
            'procedure_name': 'Carilla Cerámica',
            'tooth_number': 21,
            'quantity': 1,
            'unit_price': 100.0,
            'subtotal': 100.0,
          },
        ],
      );

      // Verificación de firma binaria PDF estándar (%PDF-)
      expect(pdfBytes.length, greaterThan(100));
      expect(pdfBytes[0], 0x25); // %
      expect(pdfBytes[1], 0x50); // P
      expect(pdfBytes[2], 0x44); // D
      expect(pdfBytes[3], 0x46); // F
      expect(pdfBytes[4], 0x2D); // -

      // Guardado local y comprobación de integridad en disco
      final savedFile = await PaymentReceiptPdfService.savePdfLocally(
        bytes: pdfBytes,
        receiptNumber: 'REC-20261108-B834E2',
      );

      expect(savedFile.existsSync(), isTrue);
      expect(savedFile.lengthSync(), equals(pdfBytes.length));

      // Verificación de metadatos institucionales incrustados en el encabezado PDF
      final rawPdfContent = latin1.decode(pdfBytes, allowInvalid: true);
      expect(rawPdfContent, contains('Comprobante de Pago DentiScan'));
      expect(rawPdfContent, contains('REC-20261108-B834E2'));
      expect(rawPdfContent, contains('Clínica Dental DentiScan QA'));
      expect(rawPdfContent, contains('DentiScan Sistema Odontológico Asistido por IA'));
      expect(rawPdfContent, contains('Comprobante Digital de Operación Aprobada'));
    });

    testWidgets('2. Modal P-083 contiene botón [Descargar PDF] junto a [X], tooltip, acciones y cierre funcional', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => P083PaymentReceiptModal.show(
                  context,
                  planId: 'b834e219-c012-4a56-8219-482910fedcba',
                  budgetId: 'b834e219-c012-4a56-8219-482910fedcba',
                  version: 1,
                  amountPaid: 450.0,
                  remainingBalance: 0.0,
                  receiptNumber: 'REC-20261108-B834E2',
                  paymentMethodTitle: 'Tarjeta Visa terminada en 4242',
                  patientName: 'prueba10 prueba10',
                ),
                child: const Text('Abrir Modal'),
              ),
            ),
          ),
        ),
      );

      // Abrir el modal P-083
      await tester.tap(find.text('Abrir Modal'));
      await tester.pumpAndSettle();

      // Verificar que el modal está abierto
      expect(find.byType(P083PaymentReceiptModal), findsOneWidget);
      expect(find.text('Comprobante de Pago'), findsOneWidget);

      // 1. Verificar botón de descarga PDF y botón X
      final downloadBtn = find.byKey(const Key('p083_download_pdf_btn'));
      final closeBtn = find.byKey(const Key('p083_close_receipt_modal_btn'));
      expect(downloadBtn, findsOneWidget);
      expect(closeBtn, findsOneWidget);

      // Verificar tooltip descriptivo
      final downloadIconWidget = tester.widget<IconButton>(downloadBtn);
      expect(downloadIconWidget.tooltip, equals('Descargar comprobante PDF'));

      final closeIconWidget = tester.widget<IconButton>(closeBtn);
      expect(closeIconWidget.tooltip, equals('Cerrar'));

      // 2. Verificar datos de la transacción en el modal
      expect(find.text('TOTAL ABONADO'), findsOneWidget);
      expect(find.text('S/ 450.00'), findsOneWidget);
      expect(find.text('PAGO AL CONTADO'), findsOneWidget);
      expect(find.text('Plan #B834E219 · Versión 1'), findsOneWidget);
      expect(find.text('REC-20261108-B834E2'), findsOneWidget);
      expect(find.text('Tarjeta Visa terminada en 4242'), findsOneWidget);

      // 3. Verificar botones de pie de página: «Volver al plan» y «Ver pagos»
      expect(find.byKey(const Key('p083_back_to_plan_btn')), findsOneWidget);
      expect(find.byKey(const Key('p083_view_payments_btn')), findsOneWidget);

      // 4. Probar pulsación del botón [Descargar PDF] y confirmación SnackBar
      await tester.tap(downloadBtn);
      await tester.pumpAndSettle();

      expect(find.textContaining('Comprobante descargado: DentiScan_Comprobante_REC-20261108-B834E2.pdf'), findsOneWidget);
      expect(find.text('Abrir'), findsOneWidget);

      // 5. Probar que el botón X cierra el modal
      await tester.tap(closeBtn);
      await tester.pumpAndSettle();

      expect(find.byType(P083PaymentReceiptModal), findsNothing);
    });

    testWidgets('3. P-022 Dashboard de Pagos vincula correctamente el plan y versión real en el comprobante (sin #PLAN-HIS)', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final state = PatientDashboardState(
        budgets: [
          {
            'id': 'b834e219-c012-4a56-8219-482910fedcba',
            'plan_id': 'b834e219-c012-4a56-8219-482910fedcba',
            'title': 'Plan Endodoncia y Cirugía',
            'version': 1,
            'status': 'PAID',
            'total_amount': 450.0,
            'items': [
              {'procedure_name': 'Endodoncia Multirradicular', 'tooth_number': 46, 'unit_price': 350.0, 'quantity': 1, 'subtotal': 350.0},
              {'procedure_name': 'Carilla Cerámica', 'tooth_number': 21, 'unit_price': 100.0, 'quantity': 1, 'subtotal': 100.0},
            ],
          },
          {
            'id': 'a8cee7ea-8861-44e4-b848-dd4d45da62bd',
            'plan_id': '342cd8ba-3119-4fc3-8068-7d6edbdabc07',
            'title': 'Plan Ortodoncia Avanzada',
            'version': 6,
            'status': 'APPROVED',
            'total_amount': 350.0,
            'items': [
              {'procedure_name': 'Ortodoncia Invisible', 'tooth_number': null, 'unit_price': 350.0, 'quantity': 1, 'subtotal': 350.0},
            ],
          },
        ],
        payments: [
          {
            'id': 'pay-tx-01',
            'receipt_number': 'REC-20261108-B834E2',
            'amount': 450.0,
            'currency': 'PEN',
            'payment_method': 'TARJETA DE CRÉDITO',
            'status': 'PAGADO',
            'budget_id': 'b834e219-c012-4a56-8219-482910fedcba',
            'date': '2026-11-07T00:44:17Z',
          },
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: P022PaymentsDashboardScreen(
              dashboardState: state,
              patientId: 'patient-test-uuid',
              patientName: 'prueba10 prueba10',
              clinicName: 'Clínica Dental DentiScan QA',
              onBack: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar que el historial muestra el pago
      expect(find.text('REC-20261108-B834E2'), findsOneWidget);
      expect(find.text('S/ 450.00'), findsWidgets);

      // Pulsar el botón «Recibo»
      await tester.tap(find.text('Recibo'));
      await tester.pumpAndSettle();

      // Verificar que se abre P-083 con el plan real #B834E219 · Versión 1 (NO PLAN-HIS)
      expect(find.byType(P083PaymentReceiptModal), findsOneWidget);
      expect(find.text('Plan #B834E219 · Versión 1'), findsOneWidget);
      expect(find.text('Plan #PLAN-HIS · Versión 1'), findsNothing);

      // Verificar botón de descarga PDF presente
      expect(find.byKey(const Key('p083_download_pdf_btn')), findsOneWidget);
    });
  });
}
