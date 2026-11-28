import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';

class O134ReceiptSentScreen extends StatelessWidget {
  final Map<String, dynamic>? data;

  const O134ReceiptSentScreen({super.key, this.data});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkText : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);
    final primaryTeal = isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0D9488);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final email = data?['email'] ?? 'dr.audit.po@dentiscan.pe';
    final invoiceNumber = data?['invoice_number'] ?? 'FAC-2026-00001-A1B2';
    final planName = data?['plan_name'] ?? 'Plan Profesional Mensual';

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: Text(
          'Comprobante enviado',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Ícono de correo enviado exitosamente
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF042F2E).withValues(alpha: 0.6) : const Color(0xFFCCFBF1),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: primaryTeal.withValues(alpha: 0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(
                Icons.mark_email_read_rounded,
                color: primaryTeal,
                size: 48,
              ),
            ),
            const SizedBox(height: 20),

            // Título
            Text(
              'Comprobante enviado',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: textDark,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),

            Text(
              'Hemos registrado la solicitud de envío del comprobante electrónico en formato PDF a su correo en modo de prueba (DEMO).',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: textMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 28),

            // Detalle: destino del correo, documento enviado (Figma O-134)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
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
                        'DETALLE DE ENVÍO',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: textMuted,
                          letterSpacing: 0.8,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF064E3B).withValues(alpha: 0.5) : const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isDark ? const Color(0xFF059669) : const Color(0xFF86EFAC)),
                        ),
                        child: Text(
                          'Registrado (DEMO)',
                          style: TextStyle(
                            color: isDark ? const Color(0xFF34D399) : const Color(0xFF166534),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildRow('Destino del correo', email, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Documento enviado', 'Factura_$invoiceNumber.pdf', isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Plan facturado', planName, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Fecha de envío', '26 de Octubre de 2026', isDark: isDark),
                ],
              ),
            ),

            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderColor),
              ),
              child: Text(
                'Nota DEMO: El entorno actual no cuenta con servidor SMTP externo configurado. La operación se procesó como simulación de prueba.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: textMuted),
              ),
            ),

            const SizedBox(height: 36),

            // Botón "Ver comprobante" (Figma O-134) -> Vuelve a O-087
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('view_receipt_button'),
                onPressed: () {
                  context.pushReplacement('/settings/subscription/receipt', extra: {
                    'invoice_number': invoiceNumber,
                    'plan_name': planName,
                    'amount_soles': '89.00',
                  });
                },
                icon: const Icon(Icons.receipt_long_outlined, size: 20),
                label: const Text(
                  'Ver comprobante',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryTeal,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Botón "Volver al inicio" (Figma O-134) -> Dashboard / Inicio
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('back_to_home_button'),
                onPressed: () {
                  context.go('/dashboard');
                },
                icon: Icon(Icons.home_outlined, size: 20, color: textDark),
                label: Text(
                  'Volver al inicio',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: textDark,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textDark,
                  side: BorderSide(color: borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  backgroundColor: cardBg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value, {bool isDark = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.figmaDarkText : const Color(0xFF0F172A),
            ),
          ),
        ),
      ],
    );
  }
}
