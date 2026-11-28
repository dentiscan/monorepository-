import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/finances/presentation/p022_payments_dashboard_screen.dart';
import 'package:frontend/features/finances/presentation/p052_treatment_detail_screen.dart';
import 'package:frontend/features/finances/presentation/p083_payment_receipt_modal.dart';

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
          patientName: 'Prueba Diez QA',
          clinicName: 'Clínica Dental DentiScan QA',
          onBack: onBack ?? () {},
          onRefresh: onRefresh,
        ),
      ),
    );
  }

  testWidgets('P-022: Filtra borradores DRAFT y SUPERSEDED y muestra planes activos válidos', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = PatientDashboardState(
      budgets: [
        // Borradores que NO deben verse
        {
          'id': 'b-draft-8',
          'plan_id': 'plan-001',
          'title': 'Presupuesto Inicial',
          'version': 8,
          'status': 'DRAFT',
          'total_amount': 350.0,
        },
        {
          'id': 'b-draft-7',
          'plan_id': 'plan-001',
          'title': 'Presupuesto Inicial',
          'version': 7,
          'status': 'DRAFT',
          'total_amount': 350.0,
        },
        {
          'id': 'b-superseded-1',
          'plan_id': 'plan-002',
          'title': 'Plan Restaurador',
          'version': 1,
          'status': 'SUPERSEDED',
          'total_amount': 120.0,
        },
        // Versiones publicadas válidas
        {
          'id': 'b-paid-6',
          'plan_id': 'plan-001',
          'title': 'Plan Ortodoncia Inicial',
          'version': 6,
          'status': 'PAID',
          'total_amount': 350.0,
          'items': [
            {'procedure_name': 'Blanqueamiento', 'tooth_number': 46, 'subtotal': 350.0}
          ],
        },
        {
          'id': 'b-approved-2',
          'plan_id': 'plan-002',
          'title': 'Plan Restaurador Vigente',
          'version': 2,
          'status': 'APPROVED',
          'total_amount': 120.0,
          'items': [
            {'procedure_name': 'Resina Compuesta', 'tooth_number': 46, 'subtotal': 120.0}
          ],
        },
      ],
      payments: [],
    );

    await tester.pumpWidget(buildTestWidget(state: state));
    await tester.pumpAndSettle();

    // Verificación de encabezado P-022
    expect(find.text('Planes y pagos'), findsOneWidget);
    expect(find.text('Historial y planes activos'), findsOneWidget);

    // Debe mostrar exactamente 2 planes activos (los 2 publicados), NO los borradores
    expect(find.text('PLANES ACTIVOS (2)'), findsOneWidget);
    expect(find.text('Multi-plan activo'), findsOneWidget);

    // Los títulos publicados deben existir
    expect(find.text('Plan Ortodoncia Inicial'), findsOneWidget);
    expect(find.text('Plan Restaurador Vigente'), findsOneWidget);

    // Los badges técnicos crudos no deben aparecer como texto suelto de estado borrador
    expect(find.text('DRAFT'), findsNothing);
    expect(find.text('SUPERSEDED'), findsNothing);

    // Badges formateados de los dos planes
    expect(find.text('PAGADO'), findsOneWidget);
    expect(find.text('PENDIENTE DE PAGO'), findsOneWidget);
  });

  testWidgets('P-022: Multi-plan soporta distintos planes coexistiendo independientemente', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = PatientDashboardState(
      budgets: [
        {
          'id': 'b-endo-1',
          'plan_id': 'plan-endo-uuid',
          'title': 'Plan Endodoncia y Cirugía',
          'version': 1,
          'status': 'PAID',
          'total_amount': 450.0,
          'items': [
            {'procedure_name': 'Endodoncia Multirradicular', 'tooth_number': 46, 'subtotal': 350.0},
            {'procedure_name': 'Carilla Cerámica', 'tooth_number': 21, 'subtotal': 100.0},
          ],
        },
        {
          'id': 'b-rest-2',
          'plan_id': 'plan-rest-uuid',
          'title': 'Plan Restaurador Estético',
          'version': 2,
          'status': 'APPROVED',
          'total_amount': 120.0,
          'items': [
            {'procedure_name': 'Resina Compuesta', 'tooth_number': 46, 'subtotal': 120.0},
          ],
        },
      ],
      payments: [
        {
          'receipt_number': 'REC-20261108-B834E2',
          'amount': 450.0,
          'payment_method': 'CARD',
          'date': '2026-11-08',
          'plan_id': 'plan-endo-uuid',
          'budget_id': 'b-endo-1',
        }
      ],
    );

    await tester.pumpWidget(buildTestWidget(state: state));
    await tester.pumpAndSettle();

    // Comprobar coexistencia de ambos planes
    expect(find.text('Plan Endodoncia y Cirugía'), findsOneWidget);
    expect(find.text('Plan Restaurador Estético'), findsOneWidget);

    // Plan Endodoncia está PAGADO (saldo 0)
    expect(find.text('S/ 450.00'), findsWidgets);
    expect(find.text('S/ 0.00'), findsWidgets);

    // Plan Restaurador está PENDIENTE (saldo 120)
    expect(find.text('S/ 120.00'), findsWidgets);

    // Historial con comprobante
    expect(find.text('HISTORIAL (COMPLETADOS)'), findsOneWidget);
    expect(find.text('REC-20261108-B834E2'), findsOneWidget);
    expect(find.text('APROBADO (TARJETA)'), findsOneWidget);
    expect(find.text('Recibo'), findsOneWidget);
  });

  testWidgets('P-022 -> P-052: Tocar una tarjeta abre el Detalle de Tratamiento con procedimientos y botones', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = PatientDashboardState(
      budgets: [
        {
          'id': 'b-approved-2',
          'plan_id': 'plan-002',
          'title': 'Plan Restaurador Vigente',
          'version': 2,
          'status': 'APPROVED',
          'total_amount': 120.0,
          'treatment_duration_value': 2,
          'treatment_duration_unit': 'MONTHS',
          'items': [
            {'procedure_name': 'Resina Compuesta Pieza 46', 'tooth_number': 46, 'subtotal': 120.0}
          ],
        },
      ],
      payments: [],
    );

    await tester.pumpWidget(buildTestWidget(state: state));
    await tester.pumpAndSettle();

    // Tocar la tarjeta para abrir P-052
    await tester.tap(find.text('Plan Restaurador Vigente'));
    await tester.pumpAndSettle();

    // Verificar que estamos en P-052 Detalle de tratamiento
    expect(find.text('Detalle de tratamiento'), findsOneWidget);
    expect(find.text('Importes y pagos pendientes'), findsOneWidget);
    expect(find.text('BALANCE FINANCIERO'), findsOneWidget);
    expect(find.text('PROCEDIMIENTOS INCLUIDOS (1)'), findsOneWidget);
    expect(find.text('Resina Compuesta Pieza 46'), findsOneWidget);

    // Como el saldo es 120 > 0, debe aparecer el botón para pagar saldo pendiente
    expect(find.text('Pagar saldo pendiente (S/ 120.00)'), findsOneWidget);
    expect(find.text('Mi Recuperación Dental (P-015)'), findsOneWidget);
    expect(find.text('Volver a Planes y Pagos'), findsOneWidget);

    // Tocar volver a planes y pagos
    await tester.tap(find.text('Volver a Planes y Pagos'));
    await tester.pumpAndSettle();

    // Confirmar que regresó al dashboard P-022
    expect(find.text('Planes y pagos'), findsOneWidget);
  });

  testWidgets('P-022: Tocar botón Recibo abre el modal oficial de comprobante P-083', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final state = PatientDashboardState(
      budgets: [],
      payments: [
        {
          'receipt_number': 'REC-TX-9988',
          'amount': 350.0,
          'payment_method': 'TARJETA VISA',
          'date': '2026-11-08',
          'plan_id': 'plan-001',
          'budget_id': 'b-001',
        }
      ],
    );

    await tester.pumpWidget(buildTestWidget(state: state));
    await tester.pumpAndSettle();

    expect(find.text('REC-TX-9988'), findsOneWidget);
    expect(find.text('Recibo'), findsOneWidget);

    // Tocar el botón Recibo
    await tester.tap(find.text('Recibo'));
    await tester.pumpAndSettle();

    // Debe abrir el modal P-083 Comprobante de Pago
    expect(find.byType(P083PaymentReceiptModal), findsOneWidget);
    expect(find.text('Comprobante de Pago'), findsOneWidget);
    expect(find.text('DentiScan · Documento Digital'), findsOneWidget);
    expect(find.text('REC-TX-9988'), findsWidgets);
  });
}
