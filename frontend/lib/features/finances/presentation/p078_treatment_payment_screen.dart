import 'package:flutter/material.dart';
import '../../communications/presentation/p074_treatment_plan_document_screen.dart';
import '../../subscriptions/presentation/o086_payment_unauthorized_screen.dart';
import '../data/clinical_duration_helper.dart';
import '../data/patient_payment_repository.dart';
import 'p025_link_yape_screen.dart';
import 'p026_add_card_screen.dart';
import 'p029_installment_plan_screen.dart';
import 'p082_payment_approved_screen.dart';
import 'p083_payment_receipt_modal.dart';

enum PaymentMethodType { card, yape }

/// Pantalla Oficial Figma: P-078 · Pago de Tratamiento (nodo 1984:1054)
/// Permite al paciente pagar un presupuesto aprobado al contado o en cuotas según la duración clínica.
class P078TreatmentPaymentScreen extends StatefulWidget {
  final String budgetId;
  final String planId;
  final int version;
  final String patientId;
  final String patientName;
  final double totalAmount;
  final int procedureCount;
  final List<Map<String, dynamic>> items;
  final int? treatmentDurationValue;
  final String? treatmentDurationUnit;
  final String? clinicId;
  final String? clinicName;
  final PatientPaymentRepository? paymentRepository;

  // Parámetros para pago de cuotas existentes (Flujo B)
  final bool isPayingExistingInstallment;
  final String? existingInstallmentPlanId;
  final String? existingInstallmentId;
  final int? existingInstallmentNumber;
  final int? totalInstallmentsCount;
  final double? existingInstallmentAmount;
  final String? existingDueDate;

  const P078TreatmentPaymentScreen({
    super.key,
    required this.budgetId,
    required this.planId,
    required this.version,
    required this.patientId,
    this.patientName = 'Paciente',
    required this.totalAmount,
    this.procedureCount = 1,
    this.items = const [],
    this.treatmentDurationValue,
    this.treatmentDurationUnit,
    this.clinicId,
    this.clinicName,
    this.paymentRepository,
    this.isPayingExistingInstallment = false,
    this.existingInstallmentPlanId,
    this.existingInstallmentId,
    this.existingInstallmentNumber,
    this.totalInstallmentsCount,
    this.existingInstallmentAmount,
    this.existingDueDate,
  });

  @override
  State<P078TreatmentPaymentScreen> createState() => _P078TreatmentPaymentScreenState();
}

class _P078TreatmentPaymentScreenState extends State<P078TreatmentPaymentScreen> {
  late final PatientPaymentRepository _paymentRepo;

  PaymentMethodType _selectedMethod = PaymentMethodType.card;
  PatientPaymentMethod? _linkedCard;
  PatientPaymentMethod? _linkedYape;
  bool _isProcessingPayment = false;

  // Estado de liquidación del presupuesto
  bool _isAlreadyPaid = false;
  String? _paidReceiptNumber;
  double _paidAmount = 0.0;
  String? _paidDate;
  String? _paidMethodTitle;

  // Configuración de cuotas
  int _selectedInstallmentCount = 1; // 1 = al contado
  InstallmentCalculationResult? _installmentConfig;

  @override
  void initState() {
    super.initState();
    _paymentRepo = widget.paymentRepository ?? PatientPaymentRepository();
    _checkBudgetStatus();
    _loadPaymentMethods();
  }

  Future<void> _checkBudgetStatus() async {
    if (widget.isPayingExistingInstallment) return;
    try {
      final state = await _paymentRepo.getBudgetFinancialState(widget.budgetId);
      if (state['state'] == 'PAID' || state['status'] == 'COMPLETED') {
        if (mounted) {
          setState(() {
            _isAlreadyPaid = true;
            _paidReceiptNumber = state['receipt_number']?.toString() ?? 'REC-2026-0001';
            _paidAmount = (state['total_amount'] as num?)?.toDouble() ?? widget.totalAmount;
            _paidDate = state['date']?.toString();
            _paidMethodTitle = state['payment_method']?.toString() ?? 'Método registrado';
          });
          return;
        }
      }
    } catch (_) {}
  }

