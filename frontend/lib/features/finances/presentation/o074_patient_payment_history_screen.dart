import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';
import '../data/finance_repository.dart';
import 'o073_payment_registration_modal.dart';
import 'o075_payment_receipt_modal.dart';

class O074PatientPaymentHistoryScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final FinanceRepository? repository;

  const O074PatientPaymentHistoryScreen({
    super.key,
    required this.patientId,
    this.patientName = 'Paciente',
    this.repository,
  });

  @override
  State<O074PatientPaymentHistoryScreen> createState() => _O074PatientPaymentHistoryScreenState();
}

class _O074PatientPaymentHistoryScreenState extends State<O074PatientPaymentHistoryScreen> {
  late final FinanceRepository _repo;

  bool _isLoading = true;
  String? _errorMessage;
  String _selectedMethodFilter = 'TODOS';

  List<PaymentModel> _payments = [];

  final List<String> _filterOptions = ['TODOS', 'YAPE', 'PLIN', 'TARJETA', 'EFECTIVO'];

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? FinanceRepository();
    _loadPayments();
  }

  Future<void> _loadPayments() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final methodParam = _selectedMethodFilter == 'TODOS' ? null : _selectedMethodFilter;
      final list = await _repo.getPatientPayments(widget.patientId, paymentMethod: methodParam);

      if (mounted) {
        setState(() {
          _payments = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  Future<void> _openNewPaymentModal() async {
    final newPayment = await O073PaymentRegistrationModal.show(
      context,
      patientId: widget.patientId,
      patientName: widget.patientName,
      repository: _repo,
    );

    if (newPayment != null && mounted) {
      _loadPayments();
    }
  }

  Future<void> _viewReceipt(PaymentModel payment) async {
    try {
      final receipt = await _repo.getPaymentReceipt(payment.id);
      if (mounted) {
        O075PaymentReceiptModal.show(context, receipt);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar recibo: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;
    final textMuted = isDark ? AppColors.figmaDarkTextMuted : AppColors.lightTextMuted;
    final primaryColor = AppColors.primaryBlue;

    final totalPaid = _payments.fold<double>(0.0, (acc, p) => acc + p.amount);

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 1,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Historial de Pagos',
              style: TextStyle(color: textPrimary, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              widget.patientName,
              style: TextStyle(color: textSecondary, fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Registrar Pago',
            icon: Icon(Icons.add_circle, color: primaryColor),
            onPressed: _openNewPaymentModal,
          ),
          IconButton(
            tooltip: 'Actualizar',
            icon: Icon(Icons.refresh, color: textSecondary),
            onPressed: _loadPayments,
          ),
        ],
      ),
      body: Column(
        children: [
          // Tarjeta de Resumen Rápido
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [const Color(0xFF0077B6), primaryColor.withValues(alpha: 0.8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: primaryColor.withValues(alpha: 0.2),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'TOTAL ABONADO',
                      style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'S/. ${totalPaid.toStringAsFixed(2)}',
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.receipt, color: Colors.white, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        '${_payments.length} Pagos',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Filtros por método de pago
          SizedBox(
            height: 38,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _filterOptions.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final opt = _filterOptions[index];
                final isSelected = _selectedMethodFilter == opt;
                return ChoiceChip(
                  label: Text(opt),
                  selected: isSelected,
                  selectedColor: primaryColor.withValues(alpha: 0.15),
                  backgroundColor: cardBg,
                  labelStyle: TextStyle(
                    color: isSelected ? primaryColor : textSecondary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  side: BorderSide(
                    color: isSelected ? primaryColor : surfaceBorder,
                  ),
                  onSelected: (val) {
                    if (val) {
                      setState(() => _selectedMethodFilter = opt);
                      _loadPayments();
                    }
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          // Lista de Transacciones
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadPayments,
              color: primaryColor,
              child: _isLoading
                  ? Center(child: CircularProgressIndicator(color: primaryColor))
                  : _errorMessage != null
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.error_outline, color: Colors.redAccent, size: 36),
                              const SizedBox(height: 10),
                              Text(_errorMessage!, style: TextStyle(color: textSecondary)),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: _loadPayments,
                                style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                                child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                              ),
                            ],
                          ),
                        )
                      : _payments.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.payments_outlined, size: 48, color: textMuted.withValues(alpha: 0.3)),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No se encontraron pagos registrados.',
                                    style: TextStyle(color: textMuted, fontSize: 14),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              itemCount: _payments.length,
                              separatorBuilder: (context, index) => const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final p = _payments[index];
                                return _buildPaymentTile(p, cardBg, surfaceBorder, primaryColor, textPrimary, textSecondary, textMuted);
                              },
                            ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo Pago'),
        onPressed: _openNewPaymentModal,
      ),
    );
  }

  Widget _buildPaymentTile(
    PaymentModel p,
    Color cardBg,
    Color surfaceBorder,
    Color primaryColor,
    Color textPrimary,
    Color textSecondary,
    Color textMuted,
  ) {
    IconData methodIcon = Icons.payments_outlined;
    Color methodColor = primaryColor;

    if (p.paymentMethod == 'YAPE') {
      methodIcon = Icons.phone_android;
      methodColor = const Color(0xFF7B2CBF);
    } else if (p.paymentMethod == 'PLIN') {
      methodIcon = Icons.send_to_mobile;
      methodColor = const Color(0xFF00B4D8);
    } else if (p.paymentMethod == 'TARJETA') {
      methodIcon = Icons.credit_card;
      methodColor = const Color(0xFF2A9D8F);
    } else if (p.paymentMethod == 'EFECTIVO') {
      methodIcon = Icons.attach_money;
      methodColor = const Color(0xFFE76F51);
    }

    return InkWell(
      onTap: () => _viewReceipt(p),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: surfaceBorder),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: methodColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(methodIcon, color: methodColor, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        p.receiptNumber,
                        style: TextStyle(color: textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.greenAccent.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'PAGADO',
                          style: TextStyle(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${p.paymentMethod} ${p.referenceCode != null ? '• ${p.referenceCode}' : ''}',
                    style: TextStyle(color: textSecondary, fontSize: 12),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    p.paymentDate,
                    style: TextStyle(color: textMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'S/. ${p.amount.toStringAsFixed(2)}',
                  style: TextStyle(
                    color: primaryColor,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.remove_red_eye_outlined, size: 12, color: textMuted),
                    const SizedBox(width: 4),
                    Text(
                      'Recibo',
                      style: TextStyle(color: textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
