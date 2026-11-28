import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/finances/data/finance_repository.dart';
import 'package:frontend/features/finances/presentation/o044_payment_history_screen.dart';
import 'package:frontend/features/finances/presentation/o030_patient_finances_screen.dart';
import 'package:frontend/features/finances/presentation/widgets/o045_payment_filters_modal.dart';

void main() {
  setUp(() {
    FinanceRepository.resetMocks();
  });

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

  group('Figma O-044 · Historial de Pagos Tests', () {
    testWidgets('Renders header, search bar, metric cards and operations', (tester) async {
      configurePhoneDimensions(tester);
      final repo = FinanceRepository(isTest: true);

      await tester.pumpWidget(createWidgetForTesting(
        O044PaymentHistoryScreen(repository: repo),
      ));
      await tester.pumpAndSettle();

      // Header y título
      expect(find.text('Historial de Pagos'), findsOneWidget);
      expect(find.byIcon(Icons.bar_chart), findsOneWidget);
      expect(find.byIcon(Icons.tune), findsOneWidget);

      // Barra de búsqueda
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Buscar por paciente, concepto o TRX...'), findsOneWidget);

      // Métricas INGRESOS HOY y POR COBRAR
      expect(find.text('INGRESOS HOY'), findsOneWidget);
      expect(find.text('POR COBRAR'), findsOneWidget);
      expect(find.text('TRANSACCIONES RECIENTES'), findsOneWidget);

      // Paciente canónico de Figma: Anthony Loarte
      expect(find.text('Anthony Loarte'), findsNWidgets(2)); // Plan + Orden
      expect(find.text('Tratamiento de Ortodoncia Invisible'), findsOneWidget);
      expect(find.text('Radiografía Panorámica Digital'), findsOneWidget);

      // Badges
      expect(find.text('EN PROCESO 2/3'), findsOneWidget);
      expect(find.text('SOLICITADO'), findsOneWidget);
      expect(find.text('PAGADO'), findsOneWidget);
      expect(find.text('CANCELADO'), findsOneWidget);
    });

    testWidgets('Live search filters operations and recalculates metrics', (tester) async {
      configurePhoneDimensions(tester);
      final repo = FinanceRepository(isTest: true);

      await tester.pumpWidget(createWidgetForTesting(
        O044PaymentHistoryScreen(repository: repo),
      ));
      await tester.pumpAndSettle();

      // Escribir en la barra de búsqueda
      await tester.enterText(find.byType(TextField), 'Carlos Benítez');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      // Debe mostrar solo la operación de Carlos Benítez
      expect(find.text('Curación con Resina Compuesta'), findsOneWidget);
      expect(find.text('Tratamiento de Ortodoncia Invisible'), findsNothing);

      // Banner de paciente filtrado
      expect(find.textContaining('Mostrando finanzas de: Carlos Benítez'), findsOneWidget);
    });

    testWidgets('Modal O-045 opens and allows resetting and applying filters', (tester) async {
      configurePhoneDimensions(tester);
      final repo = FinanceRepository(isTest: true);

      await tester.pumpWidget(createWidgetForTesting(
        O044PaymentHistoryScreen(repository: repo),
      ));
      await tester.pumpAndSettle();

      // Abrir modal de filtros
      await tester.tap(find.byIcon(Icons.tune));
      await tester.pumpAndSettle();

      // Verificar modal O-045
      expect(find.text('Filtros de Pagos'), findsOneWidget);
      expect(find.text('Rango de Fechas'), findsOneWidget);
      expect(find.text('Estado de Pago'), findsOneWidget);
      expect(find.text('Método de Pago'), findsOneWidget);
      expect(find.text('Aplicar Filtros'), findsOneWidget);

      // Seleccionar filtro 'Pagado'
      await tester.tap(find.text('Pagado'));
      await tester.pumpAndSettle();

      // Aplicar filtros
      await tester.tap(find.text('Aplicar Filtros'));
      await tester.pumpAndSettle();

      // Solo operaciones con estado PAGADO
      expect(find.text('PAGADO'), findsWidgets);
      expect(find.text('EN PROCESO 2/3'), findsNothing);
    });

    testWidgets('Cancel and restore dialogs work safely', (tester) async {
      configurePhoneDimensions(tester);
      final repo = FinanceRepository(isTest: true);

      await tester.pumpWidget(createWidgetForTesting(
        O044PaymentHistoryScreen(repository: repo),
      ));
      await tester.pumpAndSettle();

      // Buscar botón cancelar
      expect(find.text('Cancelar'), findsWidgets);
      await tester.tap(find.text('Cancelar').first);
      await tester.pumpAndSettle();

      // Diálogo de confirmación
      expect(find.text('¿Cancelar operación?'), findsOneWidget);
      expect(find.text('Confirmar Cancelación'), findsOneWidget);

      // Confirmar cancelación
      await tester.tap(find.text('Confirmar Cancelación'));
      await tester.pumpAndSettle();

      expect(find.text('Operación cancelada exitosamente.'), findsOneWidget);
    });
  });

  group('Figma O-030 · Finanzas del Paciente Tests', () {
    testWidgets('Renders patient profile, summary cards, treatment plans, installments and reminder button', (tester) async {
      configurePhoneDimensions(tester);
      final repo = FinanceRepository(isTest: true);

      await tester.pumpWidget(createWidgetForTesting(
        O030PatientFinancesScreen(
          patientId: 'pat-anthony-001',
          patientName: 'Anthony Loarte',
          repository: repo,
        ),
      ));
      await tester.pumpAndSettle();

      // Header
      expect(find.text('Anthony Loarte'), findsOneWidget);
      expect(find.text('Caso Clínico #CC-84920'), findsOneWidget);
      expect(find.byIcon(Icons.chat_bubble_outline), findsOneWidget);

      // Tarjetas Métricas
      expect(find.text('TOTAL PAGADO'), findsOneWidget);
      expect(find.text('S/ 800.00'), findsOneWidget);
      expect(find.text('DEUDA PENDIENTE'), findsOneWidget);
      expect(find.text('S/ 445.00'), findsOneWidget);

      // Planes de Tratamiento
      expect(find.text('PLANES DE TRATAMIENTO'), findsOneWidget);
      expect(find.text('Plan de Ortodoncia Invisible'), findsWidgets);
      expect(find.text('Vigente'), findsOneWidget);

      // Cuotas Activas
      expect(find.text('CUOTAS ACTIVAS'), findsOneWidget);
      expect(find.text('Cuota 1 de 3'), findsOneWidget);
      expect(find.text('Cuota 2 de 3'), findsOneWidget);
      expect(find.text('Cuota 3 de 3'), findsOneWidget);

      // Botón Recordar Pago en cuotas pendientes y órdenes
      expect(find.text('Recordar pago'), findsWidgets);

      // Tocar Recordar Pago
      await tester.tap(find.text('Recordar pago').first);
      await tester.pumpAndSettle();

      expect(find.textContaining('Recordatorio enviado a Anthony Loarte vía chat clínico'), findsOneWidget);
    });
  });
}