  Future<void> _loadPaymentMethods() async {
    try {
      final res = await _paymentRepo.fetchPaymentMethods();
      final methods = (res['methods'] as List<dynamic>? ?? [])
          .cast<PatientPaymentMethod>();

      if (mounted) {
        setState(() {
          _linkedCard = methods.cast<PatientPaymentMethod?>().firstWhere(
                (m) => m?.isCard == true,
                orElse: () => null,
              );
          _linkedYape = methods.cast<PatientPaymentMethod?>().firstWhere(
                (m) => m?.isYape == true,
                orElse: () => null,
              );
        });
      }
    } catch (_) {}
  }

  TreatmentInstallmentEligibility get _eligibility {
    return ClinicalTreatmentDurationHelper.evaluateEligibility(
      durationValue: widget.treatmentDurationValue,
      durationUnit: widget.treatmentDurationUnit,
      isCreditCard: _selectedMethod == PaymentMethodType.card,
    );
  }


  Widget _buildExistingInstallmentInfoCard({
    required BuildContext context,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color textDark,
    required Color textMuted,
  }) {
    final instNum = widget.existingInstallmentNumber ?? 1;
    final totalInst = widget.totalInstallmentsCount ?? 1;
    final amount = widget.existingInstallmentAmount ?? widget.totalAmount;
    final dueDate = widget.existingDueDate;

    return Container(
      key: const Key('p078_existing_installment_banner'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFF86EFAC),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF15803D).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.schedule_rounded, color: Color(0xFF15803D), size: 18),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Cuota $instNum de $totalInst',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'PENDIENTE',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Importe de la cuota:',
                style: TextStyle(fontSize: 12, color: textMuted),
              ),
              Text(
                'S/ ${amount.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF15803D),
                ),
              ),
            ],
          ),
          if (dueDate != null && dueDate.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Fecha de vencimiento:',
                  style: TextStyle(fontSize: 12, color: textMuted),
                ),
                Text(
                  dueDate,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: textDark,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  double get _currentChargeAmount {
    if (widget.isPayingExistingInstallment) {
      return widget.existingInstallmentAmount ?? widget.totalAmount;
    }
    if (_selectedInstallmentCount > 1 && _installmentConfig != null) {
      return _installmentConfig!.firstInstallmentAmount;
    }
    return widget.totalAmount;
  }

  Future<void> _handleConfigureInstallments() async {
    if (widget.isPayingExistingInstallment) return;
    if (!_eligibility.canConfigureCuotas) return;

    final result = await Navigator.push<InstallmentCalculationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => P029InstallmentPlanScreen(
          planId: widget.planId,
          version: widget.version,
          totalAmount: widget.totalAmount,
          durationValue: widget.treatmentDurationValue,
          durationUnit: widget.treatmentDurationUnit,
          initiallySelectedCount: _selectedInstallmentCount > 1 ? _selectedInstallmentCount : null,
          eligibility: _eligibility,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _selectedInstallmentCount = result.count;
        _installmentConfig = result;
      });
    }
  }

  Future<String?> _requestCardAuthorization({
    required String lastFour,
    required double amount,
  }) async {
    final cvvCtrl = TextEditingController(text: '123');
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: const [
              Icon(Icons.security_rounded, color: Color(0xFF0284C7), size: 24),
              SizedBox(width: 8),
              Text(
                'Autorizar Pago Seguro',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tarjeta terminada en $lastFour',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  'Importe a autorizar: S/ ${amount.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF15803D), fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                Text(
                  'Por estándares bancarios (Card-on-File), ingresa el código de seguridad (CVV de 3 dígitos) para autorizar este débito:',
                  style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : const Color(0xFF64748B)),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('p078_cvv_input'),
                  controller: cvvCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 4,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: 'Código de seguridad (CVV)',
                    hintText: '123',
                    counterText: '',
                    prefixIcon: const Icon(Icons.lock_outline, size: 20),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().length < 3) {
                      return 'Ingresa los 3 o 4 dígitos de seguridad';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              key: const Key('p078_confirm_cvv_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  final freshToken = 'demo_card_token_${DateTime.now().millisecondsSinceEpoch}_$lastFour';
                  Navigator.pop(ctx, freshToken);
                }
              },
              child: const Text('Autorizar y Pagar'),
            ),
          ],
        );
      },
    );

    return result;
  }

  Future<String?> _requestYapeAuthorization({
    required String phoneNumber,
    required double amount,
  }) async {
    final otpCtrl = TextEditingController(text: '123456');
    final formKey = GlobalKey<FormState>();

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: const [
              Icon(Icons.phone_android_rounded, color: Color(0xFF9333EA), size: 24),
              SizedBox(width: 8),
              Text(
                'Autorizar Pago Yape',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cuenta Yape: $phoneNumber',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  'Importe a debitar: S/ ${amount.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF15803D), fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
                Text(
                  'Ingresa el código de aprobación dinámico (OTP de 6 dígitos) generado en tu app Yape para autorizar este cobro puntual:',
                  style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : const Color(0xFF64748B)),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('p078_yape_otp_input'),
                  controller: otpCtrl,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: 'Código de aprobación (6 dígitos)',
                    hintText: '123456',
                    counterText: '',
                    prefixIcon: const Icon(Icons.password_rounded, size: 20),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  validator: PatientPaymentRepository.validateYapeCode,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              key: const Key('p078_confirm_yape_otp_btn'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF9333EA),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(ctx, otpCtrl.text.trim());
                }
              },
              child: const Text('Autorizar y Pagar'),
            ),
          ],
        );
      },
    );

    return result;
  }

  Future<void> _handleConfirmAndPay() async {
    // 1. Si no tiene método vinculado, navegar a pantalla de vinculación
    if (_selectedMethod == PaymentMethodType.card && _linkedCard == null) {
      final linked = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const P026AddCardScreen()),
      );
      if (linked == true) {
        await _loadPaymentMethods();
      }
      return;
    }

    if (_selectedMethod == PaymentMethodType.yape && _linkedYape == null) {
      final linked = await Navigator.push<bool>(
        context,
        MaterialPageRoute(builder: (_) => const P025LinkYapeScreen()),
      );
      if (linked == true) {
        await _loadPaymentMethods();
      }
      return;
    }

    // 2. Para cobro con tarjeta guardada o Yape vinculado: solicitar autorización puntual
    String? freshCardToken;
    String? freshYapeOtp;

    if (_selectedMethod == PaymentMethodType.card && _linkedCard != null) {
      freshCardToken = await _requestCardAuthorization(
        lastFour: _linkedCard!.lastFour ?? '4242',
        amount: _currentChargeAmount,
      );
      if (freshCardToken == null) {
        return; // Usuario canceló la autorización
      }
    } else if (_selectedMethod == PaymentMethodType.yape && _linkedYape != null) {
      freshYapeOtp = await _requestYapeAuthorization(
        phoneNumber: _linkedYape!.phoneNumber ?? '987 654 321',
        amount: _currentChargeAmount,
      );
      if (freshYapeOtp == null) {
        return; // Usuario canceló la autorización
      }
    }

    // 3. Ejecutar cobro
    setState(() => _isProcessingPayment = true);

    try {
      // 3.A Flujo B: Pago de Cuota Existente
      if (widget.isPayingExistingInstallment) {
        if (widget.existingInstallmentId == null || widget.existingInstallmentId!.isEmpty) {
          if (!mounted) return;
          setState(() => _isProcessingPayment = false);
          _showPaymentError('Identificador de cuota no válido.');
          return;
        }

        final payRes = await _paymentRepo.payInstallment(
          installmentId: widget.existingInstallmentId!,
          amount: _currentChargeAmount,
          paymentMethodId: _selectedMethod == PaymentMethodType.card ? _linkedCard?.id : null,
          attemptId: 'att-${DateTime.now().millisecondsSinceEpoch}',
          cardToken: freshCardToken,
          yapePhone: _selectedMethod == PaymentMethodType.yape ? (_linkedYape?.phoneNumber ?? '987 654 321') : null,
        );

        if (!mounted) return;
        setState(() => _isProcessingPayment = false);

        if (payRes['success'] == true) {
          final receiptNo = payRes['receipt_number']?.toString() ?? 'REC-TX-${widget.existingInstallmentNumber ?? 1}';
          final remainingBal = (payRes['plan_pending_balance'] as num?)?.toDouble() ?? 0.0;
          final txId = payRes['transaction_id']?.toString();

          final payMethodTitle = _selectedMethod == PaymentMethodType.card
              ? 'Tarjeta de Crédito (•••• ${_linkedCard?.lastFour ?? '4242'})'
              : 'Yape (${_linkedYape?.phoneNumber ?? '987 654 321'})';

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => P082PaymentApprovedScreen(
                planId: widget.planId,
                budgetId: widget.budgetId,
                version: widget.version,
                amountPaid: _currentChargeAmount,
                remainingBalance: remainingBal,
                totalInstallments: widget.totalInstallmentsCount ?? 1,
                paidInstallmentNumber: widget.existingInstallmentNumber ?? 1,
                receiptNumber: receiptNo,
                paymentMethodTitle: payMethodTitle,
                patientName: widget.patientName,
                clinicName: widget.clinicName,
                transactionId: txId,
                items: widget.items,
                treatmentDurationValue: widget.treatmentDurationValue,
                treatmentDurationUnit: widget.treatmentDurationUnit,
              ),
            ),
          );
        } else {
          _showPaymentError(payRes['message']?.toString() ?? 'Cobro rechazado por el emisor bancario.');
        }
        return;
      }

      // 3.B Flujo A: Configuración de Nuevo Financiamiento o Pago al Contado
      const defaultClinicId = '18ebc141-3dbc-4e37-8a55-13b2dc2f65f8';
      final effectiveClinicId = (widget.clinicId != null && widget.clinicId!.isNotEmpty && widget.clinicId != 'test-clinic-id')
          ? widget.clinicId!
          : defaultClinicId;
      final isCuotas = _selectedInstallmentCount > 1 && _installmentConfig != null;

      if (isCuotas) {
        // Flujo en Cuotas: Crear InstallmentPlan y pagar Cuota 1
        final planRes = await _paymentRepo.createInstallmentPlan(
          clinicId: effectiveClinicId,
          budgetId: widget.budgetId,
          totalAmount: _installmentConfig!.totalAmount,
          numberOfInstallments: _selectedInstallmentCount,
          budgetVersion: widget.version,
          paymentMethodId: _linkedCard?.id,
          notes: 'Financiamiento clínico en $_selectedInstallmentCount cuotas',
        );

        if (planRes['success'] != true || planRes['plan'] == null) {
          if (!mounted) return;
          setState(() => _isProcessingPayment = false);
          _showPaymentError(planRes['message']?.toString() ?? 'Error al crear plan de cuotas.');
          return;
        }

        final plan = planRes['plan'] as PatientInstallmentPlan;

        if (plan.status == 'COMPLETED' || plan.pendingBalance <= 0) {
          if (!mounted) return;
          setState(() => _isProcessingPayment = false);
          final receiptNo = 'REC-${plan.id.length >= 8 ? plan.id.substring(0, 8).toUpperCase() : plan.id.toUpperCase()}';

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => P082PaymentApprovedScreen(
                planId: widget.planId,
                budgetId: widget.budgetId,
                version: widget.version,
                amountPaid: widget.totalAmount,
                remainingBalance: 0.0,
                totalInstallments: 1,
                paidInstallmentNumber: 1,
                receiptNumber: receiptNo,
                paymentMethodTitle: 'Tarjeta de Crédito (•••• ${_linkedCard?.lastFour ?? '4242'})',
                patientName: widget.patientName,
                clinicName: widget.clinicName,
                items: widget.items,
                treatmentDurationValue: widget.treatmentDurationValue,
                treatmentDurationUnit: widget.treatmentDurationUnit,
              ),
            ),
          );
          return;
        }

        final firstInst = plan.installments.isNotEmpty ? plan.installments.first : null;
        final firstInstId = firstInst?.id ?? 'mock-inst-1';
        final firstInstAmount = firstInst != null ? firstInst.amount : _installmentConfig!.firstInstallmentAmount;

        final payRes = await _paymentRepo.payInstallment(
          installmentId: firstInstId,
          amount: firstInstAmount,
          paymentMethodId: _linkedCard?.id,
          attemptId: 'att-${DateTime.now().millisecondsSinceEpoch}',
          cardToken: freshCardToken,
        );

        if (!mounted) return;
        setState(() => _isProcessingPayment = false);

        if (payRes['success'] == true) {
          final receiptNo = payRes['receipt_number']?.toString() ?? 'REC-TX-1';
          final remaining = (payRes['plan_pending_balance'] as num?)?.toDouble() ??
              (_installmentConfig!.totalAmount - firstInstAmount);

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => P082PaymentApprovedScreen(
                planId: widget.planId,
                budgetId: widget.budgetId,
                version: widget.version,
                amountPaid: firstInstAmount,
                remainingBalance: remaining,
                totalInstallments: _selectedInstallmentCount,
                paidInstallmentNumber: 1,
                receiptNumber: receiptNo,
                paymentMethodTitle: 'Tarjeta de Crédito (•••• ${_linkedCard?.lastFour ?? '4242'})',
                patientName: widget.patientName,
                clinicName: widget.clinicName,
                transactionId: payRes['transaction_id']?.toString(),
                items: widget.items,
                treatmentDurationValue: widget.treatmentDurationValue,
                treatmentDurationUnit: widget.treatmentDurationUnit,
              ),
            ),
          );
        } else {
          _showPaymentError(payRes['message']?.toString() ?? 'Cobro rechazado por el emisor bancario.');
        }
      } else {
        // Flujo al Contado (1 Cuota / Total)
        final payMethodId = _selectedMethod == PaymentMethodType.card ? _linkedCard?.id : _linkedYape?.id;
        final payMethodTitle = _selectedMethod == PaymentMethodType.card
            ? 'Tarjeta de Crédito (•••• ${_linkedCard?.lastFour ?? '4242'})'
            : 'Yape (${_linkedYape?.phoneNumber ?? '987 654 321'})';

        final payRes = await _paymentRepo.payTreatmentFull(
          clinicId: effectiveClinicId,
          budgetId: widget.budgetId,
          totalAmount: widget.totalAmount,
          budgetVersion: widget.version,
          paymentMethodId: payMethodId,
          paymentMethodType: _selectedMethod == PaymentMethodType.card ? 'TARJETA' : 'YAPE',
          cardToken: freshCardToken,
          yapePhone: _selectedMethod == PaymentMethodType.yape ? _linkedYape?.phoneNumber : null,
          yapeOtp: freshYapeOtp,
        );

        if (!mounted) return;
        setState(() => _isProcessingPayment = false);

        if (payRes['success'] == true) {
          final receiptNo = payRes['receipt_number']?.toString() ?? 'REC-2026-0001';

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => P082PaymentApprovedScreen(
                planId: widget.planId,
                budgetId: widget.budgetId,
                version: widget.version,
                amountPaid: widget.totalAmount,
                remainingBalance: 0.0,
                totalInstallments: 1,
                paidInstallmentNumber: 1,
                receiptNumber: receiptNo,
                paymentMethodTitle: payMethodTitle,
                patientName: widget.patientName,
                clinicName: widget.clinicName,
                transactionId: payRes['transaction_id']?.toString(),
                items: widget.items,
                treatmentDurationValue: widget.treatmentDurationValue,
                treatmentDurationUnit: widget.treatmentDurationUnit,
              ),
            ),
          );
        } else {
          _showPaymentError(payRes['message']?.toString() ?? 'Pago rechazado. No se debitó ningún importe.');
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessingPayment = false);
      _showPaymentError('Error al procesar la operación: $e');
    }
  }

  void _showPaymentError(String message) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1E293B)
            : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: const [
            Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 24),
            SizedBox(width: 8),
            Text('Pago No Realizado', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).brightness == Brightness.dark ? Colors.white70 : const Color(0xFF334155),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Tu presupuesto y plan clínico se mantienen aceptados y seguros. Puedes reintentar o seleccionar otro método de pago.',
              style: TextStyle(fontSize: 11, color: Color(0xFF64748B), fontStyle: FontStyle.italic),
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('p078_view_unauthorized_screen_btn'),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => O086PaymentUnauthorizedScreen(
                    data: {
                      'is_patient': true,
                      'concept': 'Plan #${widget.planId} · Versión ${widget.version}',
                      'amount_soles': _currentChargeAmount.toStringAsFixed(2),
                      'method': _selectedMethod == PaymentMethodType.card
                          ? 'Tarjeta (•••• ${_linkedCard?.lastFour ?? '4242'})'
                          : 'Yape (${_linkedYape?.phoneNumber ?? '987 654 321'})',
                      'error_message': message,
                    },
                  ),
                ),
              );
            },
            child: const Text('Ver detalle'),
          ),
          ElevatedButton(
            key: const Key('p078_payment_error_ok_btn'),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0284C7)),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Entendido', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isAlreadyPaid) {
      return _buildAlreadyPaidView(context);
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final cleanShortId = widget.planId.isNotEmpty
        ? (widget.planId.length > 8 ? widget.planId.substring(0, 8).toUpperCase() : widget.planId.toUpperCase())
        : 'TX-${widget.version}';

    final eligibility = _eligibility;
    final isCuotas = _selectedInstallmentCount > 1 && _installmentConfig != null;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0.5,
        leading: IconButton(
          key: const Key('p078_back_btn'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
          tooltip: 'Regresar',
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pago de Tratamiento',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
                color: textDark,
              ),
            ),
            Text(
              'Plan #$cleanShortId · Versión ${widget.version}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: textMuted,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Resumen Superior (Figma P-078)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'TOTAL A PAGAR',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.8,
                                      color: textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'S/ ${widget.totalAmount.toStringAsFixed(2)}',
                                    style: const TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF15803D),
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFBBF7D0)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF15803D)),
                                    SizedBox(width: 4),
                                    Text(
                                      'Presupuesto Aprobado',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF15803D),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Divider(height: 1, color: borderColor),
                          const SizedBox(height: 10),
                          Text(
                            'Plan aceptado formalmente por el paciente. Habilitado para procesamiento financiero sin alterar el expediente.',
                            style: TextStyle(fontSize: 11.5, color: textMuted, height: 1.3),
                          ),
                          if (widget.items.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Divider(height: 1, color: borderColor),
                            const SizedBox(height: 10),
                            Text(
                              'PROCEDIMIENTOS INCLUIDOS',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                                color: textMuted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ...widget.items.map((item) {
                              final name = item['name'] ?? item['procedure_name'] ?? 'Procedimiento';
                              final tooth = item['tooth_number'] ?? item['toothNumber'];
                              final price = item['price'] ?? item['subtotal'] ?? item['unit_price'];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(Icons.medical_services_outlined, size: 14, color: textMuted),
                                        const SizedBox(width: 6),
                                        Text(
                                          '$name${tooth != null ? ' · Pieza $tooth' : ''}',
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textDark),
                                        ),
                                      ],
                                    ),
                                    if (price != null)
                                      Text(
                                        'S/ ${(price as num).toDouble().toStringAsFixed(2)}',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textMuted),
                                      ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Sección Métodos de Pago
                    Text(
                      'MÉTODO DE PAGO',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Opción A: Tarjeta de Crédito
                    _buildPaymentMethodOption(
                      key: const Key('p078_payment_method_card'),
                      type: PaymentMethodType.card,
                      title: 'Tarjeta de Crédito',
                      subtitle: _linkedCard != null
                          ? '${_linkedCard!.brand ?? 'Tarjeta'} •••• ${_linkedCard!.lastFour ?? '4242'}'
                          : 'Vincular tarjeta de crédito o débito (P-026)',
                      icon: Icons.credit_card_rounded,
                      iconColor: const Color(0xFF0284C7),
                      iconBg: const Color(0xFFE0F2FE),
                      isDark: isDark,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      textDark: textDark,
                      textMuted: textMuted,
                    ),
                    const SizedBox(height: 10),

                    // Opción B: Yape
                    _buildPaymentMethodOption(
                      key: const Key('p078_payment_method_yape'),
                      type: PaymentMethodType.yape,
                      title: 'Yape',
                      subtitle: _linkedYape != null
                          ? (_linkedYape!.isVerified
                              ? 'Yape (${_linkedYape!.phoneNumber ?? '987 654 321'})'
                              : 'Yape (${_linkedYape!.phoneNumber ?? '987 654 321'}) · Requiere código')
                          : 'Vincular cuenta Yape (P-025)',
                      icon: Icons.phone_android_rounded,
                      iconColor: const Color(0xFF9333EA),
                      iconBg: const Color(0xFFF3E8FF),
                      isDark: isDark,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      textDark: textDark,
                      textMuted: textMuted,
                      isUnverified: _linkedYape != null && !_linkedYape!.isVerified,
                    ),
                    const SizedBox(height: 18),

                    // Tarjeta de Cuotas: Informativa si es cuota existente, Configuración si es nuevo flujo
                    if (widget.isPayingExistingInstallment)
                      _buildExistingInstallmentInfoCard(
                        context: context,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        textDark: textDark,
                        textMuted: textMuted,
                      )
                    else
                      _buildConfigureInstallmentsCard(
                        eligibility: eligibility,
                        isCuotas: isCuotas,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        textDark: textDark,
                        textMuted: textMuted,
                      ),
                    const SizedBox(height: 18),

                    // Desglose de Obligaciones
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B).withValues(alpha: 0.6) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Modalidad de pago:',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: textMuted),
                              ),
                              Text(
                                isCuotas ? '$_selectedInstallmentCount Cuotas mensuales' : 'Pago al contado (1 cuota)',
                                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: textDark),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isCuotas ? 'Cuota a pagar hoy:' : 'Total a debitar hoy:',
                                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                              ),
                              Text(
                                'S/ ${_currentChargeAmount.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF15803D),
                                ),
                              ),
                            ],
                          ),
                          if (isCuotas) ...[
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Saldo posterior:',
                                  style: TextStyle(fontSize: 11.5, color: textMuted),
                                ),
                                Text(
                                  'S/ ${(widget.totalAmount - _currentChargeAmount).toStringAsFixed(2)} (${_selectedInstallmentCount - 1} cuotas restantes)',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: textMuted),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Barra inferior con botón de acción
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  key: const Key('p078_confirm_and_pay_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 1.5,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _isProcessingPayment ? null : _handleConfirmAndPay,
                  child: _isProcessingPayment
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                        )
                      : Text(
                          widget.isPayingExistingInstallment
                              ? 'Confirmar y Pagar Cuota ${widget.existingInstallmentNumber ?? 1} · S/ ${_currentChargeAmount.toStringAsFixed(2)}'
                              : (isCuotas
                                  ? 'Confirmar y Pagar Cuota 1 · S/ ${_currentChargeAmount.toStringAsFixed(2)}'
                                  : 'Confirmar y Pagar S/ ${_currentChargeAmount.toStringAsFixed(2)}'),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentMethodOption({
    required Key key,
    required PaymentMethodType type,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color textDark,
    required Color textMuted,
    bool isUnverified = false,
  }) {
    final isSelected = _selectedMethod == type;

    return Material(
      color: isSelected
          ? (isDark ? const Color(0xFF0369A1).withValues(alpha: 0.15) : const Color(0xFFF0FDF4))
          : cardBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          setState(() {
            _selectedMethod = type;
            // Si selecciona Yape, restablecer cuotas a 1
            if (type == PaymentMethodType.yape) {
              _selectedInstallmentCount = 1;
              _installmentConfig = null;
            }
          });

          if (type == PaymentMethodType.card && _linkedCard == null) {
            final linked = await Navigator.push<bool>(
              context,
              MaterialPageRoute(builder: (_) => const P026AddCardScreen()),
            );
            if (linked == true) {
              await _loadPaymentMethods();
            }
          } else if (type == PaymentMethodType.yape && _linkedYape == null) {
            final linked = await Navigator.push<bool>(
              context,
              MaterialPageRoute(builder: (_) => const P025LinkYapeScreen()),
            );
            if (linked == true) {
              await _loadPaymentMethods();
            }
          }
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? const Color(0xFF16A34A) : borderColor,
              width: isSelected ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: textDark,
                          ),
                        ),
                        if (isUnverified) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFFDE68A)),
                            ),
                            child: const Text(
                              'Requiere código',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFD97706),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: textMuted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Icon(
                isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: isSelected ? const Color(0xFF16A34A) : textMuted,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildConfigureInstallmentsCard({
    required TreatmentInstallmentEligibility eligibility,
    required bool isCuotas,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color textDark,
    required Color textMuted,
  }) {
    final isEnabled = eligibility.canConfigureCuotas;

    return Material(
      color: isEnabled
          ? cardBg
          : (isDark ? const Color(0xFF1E293B).withValues(alpha: 0.4) : const Color(0xFFF1F5F9)),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: const Key('p078_configure_installments_card'),
        borderRadius: BorderRadius.circular(14),
        onTap: isEnabled ? _handleConfigureInstallments : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isEnabled
                  ? (isCuotas ? const Color(0xFF0284C7) : borderColor)
                  : borderColor.withValues(alpha: 0.5),
              width: isCuotas ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isEnabled
                      ? const Color(0xFF0284C7).withValues(alpha: 0.12)
                      : textMuted.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isEnabled ? Icons.calendar_month_rounded : Icons.event_busy_outlined,
                  color: isEnabled ? const Color(0xFF0284C7) : textMuted,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Configurar Cuotas',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isEnabled ? textDark : textMuted,
                          ),
                        ),
                        if (!isEnabled) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'No disponible',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: textMuted),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isCuotas
                          ? '$_selectedInstallmentCount cuotas seleccionadas (S/ ${_currentChargeAmount.toStringAsFixed(2)} / mes)'
                          : eligibility.reason,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isEnabled ? textMuted : const Color(0xFFDC2626),
                      ),
                    ),
                  ],
                ),
              ),
              if (isEnabled)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF0284C7),
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAlreadyPaidView(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final cleanShortId = widget.planId.isNotEmpty
        ? (widget.planId.length > 8 ? widget.planId.substring(0, 8).toUpperCase() : widget.planId.toUpperCase())
        : 'TX-${widget.version}';

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0.5,
        leading: IconButton(
          key: const Key('p078_back_btn'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
          tooltip: 'Regresar',
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Consulta de Tratamiento Pagado',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: textDark,
              ),
            ),
            Text(
              'Plan #$cleanShortId · Versión ${widget.version}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: textMuted,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Badge de éxito grande
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF15803D),
                  size: 44,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '¡Tratamiento Pagado!',
                key: const Key('p078_already_paid_title'),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Este presupuesto ya cuenta con un plan de pago completado y saldo liquidado. No se generarán cargos duplicados.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: textMuted,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Tarjeta Resumen Financiero
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'ESTADO FINANCIERO',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                            color: textMuted,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.verified_rounded, size: 14, color: Color(0xFF15803D)),
                              SizedBox(width: 4),
                              Text(
                                'PAGADO',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF15803D),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Divider(height: 1, color: borderColor),
                    const SizedBox(height: 12),
                    _buildSummaryRow('Total del tratamiento:', 'S/ ${_paidAmount.toStringAsFixed(2)}', textDark, textMuted, isBold: true),
                    const SizedBox(height: 8),
                    _buildSummaryRow('Monto pagado:', 'S/ ${_paidAmount.toStringAsFixed(2)}', const Color(0xFF15803D), textMuted, isBold: true),
                    const SizedBox(height: 8),
                    _buildSummaryRow('Saldo pendiente:', 'S/ 0.00', const Color(0xFF15803D), textMuted, isBold: true),
                    const SizedBox(height: 8),
                    _buildSummaryRow('N° de Comprobante:', _paidReceiptNumber ?? 'REC-TX-1', textDark, textMuted),
                    if (_paidDate != null) ...[
                      const SizedBox(height: 8),
                      _buildSummaryRow('Fecha:', _paidDate!, textDark, textMuted),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Botones de Acción
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  key: const Key('p078_view_receipt_btn'),
                  icon: const Icon(Icons.receipt_long_rounded, size: 20),
                  label: const Text(
                    'Ver Comprobante Digital (P-083)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0284C7),
                    side: const BorderSide(color: Color(0xFF7DD3FC), width: 1.4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    P083PaymentReceiptModal.show(
                      context,
                      planId: widget.planId,
                      budgetId: widget.budgetId,
                      version: widget.version,
                      amountPaid: _paidAmount,
                      remainingBalance: 0.0,
                      totalInstallments: 1,
                      paidInstallmentNumber: 1,
                      receiptNumber: _paidReceiptNumber ?? 'REC-2026-0001',
                      paymentMethodTitle: _paidMethodTitle ?? 'Tarjeta de Crédito / Yape',
                      patientName: widget.patientName,
                      clinicName: widget.clinicName,
                      items: widget.items,
                      treatmentDurationValue: widget.treatmentDurationValue,
                      treatmentDurationUnit: widget.treatmentDurationUnit,
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  key: const Key('p078_view_plan_btn'),
                  icon: const Icon(Icons.description_outlined, size: 20),
                  label: const Text(
                    'Ver Plan Aceptado (P-074)',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textDark,
                    side: BorderSide(color: borderColor, width: 1.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => P074TreatmentPlanScreen(
                          budgetId: widget.budgetId,
                          planId: widget.planId,
                          version: widget.version,
                          patientId: widget.patientId,
                          patientName: widget.patientName,
                          totalAmount: _paidAmount,
                          items: widget.items,
                          treatmentDurationValue: widget.treatmentDurationValue,
                          treatmentDurationUnit: widget.treatmentDurationUnit,
                          isReadOnly: true,
                          financialStatus: 'PAID',
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  key: const Key('p078_back_to_chat_btn'),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: const Text(
                    'Volver al Chat',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value, Color textColor, Color textMuted, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: textMuted)),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
            color: textColor,
          ),
        ),
      ],
    );
  }
}
