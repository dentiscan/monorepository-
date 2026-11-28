import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../data/finance_repository.dart';

class O075PaymentReceiptModal extends StatelessWidget {
  final PaymentReceiptModel receipt;

  const O075PaymentReceiptModal({
    super.key,
    required this.receipt,
  });

  static Future<void> show(BuildContext context, PaymentReceiptModel receipt) {
    return showDialog(
      context: context,
      builder: (ctx) => O075PaymentReceiptModal(receipt: receipt),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    const primaryColor = Color(0xFF00B4D8);
    final bg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final cardBg = isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC);
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    return Dialog(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: surfaceBorder),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header con logo/icono y botón cerrar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.greenAccent.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.check_circle, color: Colors.green, size: 24),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Recibo de Pago',
                            style: TextStyle(color: textPrimary, fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Comprobante Electrónico',
                            style: TextStyle(color: textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: textSecondary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Divider(color: surfaceBorder, height: 1),
              const SizedBox(height: 16),

              // Membrete de la clínica
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      receipt.clinicName,
                      style: TextStyle(color: textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      receipt.clinicAddress,
                      style: TextStyle(color: textSecondary, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Detalles del Recibo
              _buildRow('N° de Recibo:', receipt.receiptNumber, textPrimary, textSecondary, isHighlight: true),
              const SizedBox(height: 8),
              _buildRow('Paciente:', receipt.patientName, textPrimary, textSecondary),
              const SizedBox(height: 8),
              _buildRow('Concepto:', receipt.concept, textPrimary, textSecondary),
              const SizedBox(height: 8),
              _buildRow('Método de Pago:', receipt.paymentMethod, textPrimary, textSecondary),
              if (receipt.referenceCode != null && receipt.referenceCode!.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildRow('N° Operación:', receipt.referenceCode!, textPrimary, textSecondary),
              ],
              const SizedBox(height: 8),
              _buildRow('Fecha de Pago:', receipt.paymentDate, textPrimary, textSecondary),

              const SizedBox(height: 16),
              Divider(color: surfaceBorder, height: 1),
              const SizedBox(height: 16),

              // Monto Total Destacado
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: primaryColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'TOTAL PAGADO:',
                      style: TextStyle(color: textPrimary, fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'S/. ${receipt.amount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: primaryColor,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Firma Hash de Trazabilidad
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF162032) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.verified_user_outlined, size: 14, color: isDark ? Colors.greenAccent : Colors.green.shade700),
                        const SizedBox(width: 6),
                        Text(
                          'Sello de Autenticidad Digital',
                          style: TextStyle(color: isDark ? Colors.greenAccent : Colors.green.shade700, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      receipt.verificationHash,
                      style: TextStyle(
                        color: textSecondary,
                        fontSize: 11,
                        fontFamily: 'monospace',
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Botones de acción
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.share_outlined, size: 18),
                      label: const Text('Compartir'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textSecondary,
                        side: BorderSide(color: surfaceBorder),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Comprobante ${receipt.receiptNumber} listo para compartir')),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.download, size: 18),
                      label: const Text('Descargar'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Descargando comprobante...'),
                            backgroundColor: primaryColor,
                          ),
                        );
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value, Color textPrimary, Color textSecondary, {bool isHighlight = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: textSecondary, fontSize: 13),
        ),
        Text(
          value,
          style: TextStyle(
            color: isHighlight ? const Color(0xFF00B4D8) : textPrimary,
            fontSize: 13,
            fontWeight: isHighlight ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
