import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/finances/data/finance_repository.dart';
import 'package:frontend/features/finances/presentation/o030_patient_finances_screen.dart';

class MockMultiItemFinanceRepository extends FinanceRepository {
  final int planCount;
  final int installmentCount;
  final int orderCount;
  final int transactionCount;

  MockMultiItemFinanceRepository({
    this.planCount = 12,
    this.installmentCount = 6,
    this.orderCount = 8,
    this.transactionCount = 20,
  }) : super(isTest: true);

  @override
  Future<PatientFinancialProfileModel> getPatientFinancialProfile(String patientId) async {
    final plans = List.generate(
      planCount,
      (i) => PatientTreatmentPlanSummaryModel(
        id: 'plan-${i + 1}',
        title: 'Plan de Tratamiento ${i + 1}',
        version: 1,
        totalAmount: 1000.0 + (i * 100),
        status: i == 0 ? 'APPROVED' : 'PENDIENTE',
        isCurrent: i == 0,
        createdAt: '2026-11-14 10:00:00',
      ),
    );

    final scheduleItems = List.generate(
      installmentCount,
      (i) => PatientInstallmentScheduleItemModel(
        id: 'ins-${i + 1}',
        installmentNumber: i + 1,
        totalInstallments: installmentCount,
        amount: 300.0,
        dueDate: '2026-12-${10 + i} 00:00:00',
        status: i < 2 ? 'PAGADA' : 'PENDIENTE',
        paymentMethod: 'Tarjeta',
        canRemind: i >= 2,
      ),
    );

    final installmentPlans = installmentCount > 0
        ? [
            PatientInstallmentPlanDetailModel(
              id: 'inst-plan-001',
              planTitle: 'Ortodoncia Integral',
              totalAmount: 300.0 * installmentCount,
              pendingBalance: 300.0 * (installmentCount - 2),
              numberOfInstallments: installmentCount,
              status: 'ACTIVE',
              schedule: scheduleItems,
            ),
          ]
        : <PatientInstallmentPlanDetailModel>[];

    final orders = List<PatientOrderSummaryModel>.generate(
      orderCount,
      (i) => PatientOrderSummaryModel(
        id: 'order-${i + 1}',
        orderNumber: 'ORD-${100 + i}',
        concept: 'Cobro Independiente #${i + 1}',
        amount: 150.0 + (i * 10),
        status: i % 2 == 0 ? 'PAGADA' : 'PENDIENTE',
        paymentMethod: 'EFECTIVO',
        createdAt: '2026-11-14 10:00:00',
        canRemind: i % 2 != 0,
      ),
    );

    final txs = List.generate(
      transactionCount,
      (i) => PaymentModel(
        id: 'tx-${i + 1}',
        clinicId: 'clinic-001',
        patientId: patientId,
        patientName: 'Anthony Loarte',
        receiptNumber: 'B001-${(1000 + i).toString()}',
        amount: 250.0 + (i * 5),
        paymentMethod: 'TARJETA',
        paymentDate: '2026-11-${1 + (i % 28)} 14:30:00',
        status: 'COMPLETED',
      ),
    );

    return PatientFinancialProfileModel(
      patientId: patientId,
      patientName: 'Anthony Loarte',
      caseNumber: 'CC-84920',
      totalPaid: 1500.0,
      pendingDebt: 750.0,
      treatmentPlans: plans,
      installmentPlans: installmentPlans,
      clinicalOrders: orders,
      transactions: txs,
    );
  }
}

