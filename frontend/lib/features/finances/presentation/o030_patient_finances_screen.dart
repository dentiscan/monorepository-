import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/errors/app_error_handler.dart';
import '../../../core/guards/membership_guard.dart';
import '../data/finance_repository.dart';

class O030PatientFinancesScreen extends StatefulWidget {
  final String patientId;
  final String? patientName;
  final FinanceRepository? repository;

  const O030PatientFinancesScreen({
    super.key,
    required this.patientId,
    this.patientName,
    this.repository,
  });

  @override
  State<O030PatientFinancesScreen> createState() => _O030PatientFinancesScreenState();
}

class _O030PatientFinancesScreenState extends State<O030PatientFinancesScreen> {
  late final FinanceRepository _repository;
  late final ScrollController _mainScrollController;
  bool _isLoading = true;
  String? _errorMessage;
  PatientFinancialProfileModel? _profile;
  final Set<String> _remindingItems = {};

  @override
  void initState() {
    super.initState();
    _mainScrollController = ScrollController();
    _repository = widget.repository ?? FinanceRepository();
    _fetchProfile();
  }

  @override
  void dispose() {
    _mainScrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.getPatientFinancialProfile(widget.patientId);
      if (mounted) {
        setState(() {
          _profile = res;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error al cargar finanzas del paciente: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _sendReminder({
    required String itemType,
    required String itemId,
    required double amount,
    required String concept,
  }) async {
    if (!MembershipGuard.canPerform(context, operationName: 'Enviar recordatorio de cobro')) {
      return;
    }
    setState(() {
      _remindingItems.add(itemId);
    });

    try {
      await _repository.remindPayment(
        patientId: widget.patientId,
        itemType: itemType,
        itemId: itemId,
        amount: amount,
        concept: concept,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Recordatorio enviado a ${_profile?.patientName ?? "el paciente"} vía chat clínico.',
            ),
            backgroundColor: const Color(0xFF0D9488),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppErrorHandler.handleError(
          context,
          e,
          operationName: 'Enviar recordatorio de cobro',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _remindingItems.remove(itemId);
        });
      }
    }
  }

  void _navigateToChat() {
    final patName = _profile?.patientName ?? widget.patientName ?? 'Paciente';
    context.push(
      '/chat/${widget.patientId}',
      extra: {'patient_name': patName},
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderCol = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    const primaryTeal = Color(0xFF0D9488);

    final patientDisplayName = _profile?.patientName ?? widget.patientName ?? 'Paciente';
    final caseNum = _profile?.caseNumber ?? 'CC-${widget.patientId.substring(0, widget.patientId.length > 6 ? 6 : widget.patientId.length).toUpperCase()}';

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () => context.pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              patientDisplayName,
              style: TextStyle(
                color: textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Caso Clínico #$caseNum',
              style: TextStyle(
                color: primaryTeal,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Conversación con el paciente',
            icon: const Icon(Icons.chat_bubble_outline, color: primaryTeal),
            onPressed: _navigateToChat,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryTeal))
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, size: 48, color: Colors.red),
                        const SizedBox(height: 12),
                        Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: textPrimary)),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _fetchProfile,
                          style: ElevatedButton.styleFrom(backgroundColor: primaryTeal),
                          child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _fetchProfile,
                  color: primaryTeal,
                  child: ListView(
                    controller: _mainScrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    children: [
                      // Tarjetas Métricas: Total Pagado & Deuda Pendiente (Figma O-030)
                      Row(
                        children: [
                          Expanded(
                            child: _buildMetricCard(
                              title: 'TOTAL PAGADO',
                              amount: _profile?.totalPaid ?? 0.0,
                              subtitle: 'Histórico acreditado',
                              valueColor: const Color(0xFF10B981),
                              icon: Icons.check_circle_outline,
                              cardBg: cardBg,
                              borderCol: borderCol,
                              textSecondary: textSecondary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildMetricCard(
                              title: 'DEUDA PENDIENTE',
                              amount: _profile?.pendingDebt ?? 0.0,
                              subtitle: 'Saldo por cobrar',
                              valueColor: const Color(0xFFEF4444),
                              icon: Icons.error_outline,
                              cardBg: cardBg,
                              borderCol: borderCol,
                              textSecondary: textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // SECCIÓN 1: Planes de Tratamiento (Carrusel A - Máx 4 tarjetas)
                      _buildSectionHeader(
                        title: 'PLANES DE TRATAMIENTO',
                        count: _profile?.treatmentPlans.length ?? 0,
                        textSecondary: textSecondary,
                        countKey: const Key('o030_count_treatment_plans'),
                      ),
                      const SizedBox(height: 8),
                      O030VerticalCarousel(
                        carouselKey: const Key('o030_carousel_treatment_plans'),
                        maxHeight: 304.0,
                        parentScrollController: _mainScrollController,
                        emptyWidget: _buildSectionEmptyState(
                          'Sin planes de tratamiento registrados',
                          cardBg,
                          borderCol,
                          textSecondary,
                        ),
                        children: (_profile?.treatmentPlans ?? []).map((plan) => _buildTreatmentPlanCard(
                              plan: plan,
                              cardBg: cardBg,
                              borderCol: borderCol,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                              isDark: isDark,
                            )).toList(),
                      ),
                      const SizedBox(height: 20),

                      // SECCIÓN 2: Cuotas Activas (Carrusel B - Máx 4 tarjetas)
                      _buildSectionHeader(
                        title: 'CUOTAS ACTIVAS',
                        count: _calculateCuotasCount(_profile?.installmentPlans),
                        textSecondary: textSecondary,
                        countKey: const Key('o030_count_installment_plans'),
                      ),
                      const SizedBox(height: 8),
                      O030VerticalCarousel(
                        carouselKey: const Key('o030_carousel_installment_plans'),
                        maxHeight: 380.0,
                        parentScrollController: _mainScrollController,
                        emptyWidget: _buildSectionEmptyState(
                          'Sin cuotas activas registradas',
                          cardBg,
                          borderCol,
                          textSecondary,
                        ),
                        children: (_profile?.installmentPlans ?? []).map((plan) => _buildInstallmentPlanCard(
                              plan: plan,
                              cardBg: cardBg,
                              borderCol: borderCol,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                              isDark: isDark,
                            )).toList(),
                      ),
                      const SizedBox(height: 20),

                      // SECCIÓN 3: Cobros Independientes (Carrusel C - Máx 4 tarjetas)
                      _buildSectionHeader(
                        title: 'COBROS INDEPENDIENTES',
                        count: _profile?.clinicalOrders.length ?? 0,
                        textSecondary: textSecondary,
                        countKey: const Key('o030_count_clinical_orders'),
                      ),
                      const SizedBox(height: 8),
                      O030VerticalCarousel(
                        carouselKey: const Key('o030_carousel_clinical_orders'),
                        maxHeight: 350.0,
                        parentScrollController: _mainScrollController,
                        emptyWidget: _buildSectionEmptyState(
                          'Sin cobros independientes registrados',
                          cardBg,
                          borderCol,
                          textSecondary,
                        ),
                        children: (_profile?.clinicalOrders ?? []).map((order) => _buildOrderCard(
                              order: order,
                              cardBg: cardBg,
                              borderCol: borderCol,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                              isDark: isDark,
                            )).toList(),
                      ),
                      const SizedBox(height: 20),

                      // SECCIÓN 4: Historial de Transacciones (Carrusel D - Máx 4 tarjetas)
                      _buildSectionHeader(
                        title: 'HISTORIAL DE TRANSACCIONES',
                        count: _profile?.transactions.length ?? 0,
                        textSecondary: textSecondary,
                        countKey: const Key('o030_count_transactions'),
                      ),
                      const SizedBox(height: 8),
                      O030VerticalCarousel(
                        carouselKey: const Key('o030_carousel_transactions'),
                        maxHeight: 256.0,
                        parentScrollController: _mainScrollController,
                        emptyWidget: _buildSectionEmptyState(
                          'Sin transacciones registradas',
                          cardBg,
                          borderCol,
                          textSecondary,
                        ),
                        children: (_profile?.transactions ?? []).map((tx) => _buildTransactionCard(
                              tx: tx,
                              cardBg: cardBg,
                              borderCol: borderCol,
                              textPrimary: textPrimary,
                              textSecondary: textSecondary,
                              isDark: isDark,
                            )).toList(),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
    );
  }

  int _calculateCuotasCount(List<PatientInstallmentPlanDetailModel>? plans) {
    if (plans == null || plans.isEmpty) return 0;
    final totalCuotas = plans.fold<int>(0, (sum, p) => sum + p.schedule.length);
    return totalCuotas > 0 ? totalCuotas : plans.length;
  }

  Widget _buildSectionHeader({
    required String title,
    required int count,
    required Color textSecondary,
    Key? countKey,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: textSecondary,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '($count)',
              key: countKey,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
                color: Color(0xFF0D9488),
              ),
            ),
          ],
        ),
        if (count > 4)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.unfold_more,
                size: 14,
                color: textSecondary.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 2),
              Text(
                'Deslizar',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: textSecondary.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildSectionEmptyState(
    String message,
    Color cardBg,
    Color borderCol,
    Color textSecondary,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderCol.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(Icons.inbox_outlined, size: 16, color: textSecondary.withValues(alpha: 0.7)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required double amount,
    required String subtitle,
    required Color valueColor,
    required IconData icon,
    required Color cardBg,
    required Color borderCol,
    required Color textSecondary,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                  color: textSecondary,
                ),
              ),
              Icon(icon, size: 16, color: valueColor),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'S/ ${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 11,
              color: textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTreatmentPlanCard({
    required PatientTreatmentPlanSummaryModel plan,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderCol),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        plan.title,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (plan.isCurrent) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0D9488).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Vigente',
                          style: TextStyle(color: Color(0xFF0D9488), fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Versión ${plan.version} • Estado: ${plan.status}',
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ],
            ),
          ),
          Text(
            'S/ ${plan.totalAmount.toStringAsFixed(2)}',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildInstallmentPlanCard({
    required PatientInstallmentPlanDetailModel plan,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cabecera del plan
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.planTitle,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Total: S/ ${plan.totalAmount.toStringAsFixed(2)} • Saldo: S/ ${plan.pendingBalance.toStringAsFixed(2)}',
                        style: TextStyle(fontSize: 12, color: textSecondary),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${plan.numberOfInstallments} cuotas',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textSecondary),
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: borderCol),

          // Cronograma de cuotas (Máx 4 cuotas visibles simultáneamente si existen más)
          if (plan.schedule.length <= 4)
            ...plan.schedule.map((ins) => _buildScheduleItemRow(ins, plan, textPrimary, textSecondary, isDark, borderCol))
          else
            SizedBox(
              height: 232.0,
              child: RawScrollbar(
                thumbVisibility: true,
                thickness: 3.0,
                radius: const Radius.circular(2),
                thumbColor: isDark
                    ? const Color(0xFF0D9488).withValues(alpha: 0.6)
                    : const Color(0xFF0D9488).withValues(alpha: 0.4),
                child: ListView.builder(
                  padding: EdgeInsets.zero,
                  physics: const ClampingScrollPhysics(),
                  itemCount: plan.schedule.length,
                  itemBuilder: (context, idx) {
                    return _buildScheduleItemRow(plan.schedule[idx], plan, textPrimary, textSecondary, isDark, borderCol);
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildScheduleItemRow(
    PatientInstallmentScheduleItemModel ins,
    PatientInstallmentPlanDetailModel plan,
    Color textPrimary,
    Color textSecondary,
    bool isDark,
    Color borderCol,
  ) {
    String dueStr = ins.dueDate;
    try {
      final dt = DateTime.parse(ins.dueDate);
      dueStr = DateFormat('dd/MM/yyyy').format(dt);
    } catch (_) {}

    final isReminding = _remindingItems.contains(ins.id);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'Cuota ${ins.installmentNumber} de ${ins.totalInstallments}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary),
                    ),
                    const SizedBox(width: 8),
                    _buildInstallmentBadge(ins.status, ins.isOverdue, isDark),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Vence: $dueStr • ${ins.paymentMethod}',
                  style: TextStyle(fontSize: 11, color: textSecondary),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'S/ ${ins.amount.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textPrimary),
              ),
              if (ins.canRemind) ...[
                const SizedBox(height: 4),
                SizedBox(
                  height: 28,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    icon: isReminding
                        ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.notifications_active_outlined, size: 14),
                    label: const Text('Recordar pago', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    onPressed: isReminding
                        ? null
                        : () => _sendReminder(
                              itemType: 'INSTALLMENT',
                              itemId: ins.id,
                              amount: ins.amount,
                              concept: 'Cuota ${ins.installmentNumber} de ${ins.totalInstallments} - ${plan.planTitle}',
                            ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard({
    required PatientOrderSummaryModel order,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    final isReminding = _remindingItems.contains(order.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderCol),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        order.concept,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildOrderBadge(order.status, isDark),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  order.orderNumber != null ? '${order.orderNumber!} • Orden Clínica' : 'Orden Clínica',
                  style: TextStyle(fontSize: 11, color: textSecondary),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'S/ ${order.amount.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textPrimary),
              ),
              if (order.canRemind) ...[
                const SizedBox(height: 4),
                SizedBox(
                  height: 28,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D9488),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    icon: isReminding
                        ? const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.notifications_active_outlined, size: 14),
                    label: const Text('Recordar pago', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                    onPressed: isReminding
                        ? null
                        : () => _sendReminder(
                              itemType: 'CLINICAL_ORDER',
                              itemId: order.id,
                              amount: order.amount,
                              concept: order.concept,
                            ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionCard({
    required PaymentModel tx,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    String dateStr = tx.paymentDate;
    try {
      final dt = DateTime.parse(tx.paymentDate);
      dateStr = DateFormat('dd/MM/yyyy HH:mm').format(dt);
    } catch (_) {}

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderCol),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.receiptNumber,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  '$dateStr • ${tx.paymentMethod}',
                  style: TextStyle(fontSize: 11, color: textSecondary),
                ),
              ],
            ),
          ),
          Text(
            'S/ ${tx.amount.toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
          ),
        ],
      ),
    );
  }

  Widget _buildInstallmentBadge(String status, bool isOverdue, bool isDark) {
    Color bg;
    Color fg;
    String label = status;

    if (status == 'PAGADA') {
      bg = isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
      fg = isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    } else if (isOverdue || status == 'VENCIDA') {
      bg = isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2);
      fg = isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
      label = 'VENCIDA';
    } else if (status == 'SOLICITADA') {
      bg = isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7);
      fg = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    } else {
      bg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
      fg = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(label, style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  Widget _buildOrderBadge(String status, bool isDark) {
    Color bg;
    Color fg;
    if (status == 'PAGADA') {
      bg = isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
      fg = isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
    } else if (status == 'CANCELADA') {
      bg = isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2);
      fg = isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
    } else {
      bg = isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7);
      fg = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(status, style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}

/// Contenedor de carrusel vertical independiente con altura dinámica acotada a un máximo
/// de cuatro tarjetas completas visibles simultáneamente.
/// - Si hay 0 elementos: muestra el estado vacío correspondiente.
/// - Si hay entre 1 y 4 elementos: se ajusta exactamente a la altura natural de las tarjetas.
/// - Si hay 5 o más elementos: limita la altura a [maxHeight] y habilita desplazamiento vertical
///   independiente con barra de desplazamiento discreta y propagación de sobre-desplazamiento.
class O030VerticalCarousel extends StatefulWidget {
  final List<Widget> children;
  final double maxHeight;
  final Widget? emptyWidget;
  final ScrollController? parentScrollController;
  final Key? carouselKey;

  const O030VerticalCarousel({
    super.key,
    required this.children,
    required this.maxHeight,
    this.emptyWidget,
    this.parentScrollController,
    this.carouselKey,
  });

  @override
  State<O030VerticalCarousel> createState() => _O030VerticalCarouselState();
}

class _O030VerticalCarouselState extends State<O030VerticalCarousel> {
  late final ScrollController _scrollController;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.children.isEmpty) {
      return widget.emptyWidget ?? const SizedBox.shrink();
    }

    // Si hay 4 o menos tarjetas, se muestran directamente con altura 100% natural
    if (widget.children.length <= 4) {
      return Column(
        key: widget.carouselKey,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widget.children,
      );
    }

    // Si hay más de 4 tarjetas, se limita la altura y se habilita scroll vertical con indicador sutil
    final isDark = AppColors.isDark(context);
    final scrollbarColor = isDark
        ? const Color(0xFF0D9488).withValues(alpha: 0.7)
        : const Color(0xFF0D9488).withValues(alpha: 0.5);

    return Container(
      key: widget.carouselKey,
      height: widget.maxHeight,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
      ),
      clipBehavior: Clip.antiAlias,
      child: RawScrollbar(
        controller: _scrollController,
        thumbVisibility: true,
        thickness: 3.5,
        radius: const Radius.circular(3),
        thumbColor: scrollbarColor,
        child: NotificationListener<ScrollNotification>(
          onNotification: (notification) {
            // Propagar sobre-desplazamiento al scroll principal
            if (notification is OverscrollNotification &&
                widget.parentScrollController != null &&
                widget.parentScrollController!.hasClients) {
              final parent = widget.parentScrollController!;
              final target = parent.offset + notification.overscroll;
              parent.jumpTo(
                target.clamp(0.0, parent.position.maxScrollExtent),
              );
            }
            return false;
          },
          child: ListView(
            controller: _scrollController,
            padding: EdgeInsets.zero,
            physics: const ClampingScrollPhysics(),
            children: widget.children,
          ),
        ),
      ),
    );
  }
}


