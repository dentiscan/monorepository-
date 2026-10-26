import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/finances/data/finance_repository.dart';
import 'package:frontend/features/finances/presentation/o073_payment_registration_modal.dart';
import 'package:frontend/features/finances/presentation/o074_patient_payment_history_screen.dart';
import 'package:frontend/features/finances/presentation/o025_financial_dashboard_screen.dart';

void main() {
  group('HU0058, HU0059 — Payments & Clinic Finances Tests', () {
    setUp(() {
      FinanceRepository.resetMocks();
    });

    test('FinanceRepository unit tests with in-memory test mocks', () async {
      final repo = FinanceRepository(isTest: true);

      // HU0058: Record Payment
      final payment = await repo.recordPayment(
        patientId: 'pat-001',
        patientName: 'Carlos Benítez',
        amount: 150.0,
        paymentMethod: 'YAPE',
        referenceCode: 'YAPE-112233',
        notes: 'Pago de prueba',
      );
      expect(payment.amount, 150.0);
      expect(payment.paymentMethod, 'YAPE');
      expect(payment.receiptNumber, contains('REC-2026-'));

      // Patient Payments History & Filters
      final allPayments = await repo.getPatientPayments('pat-001');
      expect(allPayments.isNotEmpty, true);

      final yapePayments = await repo.getPatientPayments('pat-001', paymentMethod: 'YAPE');
      expect(yapePayments.every((p) => p.paymentMethod == 'YAPE'), true);

      // Receipt details
      final receipt = await repo.getPaymentReceipt(payment.id);
      expect(receipt.receiptNumber, payment.receiptNumber);
      expect(receipt.verificationHash, contains('REC-DS-'));

      // HU0059: Financial Summary & Export
      final summary = await repo.getFinancialSummary(period: 'this_month');
      expect(summary.totalIncome, greaterThanOrEqualTo(150.0));
      expect(summary.methodsBreakdown['YAPE'], greaterThanOrEqualTo(150.0));

      final exportData = await repo.exportFinancialReport(period: 'this_month');
      expect(exportData['format'], 'HTML');
      expect(exportData['html_content'], contains('Reporte Financiero'));
    });

    testWidgets('HU0058 O-073 Modal Registrar Pago validates inputs and records payment', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = FinanceRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => O073PaymentRegistrationModal.show(
                    context,
                    patientId: 'pat-001',
                    patientName: 'Carlos Benítez',
                    repository: repo,
                  ),
                  child: const Text('Abrir Modal Pago'),
                ),
              ),
            ),
          ),
        ),
      );

      // Abrir modal
      await tester.tap(find.text('Abrir Modal Pago'));
      await tester.pumpAndSettle();

      // Verificar cabecera
      expect(find.text('Registrar Pago de Paciente'), findsOneWidget);
      expect(find.text('Paciente: Carlos Benítez'), findsOneWidget);

      // Métodos de pago disponibles
      expect(find.text('Yape'), findsOneWidget);
      expect(find.text('Plin'), findsOneWidget);
      expect(find.text('Tarjeta'), findsOneWidget);
      expect(find.text('Efectivo'), findsOneWidget);

      // Validar monto vacío
      await tester.tap(find.widgetWithText(ElevatedButton, 'Registrar Pago y Emitir Recibo'));
      await tester.pumpAndSettle();
      expect(find.text('El monto es obligatorio'), findsOneWidget);

      // Ingresar datos válidos
      final textFields = find.byType(TextFormField);
      await tester.enterText(textFields.at(0), '180.00'); // Monto
      await tester.enterText(textFields.at(1), 'YAPE-889900'); // Referencia
      await tester.enterText(textFields.at(2), 'Cancelación total de tratamiento'); // Notas

      // Seleccionar Tarjeta
      await tester.tap(find.text('Tarjeta'));
      await tester.pumpAndSettle();

      // Enviar
      await tester.tap(find.widgetWithText(ElevatedButton, 'Registrar Pago y Emitir Recibo'));
      await tester.pumpAndSettle();

      // El modal de pago se cierra y se abre el comprobante O075
      expect(find.text('Registrar Pago de Paciente'), findsNothing);
      expect(find.text('Recibo de Pago'), findsOneWidget);
      expect(find.text('Sello de Autenticidad Digital'), findsOneWidget);
    });

    testWidgets('HU0058 O-074 Historial de Pagos renders summary card, list and receipt details', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = FinanceRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: O074PatientPaymentHistoryScreen(
            patientId: 'pat-001',
            patientName: 'Carlos Benítez',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar header y tarjeta resumen
      expect(find.text('Historial de Pagos'), findsOneWidget);
      expect(find.text('TOTAL ABONADO'), findsOneWidget);
      expect(find.text('2 Pagos'), findsOneWidget); // Carlos tiene 2 pagos en mock

      // Verificar chips de filtro
      expect(find.text('TODOS'), findsOneWidget);
      expect(find.text('YAPE'), findsOneWidget);
      expect(find.text('TARJETA'), findsOneWidget);

      // Verificar transacciones en lista
      expect(find.text('REC-2026-0001'), findsOneWidget);
      expect(find.text('S/. 120.00'), findsOneWidget);
      expect(find.text('REC-2026-0003'), findsOneWidget);
      expect(find.text('S/. 80.00'), findsOneWidget);

      // Tocar en el primer recibo para ver modal O075
      await tester.tap(find.text('REC-2026-0001'));
      await tester.pumpAndSettle();

      expect(find.text('Recibo de Pago'), findsOneWidget);
      expect(find.text('Comprobante Electrónico'), findsOneWidget);
      expect(find.text('REC-DS-A7B8C9D0E1F2'), findsOneWidget);
    });

    testWidgets('HU0059 O-025 Dashboard Financiero renders metrics, breakdown bars and export', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = FinanceRepository(isTest: true);

      await tester.pumpWidget(
        MaterialApp(
          home: O025FinancialDashboardScreen(repository: repo),
        ),
      );
      await tester.pumpAndSettle();

      // Verificar Header
      expect(find.text('Finanzas y Flujo de Caja'), findsOneWidget);

      // Verificar Períodos
      expect(find.text('Hoy'), findsOneWidget);
      expect(find.text('Esta Semana'), findsOneWidget);
      expect(find.text('Este Mes'), findsOneWidget);

      // Verificar Tarjetas de Métricas (HU0059 CA1)
      expect(find.text('INGRESOS TOTALES'), findsOneWidget);
      expect(find.text('POR COBRAR'), findsOneWidget);
      expect(find.text('Transacciones Realizadas'), findsOneWidget);
      expect(find.text('S/. 450.00'), findsOneWidget);
      expect(find.text('S/. 320.00'), findsOneWidget);

      // Verificar Desglose y Tratamientos Más Rentables
      expect(find.text('Ingresos por Medio de Pago'), findsOneWidget);
      expect(find.text('Tratamientos Más Rentables'), findsOneWidget);
      expect(find.text('Curación con Resina Compuesta'), findsOneWidget);

      // Probar Exportar Reporte Contable (HU0059 CA3)
      await tester.tap(find.byIcon(Icons.picture_as_pdf_outlined));
      await tester.pumpAndSettle();

      expect(find.textContaining('Reporte contable emitido'), findsOneWidget);
    });
  });
}
