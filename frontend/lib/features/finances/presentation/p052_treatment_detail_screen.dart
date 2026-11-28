import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../patients/presentation/screens/p015_patient_recovery_screen.dart';
import '../data/patient_payment_repository.dart';
import 'p078_treatment_payment_screen.dart';
import 'p083_payment_receipt_modal.dart';

/// Pantalla Oficial P-052 · Detalle de tratamiento (Figma Node 1984:24460)
/// Muestra los importes acumulados, procedimientos clínicos, estado financiero y de cuotas,
/// y permite continuar el pago pendiente o abrir Mi Recuperación Dental (P-015).
class P052TreatmentDetailScreen extends StatefulWidget {
  final Map<String, dynamic> budget;
  final String patientId;
  final String patientName;
  final String clinicName;
  final double totalAmount;
  final double paidAmount;
  final double remainingBalance;
  final String clinicalStatus;
  final String financialStatus;
  final List<Map<String, dynamic>> items;
  final PatientInstallmentPlan? installmentPlan;
  final String? receiptNumber;
  final String? paymentMethodTitle;
  final VoidCallback? onPaymentSuccess;

  const P052TreatmentDetailScreen({
    super.key,
    required this.budget,
    required this.patientId,
    this.patientName = 'Paciente',
    this.clinicName = 'Clínica Dental DentiScan',
    required this.totalAmount,
    required this.paidAmount,
    required this.remainingBalance,
    this.clinicalStatus = 'EN TRATAMIENTO',
    this.financialStatus = 'PENDIENTE DE PAGO',
    this.items = const [],
    this.installmentPlan,
    this.receiptNumber,
    this.paymentMethodTitle,
    this.onPaymentSuccess,
  });

  @override
  State<P052TreatmentDetailScreen> createState() => _P052TreatmentDetailScreenState();
}

class _P052TreatmentDetailScreenState extends State<P052TreatmentDetailScreen> {
  late double _currentPaid;
  late double _currentBalance;
  late String _currentFinancialStatus;

  @override
  void initState() {
    super.initState();
    _currentPaid = widget.paidAmount;
    _currentBalance = widget.remainingBalance;
    _currentFinancialStatus = widget.financialStatus;
  }

