import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../data/finance_repository.dart';
import 'o075_payment_receipt_modal.dart';

class O073PaymentRegistrationModal extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? orderId;
  final double? defaultAmount;
  final FinanceRepository? repository;

  const O073PaymentRegistrationModal({
    super.key,
    required this.patientId,
    this.patientName = 'Paciente',
    this.orderId,
    this.defaultAmount,
    this.repository,
  });

  static Future<PaymentModel?> show(
    BuildContext context, {
    required String patientId,
    String patientName = 'Paciente',
    String? orderId,
    double? defaultAmount,
    FinanceRepository? repository,
  }) {
    return showModalBottomSheet<PaymentModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => O073PaymentRegistrationModal(
        patientId: patientId,
        patientName: patientName,
        orderId: orderId,
        defaultAmount: defaultAmount,
        repository: repository,
      ),
    );
  }

  @override
  State<O073PaymentRegistrationModal> createState() => _O073PaymentRegistrationModalState();
}

class _O073PaymentRegistrationModalState extends State<O073PaymentRegistrationModal> {
  late final FinanceRepository _repo;
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountController;
  final _refCodeController = TextEditingController();
  final _notesController = TextEditingController();

  String _selectedMethod = 'YAPE';
  bool _isLoading = false;
  String? _errorMessage;

  final List<Map<String, dynamic>> _paymentMethods = [
    {'id': 'YAPE', 'label': 'Yape', 'icon': Icons.phone_android, 'color': Color(0xFF7B2CBF)},
    {'id': 'PLIN', 'label': 'Plin', 'icon': Icons.send_to_mobile, 'color': Color(0xFF00B4D8)},
    {'id': 'TARJETA', 'label': 'Tarjeta', 'icon': Icons.credit_card, 'color': Color(0xFF2A9D8F)},
    {'id': 'EFECTIVO', 'label': 'Efectivo', 'icon': Icons.attach_money, 'color': Color(0xFFE76F51)},
    {'id': 'TRANSFERENCIA', 'label': 'Transf.', 'icon': Icons.account_balance, 'color': Color(0xFF457B9D)},
  ];

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? FinanceRepository();
    final initialAmt = widget.defaultAmount != null && widget.defaultAmount! > 0
        ? widget.defaultAmount!.toStringAsFixed(2)
        : '';
    _amountController = TextEditingController(text: initialAmt);
  }

  @override
  void dispose() {
    _amountController.dispose();
    _refCodeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submitPayment() async {
    if (!_formKey.currentState!.validate()) return;

    final numVal = double.tryParse(_amountController.text.trim());
    if (numVal == null || numVal <= 0) {
      setState(() => _errorMessage = 'El monto debe ser mayor a 0');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final payment = await _repo.recordPayment(
        patientId: widget.patientId,
        patientName: widget.patientName,
        orderId: widget.orderId,
        amount: numVal,
        paymentMethod: _selectedMethod,
        referenceCode: _refCodeController.text.trim().isNotEmpty
            ? _refCodeController.text.trim()
            : null,
        notes: _notesController.text.trim().isNotEmpty
            ? _notesController.text.trim()
            : null,
      );

      if (mounted) {
        // Cargar recibo formal para mostrar confirmación
        final receipt = await _repo.getPaymentReceipt(payment.id);
        if (mounted) {
          Navigator.of(context).pop(payment);
          O075PaymentReceiptModal.show(context, receipt);
        }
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

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    const primaryColor = Color(0xFF00B4D8);
    final bg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final cardBg = isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9);
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1);
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final textHint = isDark ? Colors.white38 : const Color(0xFF94A3B8);

    final viewInsets = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: 20 + viewInsets,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.point_of_sale, color: primaryColor, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Registrar Pago de Paciente',
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Paciente: ${widget.patientName}',
                          style: TextStyle(
                            color: textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              if (_errorMessage != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),

              // Selector de Método de Pago
              Text(
                'Método de Pago *',
                style: TextStyle(color: textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _paymentMethods.length,
                  separatorBuilder: (context, index) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final m = _paymentMethods[index];
                    final isSelected = _selectedMethod == m['id'];
                    final mColor = m['color'] as Color;

                    return InkWell(
                      onTap: () => setState(() => _selectedMethod = m['id'] as String),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isSelected ? mColor.withValues(alpha: 0.25) : cardBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected ? mColor : surfaceBorder,
                            width: isSelected ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(m['icon'] as IconData, size: 18, color: isSelected ? mColor : textSecondary),
                            const SizedBox(width: 6),
                            Text(
                              m['label'] as String,
                              style: TextStyle(
                                color: isSelected ? (isDark ? Colors.white : primaryColor) : textSecondary,
                                fontSize: 13,
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),

              // Campo Monto
              Text(
                'Monto Recibido (S/.) *',
                style: TextStyle(color: textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
                ],
                style: TextStyle(color: textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  prefixText: 'S/. ',
                  prefixStyle: const TextStyle(color: primaryColor, fontWeight: FontWeight.bold, fontSize: 18),
                  hintText: '0.00',
                  hintStyle: TextStyle(color: textHint),
                  filled: true,
                  fillColor: cardBg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: surfaceBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: primaryColor, width: 1.5),
                  ),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'El monto es obligatorio';
                  }
                  final numVal = double.tryParse(val.trim());
                  if (numVal == null || numVal <= 0) {
                    return 'Ingrese un monto válido mayor a 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // N° de Operación / Referencia
              Text(
                'N° de Operación o Voucher (Opcional)',
                style: TextStyle(color: textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _refCodeController,
                style: TextStyle(color: textPrimary),
                decoration: InputDecoration(
                  hintText: 'Ej. 987654 / POS-0123',
                  hintStyle: TextStyle(color: textHint),
                  filled: true,
                  fillColor: cardBg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: surfaceBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: primaryColor, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Notas / Observaciones
              Text(
                'Notas u Observaciones (Opcional)',
                style: TextStyle(color: textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                style: TextStyle(color: textPrimary),
                decoration: InputDecoration(
                  hintText: 'Ej. Pago parcial por curación, saldo restante en próxima cita.',
                  hintStyle: TextStyle(color: textHint),
                  filled: true,
                  fillColor: cardBg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: surfaceBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: primaryColor, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Botón Registrar Pago
              ElevatedButton(
                onPressed: _isLoading ? null : _submitPayment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 2,
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text(
                        'Registrar Pago y Emitir Recibo',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
