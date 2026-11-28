import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import '../data/patient_payment_repository.dart';
import 'p052_treatment_detail_screen.dart';
import 'p083_payment_receipt_modal.dart';

/// Pantalla Oficial P-022 · Planes y pagos (Figma Node 1984:24249)
/// Dashboard principal financiero del paciente organizado en:
/// 1. PLANES ACTIVOS (Múltiples planes independientes, métricas reales, sin borradores DRAFT).
/// 2. HISTORIAL DE PAGOS COMPLETADOS (Transacciones aprobadas con botón «Recibo» que abre P-083).
class P022PaymentsDashboardScreen extends StatefulWidget {
  final PatientDashboardState dashboardState;
  final String patientId;
  final String patientName;
  final String clinicName;
  final VoidCallback onBack;
  final Future<void> Function()? onRefresh;
  final PatientPaymentRepository? paymentRepository;

  const P022PaymentsDashboardScreen({
    super.key,
    required this.dashboardState,
    required this.patientId,
    this.patientName = 'Paciente',
    this.clinicName = 'Clínica Dental DentiScan',
    required this.onBack,
    this.onRefresh,
    this.paymentRepository,
  });

  @override
  State<P022PaymentsDashboardScreen> createState() => _P022PaymentsDashboardScreenState();
}

class _P022PaymentsDashboardScreenState extends State<P022PaymentsDashboardScreen> {
  late PatientPaymentRepository _repo;
  List<PatientInstallmentPlan> _installmentPlans = [];

  @override
  void initState() {
    super.initState();
    _repo = widget.paymentRepository ?? PatientPaymentRepository();
    _loadInstallmentPlans();
  }

  Future<void> _loadInstallmentPlans() async {
    try {
      final plans = await _repo.getInstallmentPlans();
      if (mounted) {
        setState(() {
          _installmentPlans = plans;
        });
      }
    } catch (_) {}
  }

  /// Filtra y agrupa los presupuestos por serie clínica (plan_id)
  /// Regla de negocio:
  /// 1. Excluir borradores de trabajo DRAFT y versiones obsoletas SUPERSEDED.
  /// 2. Coexistencia de múltiples planes: agrupar por `plan_id`.
  /// 3. Seleccionar la versión válida más reciente de cada plan.
  List<Map<String, dynamic>> _getActiveClinicalPlans() {
    final rawBudgets = widget.dashboardState.budgets;
    final Map<String, Map<String, dynamic>> plansBySeries = {};

    for (final b in rawBudgets) {
      final status = (b['status'] as String? ?? 'DRAFT').toUpperCase();
      // Omitir borradores DRAFT y SUPERSEDED
      if (status == 'DRAFT' || status == 'SUPERSEDED') {
        continue;
      }

      final planId = b['plan_id']?.toString() ?? b['id']?.toString() ?? '';
      if (planId.isEmpty) continue;

      final version = (b['version'] as num?)?.toInt() ?? 1;

      if (!plansBySeries.containsKey(planId)) {
        plansBySeries[planId] = b;
      } else {
        final existingVersion = (plansBySeries[planId]!['version'] as num?)?.toInt() ?? 1;
        if (version > existingVersion) {
          plansBySeries[planId] = b;
        }
      }
    }

    return plansBySeries.values.toList();
  }

  PatientInstallmentPlan? _findInstallmentPlanForBudget(String budgetId, String planId) {
    // 1. Coincidencia directa por budgetId o id del plan
    for (final p in _installmentPlans) {
      if (p.budgetId == budgetId || p.id == planId) return p;
    }
    // 2. Coincidencia por serie clínica compartida (plan_id en el árbol de presupuestos)
    for (final p in _installmentPlans) {
      for (final b in widget.dashboardState.budgets) {
        if (b['id']?.toString() == p.budgetId) {
          final bPlanId = b['plan_id']?.toString() ?? b['id']?.toString();
          if (bPlanId == planId) return p;
        }
      }
    }
    return null;
  }

