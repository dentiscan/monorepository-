import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/constants/app_colors.dart';

class O133ReceiptReadyScreen extends StatelessWidget {
  final Map<String, dynamic>? data;

  const O133ReceiptReadyScreen({super.key, this.data});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkText : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final invoiceNumber = data?['invoice_number'] ?? 'FAC-2026-00001-A1B2';
    final planName = data?['plan_name'] ?? 'Plan Profesional Mensual';
    final amountSoles = data?['amount_soles'] ?? '89.00';
    final pdfPath = data?['pdf_path'] as String?;
    final fileName = data?['file_name'] as String? ?? '$invoiceNumber.pdf';

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: Text(
          'Comprobante preparado',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Ícono de PDF preparado
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF075985).withValues(alpha: 0.4) : const Color(0xFFE0F2FE),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(
                Icons.file_download_done_rounded,
                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                size: 48,
              ),
            ),
            const SizedBox(height: 20),

            // Título
            Text(
              'Comprobante preparado',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: textDark,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),

            Text(
              'Tu comprobante de pago ha sido preparado en formato PDF (DEMO — Sin validez tributaria) y está listo para guardarse o compartirse.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: textMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 28),

            // Detalle: comprobante preparado, plan, pago, estado (Figma O-133)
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
                        'DOCUMENTO GENERADO',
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
                          'Disponible',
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
                  _buildRow('Comprobante', fileName, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Plan', planName, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Pago', 'S/ $amountSoles', isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Estado', 'Listo para descarga', isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Formato', 'PDF / XML tributario', isDark: isDark),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Botón opcional "Compartir / Guardar PDF" si está el archivo disponible
            if (pdfPath != null) ...[
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  key: const Key('share_pdf_button'),
                  onPressed: () {
                    try {
                      if (!Platform.environment.containsKey('FLUTTER_TEST')) {
                        SharePlus.instance.share(
                          ShareParams(
                            files: [XFile(pdfPath)],
                          ),
                        );
                      }
                    } catch (_) {}
                  },
                  icon: const Icon(Icons.share_outlined, size: 18),
                  label: const Text(
                    'Compartir o guardar archivo PDF',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textDark,
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    backgroundColor: cardBg,
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Botón "Volver al panel" (Figma O-133) -> Dashboard / Inicio
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('back_to_dashboard_button'),
                onPressed: () {
                  context.go('/dashboard');
                },
                icon: const Icon(Icons.home_outlined, size: 20),
                label: const Text(
                  'Volver al panel',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? AppColors.figmaDarkElevated : const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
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