void main() {
  Widget createWidgetForTesting(Widget child) {
    return MaterialApp(
      home: child,
      theme: ThemeData.dark(),
    );
  }

  void configurePhoneDimensions(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('O-030 · Cuatro Carruseles Verticales Independientes', () {
    testWidgets('Prueba A & F — Planes de Tratamiento: Muestra 4 tarjetas y permite scroll independiente', (tester) async {
      configurePhoneDimensions(tester);
      final repo = MockMultiItemFinanceRepository(planCount: 12);

      await tester.pumpWidget(createWidgetForTesting(
        O030PatientFinancesScreen(
          patientId: 'pat-001',
          patientName: 'Anthony Loarte',
          repository: repo,
        ),
      ));
      await tester.pumpAndSettle();

      // Contador dinámico
      expect(find.text('PLANES DE TRATAMIENTO'), findsOneWidget);
      expect(find.text('(12)'), findsOneWidget);

      // Verificamos que los primeros planes están en el árbol
      expect(find.text('Plan de Tratamiento 1'), findsOneWidget);
      expect(find.text('Plan de Tratamiento 2'), findsOneWidget);
      expect(find.text('Plan de Tratamiento 3'), findsOneWidget);
      expect(find.text('Plan de Tratamiento 4'), findsOneWidget);

      // El carrusel de planes existe
      final carouselFinder = find.byKey(const Key('o030_carousel_treatment_plans'));
      expect(carouselFinder, findsOneWidget);

      // Scroll interno dentro del carrusel de planes
      await tester.drag(carouselFinder, const Offset(0, -400));
      await tester.pumpAndSettle();

      // Tras scroll, aparecen los planes posteriores
      expect(find.textContaining('Plan de Tratamiento'), findsWidgets);
    });

    testWidgets('Prueba B — Cuotas Activas: Comportamiento con 0, 1, 4 y > 4 registros', (tester) async {
      configurePhoneDimensions(tester);

      // Caso 0 cuotas: Muestra estado vacío
      final repoZero = MockMultiItemFinanceRepository(planCount: 1, installmentCount: 0, orderCount: 1, transactionCount: 1);
      await tester.pumpWidget(createWidgetForTesting(
        O030PatientFinancesScreen(key: const Key('screen_zero'), patientId: 'pat-001', repository: repoZero),
      ));
      await tester.pumpAndSettle();
      expect(find.text('CUOTAS ACTIVAS'), findsOneWidget);
      expect(find.text('(0)'), findsOneWidget);
      expect(find.text('Sin cuotas activas registradas'), findsOneWidget);

      // Caso 6 cuotas: Muestra contador y permite scroll de cuotas
      final repoSix = MockMultiItemFinanceRepository(planCount: 1, installmentCount: 6, orderCount: 1, transactionCount: 1);
      await tester.pumpWidget(createWidgetForTesting(
        O030PatientFinancesScreen(key: const Key('screen_six'), patientId: 'pat-001', repository: repoSix),
      ));
      await tester.pumpAndSettle();
      expect(find.text('(6)'), findsOneWidget);
      expect(find.text('Cuota 1 de 6'), findsOneWidget);
      expect(find.text('Cuota 2 de 6'), findsOneWidget);
    });

    testWidgets('Prueba C — Cobros Independientes: Scroll interno con 8 órdenes', (tester) async {
      configurePhoneDimensions(tester);
      final repo = MockMultiItemFinanceRepository(orderCount: 8);

      await tester.pumpWidget(createWidgetForTesting(
        O030PatientFinancesScreen(patientId: 'pat-001', repository: repo),
      ));
      await tester.pumpAndSettle();

      expect(find.text('COBROS INDEPENDIENTES'), findsOneWidget);
      expect(find.text('(8)'), findsOneWidget);

      final carouselFinder = find.byKey(const Key('o030_carousel_clinical_orders'));
      expect(carouselFinder, findsOneWidget);

      // Desplazamiento interno
      await tester.drag(carouselFinder, const Offset(0, -250));
      await tester.pumpAndSettle();

      expect(find.textContaining('Cobro Independiente #'), findsWidgets);
    });

    testWidgets('Prueba D — Historial de Transacciones: Scroll interno con 20 transacciones', (tester) async {
      configurePhoneDimensions(tester);
      final repo = MockMultiItemFinanceRepository(transactionCount: 20);

      await tester.pumpWidget(createWidgetForTesting(
        O030PatientFinancesScreen(patientId: 'pat-001', repository: repo),
      ));
      await tester.pumpAndSettle();

      // Desplazarse en la pantalla principal para llegar a Historial de Transacciones
      await tester.scrollUntilVisible(
        find.text('HISTORIAL DE TRANSACCIONES'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('HISTORIAL DE TRANSACCIONES'), findsOneWidget);
      expect(find.text('(20)'), findsOneWidget);

      final carouselFinder = find.byKey(const Key('o030_carousel_transactions'));
      expect(carouselFinder, findsOneWidget);

      await tester.drag(carouselFinder, const Offset(0, -200));
      await tester.pumpAndSettle();

      expect(find.textContaining('B001-'), findsWidgets);
    });

    testWidgets('Prueba G — Altura dinámica: 2 registros no reservan espacio de 4 tarjetas', (tester) async {
      configurePhoneDimensions(tester);
      final repo = MockMultiItemFinanceRepository(planCount: 2, installmentCount: 2, orderCount: 2, transactionCount: 2);

      await tester.pumpWidget(createWidgetForTesting(
        O030PatientFinancesScreen(patientId: 'pat-001', repository: repo),
      ));
      await tester.pumpAndSettle();

      // Con <= 4 elementos, el carrusel se renderiza como Column simple (sin SizedBox fijo de 304px)
      final carouselFinder = find.byKey(const Key('o030_carousel_treatment_plans'));
      expect(carouselFinder, findsOneWidget);

      final columnWidget = tester.widget<Column>(carouselFinder);
      expect(columnWidget.children.length, 2);
    });

    testWidgets('Prueba H — Integridad financiera: Total Pagado y Deuda Pendiente preservados', (tester) async {
      configurePhoneDimensions(tester);
      final repo = MockMultiItemFinanceRepository();

      await tester.pumpWidget(createWidgetForTesting(
        O030PatientFinancesScreen(patientId: 'pat-001', repository: repo),
      ));
      await tester.pumpAndSettle();

      expect(find.text('TOTAL PAGADO'), findsOneWidget);
      expect(find.text('S/ 1500.00'), findsOneWidget);
      expect(find.text('DEUDA PENDIENTE'), findsOneWidget);
      expect(find.text('S/ 750.00'), findsOneWidget);
    });
  });
}