  void _openTreatmentDetail(Map<String, dynamic> budget) {
    final budgetId = budget['id']?.toString() ?? '';
    final planId = budget['plan_id']?.toString() ?? budgetId;
    final instPlan = _findInstallmentPlanForBudget(budgetId, planId);

    final totalAmount = (budget['total_amount'] as num?)?.toDouble() ?? 0.0;
    final status = (budget['status'] as String? ?? 'APPROVED').toUpperCase();

    double paidAmount = 0.0;
    double remainingBalance = totalAmount;
    String financialStatus = 'PENDIENTE DE PAGO';
    String clinicalStatus = 'PENDIENTE DE INICIO';

    if (status == 'PAID') {
      paidAmount = totalAmount;
      remainingBalance = 0.0;
      financialStatus = 'PAGADO';
      clinicalStatus = 'EN TRATAMIENTO';
    } else if (instPlan != null) {
      final insts = instPlan.installments;
      final paidInsts = insts.where((i) => i.status == 'PAID' || i.paidAmount > 0).toList();
      paidAmount = paidInsts.fold<double>(0.0, (acc, i) => acc + (i.paidAmount > 0 ? i.paidAmount : i.amount));
      remainingBalance = instPlan.pendingBalance;

      if (remainingBalance <= 0 || instPlan.status == 'COMPLETED') {
        financialStatus = 'PAGADO';
        clinicalStatus = 'EN TRATAMIENTO';
      } else if (paidInsts.isNotEmpty) {
        financialStatus = 'CUOTAS ACTIVAS';
        clinicalStatus = 'EN TRATAMIENTO';
      } else {
        financialStatus = 'PENDIENTE DE PAGO';
        clinicalStatus = 'PENDIENTE DE INICIO';
      }
    } else if (status == 'APPROVED') {
      clinicalStatus = 'PENDIENTE DE INICIO';
      financialStatus = 'PENDIENTE DE PAGO';
    }

    final rawItems = budget['items'] as List<dynamic>? ?? [];
    final items = rawItems.map((e) => Map<String, dynamic>.from(e as Map)).toList();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => P052TreatmentDetailScreen(
          budget: budget,
          patientId: widget.patientId,
          patientName: widget.patientName,
          clinicName: widget.clinicName,
          totalAmount: totalAmount,
          paidAmount: paidAmount,
          remainingBalance: remainingBalance,
          clinicalStatus: clinicalStatus,
          financialStatus: financialStatus,
          items: items,
          installmentPlan: instPlan,
          onPaymentSuccess: () {
            widget.onRefresh?.call();
            _loadInstallmentPlans();
          },
        ),
      ),
    );
  }

  void _showReceiptForPayment(Map<String, dynamic> payment) {
    final receiptNumber = payment['receipt_number']?.toString() ?? 'RECIBO';
    final amount = (payment['amount'] as num?)?.toDouble() ?? 0.0;
    final method = payment['payment_method']?.toString() ?? 'Tarjeta de Crédito';
    final date = payment['date']?.toString() ??
        payment['payment_date']?.toString() ??
        payment['created_at']?.toString() ??
        DateTime.now().toIso8601String().substring(0, 10);
    final rawBudgetId = payment['budget_id']?.toString() ?? '';
    final rawPlanId = payment['plan_id']?.toString() ?? '';
    final rawOrderId = payment['order_id']?.toString() ?? '';
    final notes = payment['notes']?.toString() ?? '';
    final isClinicalOrder = rawOrderId.isNotEmpty || notes.contains('Orden Clínica') || payment['order_number'] != null;

    if (isClinicalOrder) {
      String orderNumber = payment['order_number']?.toString() ?? '';
      if (orderNumber.isEmpty) {
        final match = RegExp(r'ORD-\d{4}-\d{4}').firstMatch(notes);
        orderNumber = match != null ? match.group(0)! : 'ORD-2026-0002';
      }

      final transactionId = payment['transaction_id']?.toString() ?? payment['id']?.toString();
      final concept = notes.contains('Radiografía Panorámica') || payment['concept']?.toString().contains('Radiografía') == true
          ? 'Orden Clínica Inicial — Radiografía Panorámica ($orderNumber)'
          : (payment['concept']?.toString() ?? 'Orden Clínica Inicial — Radiografía Panorámica ($orderNumber)');

      P083PaymentReceiptModal.show(
        context,
        planId: orderNumber,
        budgetId: rawOrderId.isNotEmpty ? rawOrderId : orderNumber,
        version: 1,
        amountPaid: amount,
        remainingBalance: 0.0,
        totalInstallments: 1,
        paidInstallmentNumber: 1,
        receiptNumber: receiptNumber,
        paymentMethodTitle: method,
        patientName: widget.patientName,
        clinicName: widget.clinicName,
        transactionId: transactionId,
        paymentDate: date,
        items: const [],
        isClinicalOrder: true,
        orderNumber: orderNumber,
        concept: concept,
      );
      return;
    }

    // 1. Buscar en dashboardState.budgets por budget_id o plan_id
    Map<String, dynamic>? matchingBudget;
    for (final b in widget.dashboardState.budgets) {
      final bId = b['id']?.toString() ?? '';
      final bPlanId = b['plan_id']?.toString() ?? '';
      if ((rawBudgetId.isNotEmpty && bId == rawBudgetId) ||
          (rawPlanId.isNotEmpty && (bPlanId == rawPlanId || bId == rawPlanId))) {
        matchingBudget = b;
        break;
      }
    }

    // 2. Si no hubo coincidencia directa pero hay planes en cuotas cargados
    if (matchingBudget == null && _installmentPlans.isNotEmpty) {
      for (final ip in _installmentPlans) {
        final ipBudgetId = ip.budgetId;
        if (rawBudgetId.isNotEmpty && ipBudgetId == rawBudgetId) {
          matchingBudget = widget.dashboardState.budgets.cast<Map<String, dynamic>?>().firstWhere(
            (b) => b?['id']?.toString() == ipBudgetId,
            orElse: () => null,
          );
          break;
        }
      }
    }

    // 3. Fallback inteligente: si aún no se asocia pero hay presupuesto pagado en el dashboard
    if (matchingBudget == null && widget.dashboardState.budgets.isNotEmpty) {
      final paidOrActiveBudgets = widget.dashboardState.budgets.where((b) {
        final st = (b['status'] as String? ?? '').toUpperCase();
        return st == 'PAID' || st == 'APPROVED';
      }).toList();
      if (paidOrActiveBudgets.length == 1) {
        matchingBudget = paidOrActiveBudgets.first;
      }
    }

    final budgetId = matchingBudget?['id']?.toString() ?? rawBudgetId;
    final planId = matchingBudget?['plan_id']?.toString() ??
        (rawPlanId.isNotEmpty ? rawPlanId : (budgetId.isNotEmpty ? budgetId : 'PLAN-HISTORIAL'));
    final version = (matchingBudget?['version'] as num?)?.toInt() ??
        (payment['version'] as num?)?.toInt() ?? 1;
    final items = (matchingBudget?['items'] as List<dynamic>? ?? payment['items'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final treatmentDurationValue = matchingBudget?['treatment_duration_value'] as int?;
    final treatmentDurationUnit = matchingBudget?['treatment_duration_unit'] as String?;
    final totalInstallments = (payment['total_installments'] as num?)?.toInt() ?? 1;
    final paidInstallmentNumber = (payment['installment_number'] as num?)?.toInt() ?? 1;
    final transactionId = payment['transaction_id']?.toString() ?? payment['id']?.toString();

    P083PaymentReceiptModal.show(
      context,
      planId: planId,
      budgetId: budgetId.isNotEmpty ? budgetId : planId,
      version: version,
      amountPaid: amount,
      remainingBalance: 0.0,
      totalInstallments: totalInstallments,
      paidInstallmentNumber: paidInstallmentNumber,
      receiptNumber: receiptNumber,
      paymentMethodTitle: method,
      patientName: widget.patientName,
      clinicName: widget.clinicName,
      transactionId: transactionId,
      paymentDate: date,
      items: items,
      treatmentDurationValue: treatmentDurationValue,
      treatmentDurationUnit: treatmentDurationUnit,
    );
  }

  Color _getFinancialBadgeColor(String status) {
    switch (status.toUpperCase()) {
      case 'PAGADO':
      case 'PAID':
        return AppColors.patientSuccess;
      case 'CUOTAS ACTIVAS':
      case 'ACTIVE_INSTALLMENTS':
        return AppColors.patientBluePrimary;
      default:
        return AppColors.patientWarning;
    }
  }

  Color _getClinicalBadgeColor(String status) {
    switch (status.toUpperCase()) {
      case 'EN TRATAMIENTO':
        return AppColors.patientBluePrimary;
      case 'FINALIZADO':
        return AppColors.patientSuccess;
      default:
        return AppColors.patientWarning;
    }
  }

  List<Map<String, dynamic>> _getPaidClinicalOrders() {
    final List<Map<String, dynamic>> paidOrders = [];
    final seenOrderIds = <String>{};

    // 1. De las órdenes clínicas del paciente con estado PAGADA
    for (final order in widget.dashboardState.clinicalOrders) {
      final status = (order['status'] as String? ?? '').toUpperCase();
      final id = order['id']?.toString() ?? '';
      if (status == 'PAGADA' || status == 'PAID' || status == 'COMPLETED') {
        if (id.isNotEmpty) seenOrderIds.add(id);
        // Buscar pago correspondiente si existe
        final matchingPayment = widget.dashboardState.payments.cast<Map<String, dynamic>?>().firstWhere(
          (p) => p?['order_id']?.toString() == id,
          orElse: () => null,
        );
        paidOrders.add({
          'id': id,
          'order_number': order['order_number']?.toString() ?? 'ORD-2026-0002',
          'concept': order['concept']?.toString() ?? 'Radiografía Panorámica',
          'procedure_name': 'Radiografía Panorámica',
          'amount': (order['amount'] as num?)?.toDouble() ?? (matchingPayment?['amount'] as num?)?.toDouble() ?? 65.0,
          'status': 'PAGADO',
          'date': matchingPayment?['payment_date']?.toString() ??
              matchingPayment?['created_at']?.toString() ??
              order['updated_at']?.toString() ??
              order['created_at']?.toString() ??
              DateTime.now().toIso8601String().substring(0, 10),
          'payment_method': matchingPayment?['payment_method']?.toString() ?? 'Tarjeta de Crédito',
          'receipt_number': matchingPayment?['receipt_number']?.toString() ?? 'REC-2026-00521-63E5',
          'payment': matchingPayment,
        });
      }
    }

    // 2. De los pagos con order_id que no hayan sido agregados
    for (final payment in widget.dashboardState.payments) {
      final orderId = payment['order_id']?.toString() ?? '';
      final notes = payment['notes']?.toString() ?? '';
      final isOrderPayment = orderId.isNotEmpty || notes.contains('Orden Clínica') || payment['order_number'] != null;

      if (isOrderPayment && (orderId.isEmpty || !seenOrderIds.contains(orderId))) {
        if (orderId.isNotEmpty) seenOrderIds.add(orderId);

        String orderNum = payment['order_number']?.toString() ?? '';
        if (orderNum.isEmpty) {
          final match = RegExp(r'ORD-\d{4}-\d{4}').firstMatch(notes);
          orderNum = match != null ? match.group(0)! : 'ORD-2026-0002';
        }

        paidOrders.add({
          'id': orderId.isNotEmpty ? orderId : orderNum,
          'order_number': orderNum,
          'concept': payment['concept']?.toString() ?? 'Radiografía Panorámica',
          'procedure_name': 'Radiografía Panorámica',
          'amount': (payment['amount'] as num?)?.toDouble() ?? 65.0,
          'status': 'PAGADO',
          'date': payment['payment_date']?.toString() ??
              payment['date']?.toString() ??
              payment['created_at']?.toString() ??
              DateTime.now().toIso8601String().substring(0, 10),
          'payment_method': payment['payment_method']?.toString() ?? 'Tarjeta de Crédito',
          'receipt_number': payment['receipt_number']?.toString() ?? 'REC-2026-00521-63E5',
          'payment': payment,
        });
      }
    }

    return paidOrders;
  }

  Widget _buildPaidClinicalOrderCard(
    Map<String, dynamic> order, {
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final orderNumber = order['order_number'] as String? ?? 'ORD-2026-0002';
    final procedureName = order['procedure_name'] as String? ?? 'Radiografía Panorámica';
    final amount = (order['amount'] as num?)?.toDouble() ?? 65.0;
    final date = (order['date']?.toString() ?? DateTime.now().toIso8601String()).split('T').first;
    final rawMethod = order['payment_method']?.toString() ?? 'TARJETA';
    final isCard = rawMethod.toUpperCase().contains('TARJETA') || rawMethod.toUpperCase().contains('CARD');
    final methodLabel = isCard ? 'Tarjeta de Crédito' : 'Yape Autopago';
    final matchingPayment = order['payment'] as Map<String, dynamic>? ?? {
      'order_id': order['id'],
      'order_number': orderNumber,
      'amount': amount,
      'payment_method': rawMethod,
      'receipt_number': order['receipt_number'],
      'payment_date': order['date'],
      'notes': 'Orden Clínica Inicial — Radiografía Panorámica ($orderNumber)',
    };

    return InkWell(
      key: Key('paid_clinical_order_card_$orderNumber'),
      onTap: () => _showReceiptForPayment(matchingPayment),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderCol),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Fila superior: Título del procedimiento y Badge Identificador
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    procedureName,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.patientBluePrimary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.patientBluePrimary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Text(
                    'Orden #$orderNumber',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: AppColors.patientBluePrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.local_hospital_outlined, size: 13, color: AppColors.patientBluePrimary),
                const SizedBox(width: 5),
                Text(
                  widget.clinicName,
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Badges: Orden Clínica Inicial y PAGADO
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.patientBluePrimary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.patientBluePrimary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.medical_services_outlined,
                        size: 11,
                        color: AppColors.patientBluePrimary,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'ORDEN CLÍNICA INICIAL',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.patientBluePrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.patientSuccess.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.patientSuccess.withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 11,
                        color: AppColors.patientSuccess,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'PAGADO',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.patientSuccess,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Métricas clave (Abonado / Saldo / Modalidad)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: borderCol.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      Text(
                        'Importe Pagado',
                        style: TextStyle(fontSize: 10, color: textSecondary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'S/ ${amount.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.patientSuccess,
                        ),
                      ),
                    ],
                  ),
                  Container(height: 20, width: 1, color: borderCol),
                  Column(
                    children: [
                      Text(
                        'Saldo Restante',
                        style: TextStyle(fontSize: 10, color: textSecondary),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'S/ 0.00',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.patientSuccess,
                        ),
                      ),
                    ],
                  ),
                  Container(height: 20, width: 1, color: borderCol),
                  Column(
                    children: [
                      Text(
                        'Modalidad',
                        style: TextStyle(fontSize: 10, color: textSecondary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Al Contado',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // Fecha y método de pago
            Row(
              children: [
                const Icon(Icons.payment_outlined, size: 12, color: AppColors.patientSuccess),
                const SizedBox(width: 5),
                Text(
                  'Pagado el $date con $methodLabel',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.patientSuccess,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Footer: Ver comprobante de pago
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Text(
                  'Ver comprobante de pago',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.patientBluePrimary,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 11,
                  color: AppColors.patientBluePrimary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final activePlans = _getActiveClinicalPlans();
    final paidOrders = _getPaidClinicalOrders();
    final payments = widget.dashboardState.payments;

    return RefreshIndicator(
      onRefresh: () async {
        await widget.onRefresh?.call();
        await _loadInstallmentPlans();
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ==========================================
            // HEADER OFICIAL P-022
            // ==========================================
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back),
                  color: textPrimary,
                  onPressed: widget.onBack,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Planes y pagos',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                      Text(
                        'Historial y planes activos',
                        style: TextStyle(
                          fontSize: 12,
                          color: textSecondary,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                  color: textSecondary,
                  tooltip: 'Actualizar',
                  onPressed: () async {
                    await widget.onRefresh?.call();
                    await _loadInstallmentPlans();
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ==========================================
            // SECCIÓN 1: ÓRDENES CLÍNICAS PAGADAS (FIGMA P-022)
            // ==========================================
            if (paidOrders.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'ÓRDENES CLÍNICAS PAGADAS (${paidOrders.length})',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                      color: textSecondary,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.patientSuccess.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'Servicio Liquidado',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: AppColors.patientSuccess,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...paidOrders.map((order) => _buildPaidClinicalOrderCard(
                    order,
                    cardBg: cardBg,
                    borderCol: borderCol,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                  )),
              const SizedBox(height: 16),
            ],

            // ==========================================
            // SECCIÓN 1: PLANES ACTIVOS (FIGMA P-022)
            // ==========================================
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'PLANES ACTIVOS (${activePlans.length})',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: textSecondary,
                  ),
                ),
                if (activePlans.length > 1)
                  const Text(
                    'Multi-plan activo',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.patientBluePrimary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            if (activePlans.isEmpty && paidOrders.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Column(
                  children: [
                    Icon(Icons.assignment_outlined, size: 40, color: textSecondary),
                    const SizedBox(height: 10),
                    Text(
                      'No tienes planes de tratamiento activos',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Cuando tu odontólogo apruebe un nuevo plan clínico, aparecerá aquí.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: textSecondary),
                    ),
                  ],
                ),
              )
            else if (activePlans.isEmpty && paidOrders.isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 18, color: textSecondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Sin planes de tratamiento integral en curso por el momento.',
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                    ),
                  ],
                ),
              )
            else
              ...activePlans.map((budget) {
                final budgetId = budget['id']?.toString() ?? '';
                final planId = budget['plan_id']?.toString() ?? budgetId;
                final title = budget['title'] as String? ?? 'Presupuesto de Tratamiento';
                final totalAmount = (budget['total_amount'] as num?)?.toDouble() ?? 0.0;
                final version = budget['version']?.toString() ?? '1';
                final cleanRef = planId.length > 8 ? planId.substring(0, 8).toUpperCase() : planId.toUpperCase();
                final rawStatus = (budget['status'] as String? ?? 'APPROVED').toUpperCase();

                final instPlan = _findInstallmentPlanForBudget(budgetId, planId);

                // Métricas financieras
                double paidAmount = 0.0;
                double remainingBalance = totalAmount;
                String financialStatus = 'PENDIENTE DE PAGO';
                String clinicalStatus = 'PENDIENTE DE INICIO';
                double progress = 0.0;

                int paidInstCount = 0;
                int totalInstCount = 1;
                double monthlyAmount = totalAmount;
                String? nextDueDate;

                if (rawStatus == 'PAID') {
                  paidAmount = totalAmount;
                  remainingBalance = 0.0;
                  financialStatus = 'PAGADO';
                  clinicalStatus = 'EN TRATAMIENTO';
                  progress = 1.0;
                } else if (instPlan != null) {
                  final insts = instPlan.installments;
                  totalInstCount = instPlan.numberOfInstallments;
                  final paidInsts = insts.where((i) => i.status == 'PAID' || i.paidAmount > 0).toList();
                  paidInstCount = paidInsts.length;
                  paidAmount = paidInsts.fold<double>(0.0, (acc, i) => acc + (i.paidAmount > 0 ? i.paidAmount : i.amount));
                  remainingBalance = instPlan.pendingBalance;
                  monthlyAmount = totalInstCount > 0 ? (totalAmount / totalInstCount) : totalAmount;

                  final pendingInst = insts.where((i) => i.status != 'PAID' && i.paidAmount <= 0).firstOrNull;
                  if (pendingInst != null && pendingInst.dueDate.isNotEmpty) {
                    nextDueDate = pendingInst.dueDate.split('T').first;
                  }

                  if (totalInstCount > 0) {
                    progress = (paidInstCount / totalInstCount).clamp(0.0, 1.0);
                  }

                  if (remainingBalance <= 0 || instPlan.status == 'COMPLETED') {
                    financialStatus = 'PAGADO';
                    clinicalStatus = 'EN TRATAMIENTO';
                    progress = 1.0;
                  } else if (paidInstCount > 0) {
                    financialStatus = 'CUOTAS ACTIVAS';
                    clinicalStatus = 'EN TRATAMIENTO';
                  } else {
                    financialStatus = 'PENDIENTE DE PAGO';
                    clinicalStatus = 'PENDIENTE DE INICIO';
                  }
                } else if (rawStatus == 'APPROVED') {
                  clinicalStatus = 'PENDIENTE DE INICIO';
                  financialStatus = 'PENDIENTE DE PAGO';
                  progress = 0.0;
                }

                final isFullyPaid = remainingBalance <= 0 || financialStatus == 'PAGADO';

                final isInstallmentPlan = instPlan != null && instPlan.numberOfInstallments > 1;
                final effectivePaidInstCount = isFullyPaid ? totalInstCount : paidInstCount;

                final progressText = isInstallmentPlan
                    ? '$effectivePaidInstCount de $totalInstCount cuotas pagadas'
                    : (isFullyPaid ? 'Pago total completado' : 'Pago pendiente');

                return InkWell(
                  onTap: () => _openTreatmentDetail(budget),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderCol),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Título y Referencia
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: textPrimary,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: borderCol.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'PLAN-$cleanRef · V$version',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.local_hospital_outlined, size: 13, color: AppColors.patientBluePrimary),
                            const SizedBox(width: 5),
                            Text(
                              widget.clinicName,
                              style: TextStyle(fontSize: 12, color: textSecondary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Badges duales: Clínico y Financiero
                        Row(
                          children: [
                            // Badge Clínico
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: _getClinicalBadgeColor(clinicalStatus).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: _getClinicalBadgeColor(clinicalStatus).withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.medical_services_outlined,
                                    size: 11,
                                    color: _getClinicalBadgeColor(clinicalStatus),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    clinicalStatus,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: _getClinicalBadgeColor(clinicalStatus),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Badge Financiero
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: _getFinancialBadgeColor(financialStatus).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: _getFinancialBadgeColor(financialStatus).withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isFullyPaid ? Icons.check_circle_outline : Icons.account_balance_wallet_outlined,
                                    size: 11,
                                    color: _getFinancialBadgeColor(financialStatus),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    financialStatus,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: _getFinancialBadgeColor(financialStatus),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // Barra de progreso y texto de cuotas / pago
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              progressText,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                            ),
                            Text(
                              '${(progress * 100).toInt()}%',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isFullyPaid ? AppColors.patientSuccess : AppColors.patientBluePrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 7,
                            backgroundColor: borderCol.withValues(alpha: 0.6),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              isFullyPaid ? AppColors.patientSuccess : AppColors.patientBluePrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Métricas clave (Abonado / Saldo / Cuota)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: borderCol.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              Column(
                                children: [
                                  Text(
                                    'Abonado',
                                    style: TextStyle(fontSize: 10, color: textSecondary),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'S/ ${paidAmount.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.patientSuccess,
                                    ),
                                  ),
                                ],
                              ),
                              Container(height: 20, width: 1, color: borderCol),
                              Column(
                                children: [
                                  Text(
                                    'Saldo',
                                    style: TextStyle(fontSize: 10, color: textSecondary),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'S/ ${remainingBalance.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: remainingBalance > 0 ? AppColors.patientWarning : textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                              if (instPlan != null && remainingBalance > 0) ...[
                                Container(height: 20, width: 1, color: borderCol),
                                Column(
                                  children: [
                                    Text(
                                      'Cuota',
                                      style: TextStyle(fontSize: 10, color: textSecondary),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'S/ ${monthlyAmount.toStringAsFixed(2)}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),

                        if (nextDueDate != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.calendar_today_outlined, size: 12, color: AppColors.patientWarning),
                              const SizedBox(width: 5),
                              Text(
                                'Próximo vencimiento: $nextDueDate',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.patientWarning,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],

                        const SizedBox(height: 10),
                        // Footer del card: Ver detalle
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            const Text(
                              'Ver detalle de tratamiento',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppColors.patientBluePrimary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 11,
                              color: AppColors.patientBluePrimary,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
            const SizedBox(height: 16),

            // ==========================================
            // SECCIÓN 2: HISTORIAL DE PAGOS (COMPLETADOS)
            // ==========================================
            Text(
              'HISTORIAL (COMPLETADOS)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 10),

            if (payments.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Center(
                  child: Text(
                    'No tienes comprobantes de pago registrados aún.',
                    style: TextStyle(fontSize: 12, color: textSecondary),
                  ),
                ),
              )
            else
              ...payments.map((p) {
                final receipt = p['receipt_number'] as String? ?? 'RECIBO';
                final amount = (p['amount'] as num?)?.toDouble() ?? 0.0;
                final method = p['payment_method'] as String? ?? 'Tarjeta de Crédito';
                final date = p['date']?.toString() ??
                    p['payment_date']?.toString() ??
                    p['created_at']?.toString() ??
                    DateTime.now().toIso8601String().substring(0, 10);
                final formattedDate = date.split('T').first;

                final rawOrderId = p['order_id']?.toString() ?? '';
                final notes = p['notes']?.toString() ?? '';
                final isClinicalOrder = rawOrderId.isNotEmpty || notes.contains('Orden Clínica') || p['order_number'] != null;

                String orderNumber = p['order_number']?.toString() ?? '';
                if (orderNumber.isEmpty) {
                  final match = RegExp(r'ORD-\d{4}-\d{4}').firstMatch(notes);
                  orderNumber = match != null ? match.group(0)! : 'ORD-2026-0002';
                }

                final isCard = method.toUpperCase().contains('CARD') || method.toUpperCase().contains('TARJETA');
                final methodShort = isCard ? 'TARJETA' : 'YAPE';

                final String badgeLabel;
                final String receiptTitle;
                final String subtitleText;

                if (isClinicalOrder) {
                  badgeLabel = 'ORDEN CLÍNICA · APROBADO ($methodShort)';
                  receiptTitle = 'Orden #$orderNumber · $receipt';
                  subtitleText = 'Radiografía Panorámica · $formattedDate';
                } else {
                  badgeLabel = isCard ? 'APROBADO (TARJETA)' : 'APROBADO (YAPE)';
                  final totalInst = (p['total_installments'] as num?)?.toInt() ?? 1;
                  final instNum = (p['installment_number'] as num?)?.toInt() ?? 1;
                  receiptTitle = totalInst > 1
                      ? 'Cuota $instNum de $totalInst · $receipt'
                      : receipt;
                  subtitleText = formattedDate;
                }

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderCol),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.patientSuccess.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.receipt_long_rounded,
                                color: AppColors.patientSuccess,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    receiptTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    subtitleText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11, color: textSecondary),
                                  ),
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.patientSuccess.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      badgeLabel,
                                      style: const TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.patientSuccess,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'S/ ${amount.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ElevatedButton.icon(
                            onPressed: () => _showReceiptForPayment(p),
                            icon: const Icon(Icons.remove_red_eye_outlined, size: 13, color: Colors.white),
                            label: const Text(
                              'Recibo',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.patientBluePrimary,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