  void _handlePayment() async {
    final budgetId = widget.budget['id']?.toString() ?? '';
    final planId = widget.budget['plan_id']?.toString() ?? budgetId;
    final version = (widget.budget['version'] as num?)?.toInt() ?? 1;

    // Detectar si existe un plan de cuotas activo con cuotas pendientes (Flujo B)
    PatientInstallmentItem? nextUnpaidInst;
    if (widget.installmentPlan != null && widget.installmentPlan!.installments.isNotEmpty) {
      try {
        nextUnpaidInst = widget.installmentPlan!.installments.firstWhere(
          (inst) => inst.status != 'PAID' && inst.paidAmount < inst.amount,
        );
      } catch (_) {
        nextUnpaidInst = null;
      }
    }

    final inst = nextUnpaidInst;
    final isFlujoB = inst != null;

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => isFlujoB
            ? P078TreatmentPaymentScreen(
                budgetId: budgetId,
                planId: planId,
                version: version,
                patientId: widget.patientId,
                patientName: widget.patientName,
                totalAmount: inst.pendingBalance > 0 ? inst.pendingBalance : inst.amount,
                procedureCount: widget.items.isNotEmpty ? widget.items.length : 1,
                items: widget.items,
                clinicId: widget.budget['clinic_id']?.toString() ?? widget.installmentPlan?.clinicId,
                clinicName: widget.clinicName,
                treatmentDurationValue: widget.budget['treatment_duration_value'] as int?,
                treatmentDurationUnit: widget.budget['treatment_duration_unit'] as String?,
                isPayingExistingInstallment: true,
                existingInstallmentPlanId: widget.installmentPlan!.id,
                existingInstallmentId: inst.id,
                existingInstallmentNumber: inst.installmentNumber,
                totalInstallmentsCount: widget.installmentPlan!.numberOfInstallments,
                existingInstallmentAmount: inst.pendingBalance > 0 ? inst.pendingBalance : inst.amount,
                existingDueDate: inst.dueDate.isNotEmpty ? inst.dueDate.split('T').first : null,
              )
            : P078TreatmentPaymentScreen(
                budgetId: budgetId,
                planId: planId,
                version: version,
                patientId: widget.patientId,
                patientName: widget.patientName,
                totalAmount: _currentBalance > 0 ? _currentBalance : widget.totalAmount,
                procedureCount: widget.items.isNotEmpty ? widget.items.length : 1,
                items: widget.items,
                clinicId: widget.budget['clinic_id']?.toString(),
                clinicName: widget.clinicName,
                treatmentDurationValue: widget.budget['treatment_duration_value'] as int?,
                treatmentDurationUnit: widget.budget['treatment_duration_unit'] as String?,
              ),
      ),
    );

    if (result == true && mounted) {
      widget.onPaymentSuccess?.call();
    }
  }

  void _openRecoveryDental() {
    final budgetId = widget.budget['id']?.toString() ?? '';
    final planId = widget.budget['plan_id']?.toString() ?? budgetId;
    final version = (widget.budget['version'] as num?)?.toInt() ?? 1;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => P015PatientRecoveryScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          planId: planId,
          budgetId: budgetId,
          version: version,
          totalAmount: widget.totalAmount,
          items: widget.items,
          clinicName: widget.clinicName,
          treatmentDurationValue: widget.budget['treatment_duration_value'] as int?,
          treatmentDurationUnit: widget.budget['treatment_duration_unit'] as String?,
        ),
      ),
    );
  }

  void _showReceipt() {
    final budgetId = widget.budget['id']?.toString() ?? '';
    final planId = widget.budget['plan_id']?.toString() ?? budgetId;
    final version = (widget.budget['version'] as num?)?.toInt() ?? 1;

    final totalInstallments = widget.installmentPlan?.numberOfInstallments ?? 1;
    final paidInstallments = widget.installmentPlan?.installments
            .where((inst) => inst.status == 'PAID' || inst.paidAmount > 0)
            .length ?? (totalInstallments > 1 ? 1 : 1);

    P083PaymentReceiptModal.show(
      context,
      planId: planId,
      budgetId: budgetId,
      version: version,
      amountPaid: _currentPaid > 0 ? _currentPaid : widget.totalAmount,
      remainingBalance: _currentBalance,
      totalInstallments: totalInstallments,
      paidInstallmentNumber: paidInstallments > 0 ? paidInstallments : 1,
      receiptNumber: widget.receiptNumber ?? 'REC-${planId.length > 8 ? planId.substring(0, 8).toUpperCase() : planId.toUpperCase()}',
      paymentMethodTitle: widget.paymentMethodTitle ?? 'Tarjeta Visa terminada en 4242',
      patientName: widget.patientName,
      clinicName: widget.clinicName,
      items: widget.items,
      treatmentDurationValue: widget.budget['treatment_duration_value'] as int?,
      treatmentDurationUnit: widget.budget['treatment_duration_unit'] as String?,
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgCol = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final title = widget.budget['title'] as String? ?? 'Plan de Tratamiento';
    final planId = widget.budget['plan_id']?.toString() ?? widget.budget['id']?.toString() ?? '';
    final version = widget.budget['version']?.toString() ?? '1';
    final cleanRef = planId.length > 8 ? planId.substring(0, 8).toUpperCase() : planId.toUpperCase();

    final isPaid = _currentBalance <= 0 || _currentFinancialStatus.toUpperCase() == 'PAGADO';

    return Scaffold(
      backgroundColor: bgCol,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Detalle de tratamiento',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
            Text(
              'Importes y pagos pendientes',
              style: TextStyle(
                fontSize: 12,
                color: textSecondary,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ==========================================
            // CARD 1: CABECERA Y ESTADOS DEL PLAN
            // ==========================================
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderCol),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.local_hospital_outlined, size: 14, color: AppColors.patientBluePrimary),
                      const SizedBox(width: 6),
                      Text(
                        widget.clinicName,
                        style: TextStyle(fontSize: 13, color: textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      // Badge Clínico
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _getClinicalBadgeColor(widget.clinicalStatus).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _getClinicalBadgeColor(widget.clinicalStatus).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.medical_services_outlined,
                              size: 13,
                              color: _getClinicalBadgeColor(widget.clinicalStatus),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              widget.clinicalStatus,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _getClinicalBadgeColor(widget.clinicalStatus),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Badge Financiero
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _getFinancialBadgeColor(_currentFinancialStatus).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: _getFinancialBadgeColor(_currentFinancialStatus).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isPaid ? Icons.check_circle_outline : Icons.account_balance_wallet_outlined,
                              size: 13,
                              color: _getFinancialBadgeColor(_currentFinancialStatus),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              _currentFinancialStatus,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: _getFinancialBadgeColor(_currentFinancialStatus),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ==========================================
            // CARD 2: DESGLOSE FINANCIERO (MÉTRICAS)
            // ==========================================
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderCol),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'BALANCE FINANCIERO',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                      color: textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _buildMetricTile(
                          label: 'Ya pagado',
                          amount: 'S/ ${_currentPaid.toStringAsFixed(2)}',
                          amountColor: AppColors.patientSuccess,
                          bgColor: AppColors.patientSuccess.withValues(alpha: 0.08),
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildMetricTile(
                          label: 'Por pagar',
                          amount: 'S/ ${_currentBalance.toStringAsFixed(2)}',
                          amountColor: _currentBalance > 0 ? AppColors.patientWarning : textSecondary,
                          bgColor: _currentBalance > 0
                              ? AppColors.patientWarning.withValues(alpha: 0.08)
                              : borderCol.withValues(alpha: 0.3),
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildMetricTile(
                          label: 'Total',
                          amount: 'S/ ${widget.totalAmount.toStringAsFixed(2)}',
                          amountColor: textPrimary,
                          bgColor: borderCol.withValues(alpha: 0.4),
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ==========================================
            // PROCEDIMIENTOS INCLUIDOS
            // ==========================================
            Text(
              'PROCEDIMIENTOS INCLUIDOS (${widget.items.length})',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: textSecondary,
              ),
            ),
            const SizedBox(height: 10),

            if (widget.items.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderCol),
                ),
                child: Center(
                  child: Text(
                    'Procedimiento clínico integral registrado.',
                    style: TextStyle(fontSize: 13, color: textSecondary),
                  ),
                ),
              )
            else
              ...widget.items.map((item) {
                final procName = item['procedure_name'] as String? ?? 'Procedimiento';
                final tooth = item['tooth_number'];
                final subtotal = (item['subtotal'] as num?)?.toDouble() ??
                    (item['unit_price'] as num?)?.toDouble() ??
                    0.0;
                final toothText = tooth != null ? 'Pieza FDI $tooth' : 'Tratamiento General';

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderCol),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.patientBluePrimary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.healing_rounded,
                          color: AppColors.patientBluePrimary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              procName,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              toothText,
                              style: TextStyle(fontSize: 12, color: textSecondary),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        'S/ ${subtotal.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 16),

            // ==========================================
            // CRONOGRAMA DE CUOTAS O PAGO ÚNICO
            // ==========================================
            if (widget.installmentPlan != null && widget.installmentPlan!.numberOfInstallments > 1 && widget.installmentPlan!.installments.isNotEmpty) ...[
              Text(
                'CRONOGRAMA DE CUOTAS (${widget.installmentPlan!.numberOfInstallments} CUOTAS)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              ...widget.installmentPlan!.installments.map((inst) {
                final isInstPaid = inst.status == 'PAID' || inst.paidAmount > 0;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isInstPaid ? AppColors.patientSuccess.withValues(alpha: 0.3) : borderCol,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isInstPaid ? Icons.check_circle : Icons.schedule,
                            size: 16,
                            color: isInstPaid ? AppColors.patientSuccess : textSecondary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Cuota ${inst.installmentNumber}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                          if (inst.dueDate.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Text(
                              '· Vence: ${inst.dueDate.split('T').first}',
                              style: TextStyle(fontSize: 11, color: textSecondary),
                            ),
                          ],
                        ],
                      ),
                      Row(
                        children: [
                          Text(
                            'S/ ${inst.amount.toStringAsFixed(2)}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isInstPaid
                                  ? AppColors.patientSuccess.withValues(alpha: 0.15)
                                  : AppColors.patientWarning.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              isInstPaid ? 'PAGADO' : 'PENDIENTE',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: isInstPaid ? AppColors.patientSuccess : AppColors.patientWarning,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 16),
            ],

            // ==========================================
            // BOTONES DE ACCIÓN (FIGMA P-052)
            // ==========================================
            const SizedBox(height: 8),
            if (!isPaid) ...[
              // Botón primario: Pagar cuota o saldo
              Builder(
                builder: (context) {
                  PatientInstallmentItem? nextPendingInst;
                  if (widget.installmentPlan != null && widget.installmentPlan!.installments.isNotEmpty) {
                    try {
                      nextPendingInst = widget.installmentPlan!.installments.firstWhere(
                        (inst) => inst.status != 'PAID' && inst.paidAmount < inst.amount,
                      );
                    } catch (_) {
                      nextPendingInst = null;
                    }
                  }
                  final btnText = nextPendingInst != null
                      ? 'Pagar Cuota ${nextPendingInst.installmentNumber} de ${widget.installmentPlan!.numberOfInstallments} (S/ ${(nextPendingInst.pendingBalance > 0 ? nextPendingInst.pendingBalance : nextPendingInst.amount).toStringAsFixed(2)})'
                      : 'Pagar saldo pendiente (S/ ${_currentBalance.toStringAsFixed(2)})';

                  return SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      key: const Key('p052_pay_button'),
                      onPressed: _handlePayment,
                      icon: const Icon(Icons.payment_rounded, color: Colors.white),
                      label: Text(
                        btnText,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.patientBluePrimary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        elevation: 2,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),
              // Botón secundario: Mi Recuperación Dental (P-015)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _openRecoveryDental,
                  icon: const Icon(Icons.auto_awesome, color: AppColors.patientBluePrimary, size: 18),
                  label: const Text(
                    'Mi Recuperación Dental (P-015)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.patientBluePrimary,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    side: const BorderSide(color: AppColors.patientBluePrimary),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ] else ...[
              // Si ya está pagado: Botón primario a Mi Recuperación Dental
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _openRecoveryDental,
                  icon: const Icon(Icons.auto_awesome, color: Colors.white),
                  label: const Text(
                    'Ver Mi Recuperación Dental (P-015)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.patientSuccess,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    elevation: 2,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Botón para ver comprobante oficial P-083
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _showReceipt,
                  icon: const Icon(Icons.receipt_long_rounded, color: AppColors.patientBluePrimary, size: 18),
                  label: const Text(
                    'Ver Comprobante Electrónico (P-083)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.patientBluePrimary,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    side: const BorderSide(color: AppColors.patientBluePrimary),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 10),
            // Botón volver
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Volver a Planes y Pagos',
                  style: TextStyle(
                    fontSize: 14,
                    color: textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile({
    required String label,
    required String amount,
    required Color amountColor,
    required Color bgColor,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              amount,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: amountColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
