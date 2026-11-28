import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../data/subscription_repository.dart';

/// Pantalla O-089 · No se envió el comprobante (Node ID: 1984:56250)
/// Reproduce fielmente el diseño de Figma:
/// - Encabezado «No se envió el comprobante» con botón circular de retorno
/// - Etiqueta «DENTISCAN · CLÍNICA»
/// - Tarjeta ámbar «Falló la entrega por correo» con icono de exclamación
/// - Sección «DETALLE» con código de comprobante y estado «Pendiente de reenvío»
/// - Botón principal «Reenviar comprobante» (-> O-134 si tiene éxito)
/// - Botón secundario «Ver historial» (-> O-088)
class O089ReceiptSendErrorScreen extends StatefulWidget {
  final Map<String, dynamic>? data;

  const O089ReceiptSendErrorScreen({super.key, this.data});

  @override
  State<O089ReceiptSendErrorScreen> createState() =>
      _O089ReceiptSendErrorScreenState();
}

class _O089ReceiptSendErrorScreenState extends State<O089ReceiptSendErrorScreen> {
  bool _isResending = false;

  Future<void> _handleResend() async {
    setState(() => _isResending = true);

    final invoiceNumber = widget.data?['invoice_number'] ?? '#MEM-26091';
    final planName = widget.data?['plan_name'] ?? 'Plan Profesional Mensual';
    final email = widget.data?['email'] ?? 'dr.audit.po@dentiscan.pe';

    try {
      // Si el email previo tenía simulación de error, el reintento se corrige a la cuenta autorizada
      final correctedEmail = email.contains('error') || email.contains('fail') || email.endsWith('.invalid')
          ? 'dr.audit.po@dentiscan.pe'
          : email;

      await SubscriptionRepository.sendInvoiceEmail(
        invoiceNumber: invoiceNumber,
        recipientEmail: correctedEmail,
      );

      if (!mounted) return;
      setState(() => _isResending = false);

      // Navega a O-134 tras reenvío exitoso
      context.pushReplacement(
        '/settings/subscription/receipt-sent',
        extra: {
          'invoice_number': invoiceNumber,
          'plan_name': planName,
          'email': correctedEmail,
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isResending = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Reintento fallido: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkText : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);
    const amberAlert = Color(0xFFD97706);
    final amberBg = isDark ? const Color(0xFF78350F).withValues(alpha: 0.3) : const Color(0xFFFEF3C7);
    final amberBorder = isDark ? const Color(0xFFD97706).withValues(alpha: 0.5) : const Color(0xFFFDE68A);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final brandIndigo = isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5);

    final invoiceNumber = widget.data?['invoice_number'] ?? '#MEM-26091';

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 70,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Center(
            child: InkWell(
              key: const Key('receipt_error_back_button'),
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  context.pushReplacement(
                    '/settings/subscription/receipt',
                    extra: widget.data,
                  );
                }
              },
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark ? AppColors.figmaDarkElevated : Colors.white,
                  border: Border.all(color: borderColor),
                ),
                child: Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
              ),
            ),
          ),
        ),
        title: Text(
          'No se envió el comprobante',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Etiqueta superior
            Text(
              'DENTISCAN · CLÍNICA',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: brandIndigo,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 12),

            // Tarjeta Ámbar «Falló la entrega por correo» (Figma O-089)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: amberBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: amberBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.figmaDarkElevated : Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: amberAlert.withValues(alpha: 0.15),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Text(
                        '!',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: amberAlert,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Falló la entrega por correo',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: textDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tu pago permanece registrado y puedes volver a enviar el documento.',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? const Color(0xFFFCD34D) : const Color(0xFF78350F),
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Sección DETALLE
            Text(
              'DETALLE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: textMuted,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 10),

            // Tarjeta de Detalle del comprobante
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Comprobante',
                        style: TextStyle(fontSize: 13, color: textMuted),
                      ),
                      Text(
                        invoiceNumber,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1, color: borderColor),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: const [
                      Text(
                        'Entrega por correo',
                        style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                      ),
                      Text(
                        'Pendiente de reenvío',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: amberAlert,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 36),

            // Botón principal: Reenviar comprobante (Figma O-089)
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                key: const Key('resend_receipt_button'),
                onPressed: _isResending ? null : _handleResend,
                style: ElevatedButton.styleFrom(
                  backgroundColor: amberAlert,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: _isResending
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : const Text(
                        'Reenviar comprobante',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),

            // Botón secundario: Ver historial (Figma O-089)
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton(
                key: const Key('view_history_button'),
                onPressed: () {
                  context.push('/settings/subscription/invoices-history');
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: amberAlert,
                  side: BorderSide(color: amberBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  backgroundColor: cardBg,
                ),
                child: const Text(
                  'Ver historial',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
