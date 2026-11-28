import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'p083_payment_receipt_modal.dart';

/// Pantalla Oficial Figma: P-082 · Pago Aprobado y P-083 · Comprobante Digital
/// Desplegada tras la confirmación exitosa del cobro en Culqi / pasarela o entorno de pruebas.
class P082PaymentApprovedScreen extends StatelessWidget {
  final String planId;
  final String? budgetId;
  final int version;
  final double amountPaid;
  final double remainingBalance;
  final int totalInstallments;
  final int paidInstallmentNumber;
  final String receiptNumber;
  final String paymentMethodTitle;
  final String? patientName;
  final String? clinicName;
  final String? transactionId;
  final List<Map<String, dynamic>> items;
  final int? treatmentDurationValue;
  final String? treatmentDurationUnit;

  const P082PaymentApprovedScreen({
    super.key,
    required this.planId,
    this.budgetId,
    required this.version,
    required this.amountPaid,
    required this.remainingBalance,
    this.totalInstallments = 1,
    this.paidInstallmentNumber = 1,
    required this.receiptNumber,
    required this.paymentMethodTitle,
    this.patientName = 'Paciente',
    this.clinicName = 'Clínica Dental DentiScan',
    this.transactionId,
    this.items = const [],
    this.treatmentDurationValue,
    this.treatmentDurationUnit,
  });

  bool get isSinglePayment => totalInstallments <= 1;

  void _navigateToHome(BuildContext context) {
    try {
      Navigator.of(context, rootNavigator: true).popUntil((route) => route.isFirst);
    } catch (_) {
      try {
        Navigator.of(context).popUntil((route) => route.isFirst);
      } catch (_) {}
    }

    try {
      context.go('/patient/dashboard?tab=0');
    } catch (_) {
      try {
        GoRouter.of(context).go('/patient/dashboard?tab=0');
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final cleanShortId = planId.isNotEmpty
        ? (planId.length > 8 ? planId.substring(0, 8).toUpperCase() : planId.toUpperCase())
        : 'TX-$version';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _navigateToHome(context);
        }
      },
      child: Scaffold(
        backgroundColor: bgColor,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        const SizedBox(height: 20),

                        // Icono de éxito con animación visual
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF86EFAC), width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF16A34A).withValues(alpha: 0.2),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.check_rounded,
                              size: 48,
                              color: Color(0xFF15803D),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),

                        Text(
                          '¡Pago Aprobado!',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: textDark,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Plan #$cleanShortId · Versión $version',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          ),
                        ),
                        const SizedBox(height: 22),

                        // Tarjeta de detalles del pago
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: borderColor),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(
                                child: Column(
                                  children: [
                                    Text(
                                      'IMPORTE ABONADO',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.8,
                                        color: textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'S/ ${amountPaid.toStringAsFixed(2)}',
                                      style: const TextStyle(
                                        fontSize: 26,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFF15803D),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDCFCE7),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        isSinglePayment ? 'PAGO AL CONTADO' : 'CUOTA $paidInstallmentNumber DE $totalInstallments',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF15803D),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              Divider(height: 1, color: borderColor),
                              const SizedBox(height: 14),

                              _buildDetailRow('Nº de Recibo / Comprobante', receiptNumber, textDark, textMuted),
                              const SizedBox(height: 10),
                              _buildDetailRow('Método de pago', paymentMethodTitle, textDark, textMuted),
                              const SizedBox(height: 10),
                              _buildDetailRow('Clínica receptora', clinicName ?? 'Clínica Dental DentiScan', textDark, textMuted),
                              const SizedBox(height: 10),

                              if (!isSinglePayment) ...[
                                _buildDetailRow('Cuotas restantes', '${totalInstallments - paidInstallmentNumber}', textDark, textMuted),
                                const SizedBox(height: 10),
                                _buildDetailRow(
                                  'Saldo pendiente',
                                  'S/ ${remainingBalance.toStringAsFixed(2)}',
                                  const Color(0xFFEA580C),
                                  textMuted,
                                  isBold: true,
                                ),
                                const SizedBox(height: 10),
                                _buildDetailRow('Próximo vencimiento', 'En 30 días calendario', textDark, textMuted),
                              ] else ...[
                                _buildDetailRow('Saldo restante', 'S/ 0.00 (Totalmente cancelado)', const Color(0xFF15803D), textMuted),
                              ],

                              if (transactionId != null) ...[
                                const SizedBox(height: 10),
                                _buildDetailRow('ID de transacción', transactionId!, textDark, textMuted, isSmall: true),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Botones inferiores de acción
                Column(
                  children: [
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        key: const Key('p082_view_receipt_btn'),
                        icon: const Icon(Icons.receipt_long_rounded, size: 18),
                        label: const Text('Ver Comprobante Digital (P-083)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0284C7),
                          side: const BorderSide(color: Color(0xFFBAE6FD), width: 1.2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => P083PaymentReceiptModal.show(
                          context,
                          planId: planId,
                          budgetId: budgetId ?? planId,
                          version: version,
                          amountPaid: amountPaid,
                          remainingBalance: remainingBalance,
                          totalInstallments: totalInstallments,
                          paidInstallmentNumber: paidInstallmentNumber,
                          receiptNumber: receiptNumber,
                          paymentMethodTitle: paymentMethodTitle,
                          patientName: patientName,
                          clinicName: clinicName,
                          transactionId: transactionId,
                          items: items,
                          treatmentDurationValue: treatmentDurationValue,
                          treatmentDurationUnit: treatmentDurationUnit,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        key: const Key('p082_back_to_home_btn'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                          elevation: 1,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () => _navigateToHome(context),
                        child: const Text('Volver al Inicio', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, Color textColor, Color textMuted, {bool isBold = false, bool isSmall = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 140,
          child: Text(
            label,
            style: TextStyle(fontSize: isSmall ? 10.5 : 12, color: textMuted),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: isSmall ? 10.5 : 12.5,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }
}

