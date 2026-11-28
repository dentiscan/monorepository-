import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/dentist_bottom_nav_bar.dart';
import '../../../core/errors/app_error_handler.dart';
import '../../../core/guards/membership_guard.dart';
import '../data/finance_repository.dart';
import 'widgets/o045_payment_filters_modal.dart';

class O044PaymentHistoryScreen extends StatefulWidget {
  final FinanceRepository? repository;

  const O044PaymentHistoryScreen({
    super.key,
    this.repository,
  });

  @override
  State<O044PaymentHistoryScreen> createState() => _O044PaymentHistoryScreenState();
}

class _O044PaymentHistoryScreenState extends State<O044PaymentHistoryScreen> {
  late final FinanceRepository _repository;
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounceTimer;

  bool _isLoading = true;
  String? _errorMessage;
  FinancialOperationsResultModel? _data;
  PaymentFilterOptions _filters = PaymentFilterOptions();

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? FinanceRepository();
    _fetchOperations();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchOperations() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.getFinancialOperations(
        search: _searchController.text.trim().isNotEmpty ? _searchController.text.trim() : null,
        dateRange: _filters.dateRange,
        fromDate: _filters.fromDate,
        toDate: _filters.toDate,
        statusFilter: _filters.status,
        paymentMethod: _filters.paymentMethod,
      );
      if (mounted) {
        setState(() {
          _data = res;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Error al cargar operaciones financieras: $e';
          _isLoading = false;
        });
      }
    }
  }

  void _onSearchChanged(String value) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 350), () {
      _fetchOperations();
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _fetchOperations();
  }

  Future<void> _openFiltersModal() async {
    final result = await showModalBottomSheet<PaymentFilterOptions>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => O045PaymentFiltersModal(initialFilters: _filters),
    );

    if (result != null) {
      setState(() {
        _filters = result;
      });
      _fetchOperations();
    }
  }

  Future<void> _showCancelDialog(FinancialOperationModel op) async {
    if (!MembershipGuard.canPerform(context, operationName: 'Cancelar operación')) {
      return;
    }
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = AppColors.isDark(ctx);
        return AlertDialog(
          backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            '¿Cancelar operación?',
            style: TextStyle(
              color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A),
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Se cancelará "${op.concept}" correspondiente a ${op.patientName}.',
                style: TextStyle(
                  color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF475569),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: reasonController,
                decoration: InputDecoration(
                  labelText: 'Motivo (opcional)',
                  hintText: 'Ej. Solicitud del paciente, error de registro',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Volver'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirmar Cancelación'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        await _repository.cancelOperation(
          operationId: op.id,
          operationType: op.operationType,
          reason: reasonController.text.trim().isNotEmpty ? reasonController.text.trim() : null,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Operación cancelada exitosamente.'),
              backgroundColor: Color(0xFFEF4444),
            ),
          );
          _fetchOperations();
        }
      } catch (e) {
        if (mounted) {
          AppErrorHandler.handleError(
            context,
            e,
            operationName: 'Cancelar operación',
          );
        }
      }
    }
  }

  Future<void> _showRestoreDialog(FinancialOperationModel op) async {
    if (!MembershipGuard.canPerform(context, operationName: 'Restaurar operación')) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = AppColors.isDark(ctx);
        return AlertDialog(
          backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            '¿Restaurar operación?',
            style: TextStyle(
              color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A),
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            'Se reactivará "${op.concept}" correspondiente a ${op.patientName}.',
            style: TextStyle(
              color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF475569),
              fontSize: 14,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Confirmar Restauración'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      try {
        await _repository.restoreOperation(
          operationId: op.id,
          operationType: op.operationType,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Operación restaurada exitosamente.'),
              backgroundColor: Color(0xFF0D9488),
            ),
          );
          _fetchOperations();
        }
      } catch (e) {
        if (mounted) {
          AppErrorHandler.handleError(
            context,
            e,
            operationName: 'Restaurar operación',
          );
        }
      }
    }
  }

  void _navigateToPatientFinances(FinancialOperationModel op) {
    context.push(
      '/patients/${op.patientId}/finances',
      extra: {'patient_name': op.patientName},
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

    final summary = _data?.summary;
    final operations = _data?.operations ?? [];

    return Scaffold(
      backgroundColor: bgColor,
      bottomNavigationBar: const DentistBottomNavBar(currentIndex: 3),
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          'Historial de Pagos',
          style: TextStyle(
            color: textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Análisis Financiero y Flujo de Caja',
            icon: const Icon(Icons.bar_chart, color: primaryTeal),
            onPressed: () => context.push('/finances/analytics'),
          ),
          Stack(
            children: [
              IconButton(
                tooltip: 'Filtros de Pagos',
                icon: Icon(
                  Icons.tune,
                  color: _filters.hasActiveFilters ? primaryTeal : textSecondary,
                ),
                onPressed: _openFiltersModal,
              ),
              if (_filters.hasActiveFilters)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: primaryTeal,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchOperations,
        color: primaryTeal,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          children: [
            // Barra de búsqueda (Figma O-044)
            Container(
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderCol),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                style: TextStyle(color: textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Buscar por paciente, concepto o TRX...',
                  hintStyle: TextStyle(color: textSecondary, fontSize: 14),
                  prefixIcon: Icon(Icons.search, color: textSecondary, size: 20),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.close, color: textSecondary, size: 18),
                          onPressed: _clearSearch,
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Banner dinámico si hay paciente filtrado
            if (summary?.filteredPatientName != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF134E48) : const Color(0xFFCCFBF1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: primaryTeal.withValues(alpha: 0.4)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.person, size: 16, color: primaryTeal),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Mostrando finanzas de: ${summary!.filteredPatientName}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E),
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: _clearSearch,
                      child: const Icon(Icons.close, size: 16, color: primaryTeal),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Indicadores Métricos: INGRESOS HOY & POR COBRAR
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    title: 'INGRESOS HOY',
                    amount: summary?.ingresosHoy ?? 0.0,
                    subtitle: 'Cobrado hoy',
                    valueColor: const Color(0xFF10B981),
                    icon: Icons.arrow_downward,
                    cardBg: cardBg,
                    borderCol: borderCol,
                    textSecondary: textSecondary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricCard(
                    title: 'POR COBRAR',
                    amount: summary?.porCobrar ?? 0.0,
                    subtitle: 'Saldo pendiente',
                    valueColor: const Color(0xFFF59E0B),
                    icon: Icons.schedule,
                    cardBg: cardBg,
                    borderCol: borderCol,
                    textSecondary: textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Título de la sección
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'TRANSACCIONES RECIENTES',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: textSecondary,
                  ),
                ),
                if (operations.isNotEmpty)
                  Text(
                    '${operations.length} ${operations.length == 1 ? 'operación' : 'operaciones'}',
                    style: TextStyle(
                      fontSize: 12,
                      color: textSecondary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Estado de Carga / Error / Lista
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: CircularProgressIndicator(color: primaryTeal),
                ),
              )
            else if (_errorMessage != null)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.error_outline, color: Colors.red, size: 36),
                    const SizedBox(height: 8),
                    Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: textPrimary)),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _fetchOperations,
                      style: ElevatedButton.styleFrom(backgroundColor: primaryTeal),
                      child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              )
            else if (operations.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.receipt_long_outlined, size: 48, color: textSecondary.withValues(alpha: 0.5)),
                      const SizedBox(height: 12),
                      Text(
                        'No se encontraron pagos u operaciones.',
                        style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Prueba ajustando los filtros o la búsqueda.',
                        style: TextStyle(color: textSecondary, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...operations.map((op) => _buildOperationCard(
                    op: op,
                    cardBg: cardBg,
                    borderCol: borderCol,
                    textPrimary: textPrimary,
                    textSecondary: textSecondary,
                    isDark: isDark,
                  )),
          ],
        ),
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

  Widget _buildOperationCard({
    required FinancialOperationModel op,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    // Formato de fecha
    String dateStr = op.date;
    try {
      final dt = DateTime.parse(op.date);
      dateStr = DateFormat('dd MMM, yyyy • HH:mm').format(dt);
    } catch (_) {}

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderCol),
      ),
      child: InkWell(
        onTap: () => _navigateToPatientFinances(op),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Fila superior: Nombre de Paciente + Badge de Estado
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      op.patientName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _buildStatusBadge(op.status, op.installmentProgress, isDark),
                ],
              ),
              const SizedBox(height: 6),

              // Concepto clínico
              Text(
                op.concept,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: textPrimary.withValues(alpha: 0.9),
                ),
              ),
              const SizedBox(height: 4),

              // Referencia y Fecha
              Row(
                children: [
                  if (op.referenceCode != null) ...[
                    Text(
                      op.referenceCode!,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                    Text(' • ', style: TextStyle(color: textSecondary, fontSize: 11)),
                  ],
                  Text(
                    dateStr,
                    style: TextStyle(fontSize: 11, color: textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Fila inferior: Montos y Método de Pago
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'S/ ${op.totalAmount.toStringAsFixed(2)}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                      if (op.pendingAmount > 0)
                        Text(
                          'Pendiente: S/ ${op.pendingAmount.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFF59E0B),
                          ),
                        ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      op.paymentMethod,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                      ),
                    ),
                  ),
                ],
              ),

              // Acciones contextuales (Cancelar / Restaurar)
              if (op.canCancel || op.canRestore) ...[
                const SizedBox(height: 8),
                Divider(height: 1, color: borderCol),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (op.canCancel)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFEF4444),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.cancel_outlined, size: 16),
                        label: const Text('Cancelar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        onPressed: () => _showCancelDialog(op),
                      ),
                    if (op.canRestore)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF0D9488),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.restore, size: 16),
                        label: const Text('Restaurar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        onPressed: () => _showRestoreDialog(op),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status, String? progress, bool isDark) {
    Color bg;
    Color fg;
    String label;

    switch (status) {
      case 'PAGADO':
        bg = isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
        fg = isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
        label = 'PAGADO';
        break;
      case 'EN_PROCESO':
        bg = isDark ? const Color(0xFF134E48) : const Color(0xFFCCFBF1);
        fg = isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
        label = progress != null ? 'EN PROCESO $progress' : 'EN PROCESO';
        break;
      case 'SOLICITADO':
        bg = isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7);
        fg = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
        label = 'SOLICITADO';
        break;
      case 'CANCELADO':
        bg = isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2);
        fg = isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C);
        label = 'CANCELADO';
        break;
      default:
        bg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
        fg = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
        label = status;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

