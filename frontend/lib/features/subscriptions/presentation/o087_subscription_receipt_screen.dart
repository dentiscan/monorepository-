import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../data/subscription_repository.dart';
import '../utils/receipt_pdf_generator.dart';

class O087SubscriptionReceiptScreen extends StatefulWidget {
  final Map<String, dynamic>? data;

  const O087SubscriptionReceiptScreen({super.key, this.data});

  @override
  State<O087SubscriptionReceiptScreen> createState() =>
      _O087SubscriptionReceiptScreenState();
}

class _O087SubscriptionReceiptScreenState
    extends State<O087SubscriptionReceiptScreen> {
  bool _isGeneratingPdf = false;
  bool _isSendingEmail = false;

  Future<void> _handleDownloadPdf(
    String opNumber,
    String planName,
    String amountSoles,
  ) async {
    setState(() => _isGeneratingPdf = true);

    try {
      final pdfFile = await ReceiptPdfGenerator.generateAndSavePdf(
        invoiceNumber: opNumber,
        planName: planName,
        amountSoles: amountSoles,
        customerName: 'Dr. Valentin Paredes',
        paymentMethod: widget.data?['method']?.toString() ?? 'Tarjeta VISA',
        ruc: '20608976543',
      );

      // Comprobar que realmente existe y no está vacío
      if (!pdfFile.existsSync() || pdfFile.lengthSync() == 0) {
        throw Exception('El archivo PDF no se pudo escribir correctamente.');
      }

      if (!mounted) return;
      setState(() => _isGeneratingPdf = false);

      // Compartir / Abrir en Android si está disponible y no en tests
      try {
        final isTest = WidgetsBinding.instance.runtimeType.toString().contains('Test') ||
            Platform.environment.containsKey('FLUTTER_TEST');
        if (!isTest) {
          await SharePlus.instance.share(
            ShareParams(
              files: [XFile(pdfFile.path)],
            ),
          );
        }
      } catch (_) {
        // En emuladores o pruebas donde el share dialog falle, no bloquear la navegación
      }

      if (!mounted) return;

      // Navegar a O-133 con la evidencia del documento generado
      context.push('/settings/subscription/receipt-ready', extra: {
        'invoice_number': opNumber,
        'plan_name': planName,
        'amount_soles': amountSoles,
        'pdf_path': pdfFile.path,
        'file_name': pdfFile.uri.pathSegments.last,
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGeneratingPdf = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al generar comprobante PDF: $e'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleSendEmail(
    String opNumber,
    String planName,
    String amountSoles,
  ) async {
    // Diálogo funcional para confirmar correo o probar fallo de entrega
    final emailController = TextEditingController(text: 'dr.audit.po@dentiscan.pe');
    bool simulateError = widget.data?['simulate_fail'] == true;

    final shouldSend = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text(
            'Enviar comprobante por correo',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'El comprobante en PDF (DEMO) se registrará para despacho electrónico:',
                style: TextStyle(fontSize: 13, color: Color(0xFF64748B)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: 'Correo electrónico',
                  hintText: 'correo@ejemplo.com',
                  prefixIcon: const Icon(Icons.email_outlined, size: 20),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: simulateError,
                title: const Text(
                  'Simular error de entrega SMTP / red (O-089)',
                  style: TextStyle(fontSize: 12, color: Color(0xFFD97706), fontWeight: FontWeight.w600),
                ),
                onChanged: (val) => setDialogState(() => simulateError = val ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancelar', style: TextStyle(color: Color(0xFF64748B))),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D9488),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Enviar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );

    if (shouldSend != true || !mounted) return;

    final targetEmail = simulateError ? 'error@dentiscan.invalid' : emailController.text.trim();

    setState(() => _isSendingEmail = true);

    try {
      await SubscriptionRepository.sendInvoiceEmail(
        invoiceNumber: opNumber,
        recipientEmail: targetEmail,
      );

      if (!mounted) return;
      setState(() => _isSendingEmail = false);

      // Éxito funcional -> O-134
      context.push('/settings/subscription/receipt-sent', extra: {
        'invoice_number': opNumber,
        'plan_name': planName,
        'amount_soles': amountSoles,
        'email': targetEmail,
        'is_demo': true,
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSendingEmail = false);

      // Fallo funcional -> O-089
      context.push('/settings/subscription/receipt-error', extra: {
        'invoice_number': opNumber,
        'plan_name': planName,
        'amount_soles': amountSoles,
        'email': targetEmail,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const primaryTeal = Color(0xFF0D9488);
    const borderColor = Color(0xFFE2E8F0);

    final opNumber = widget.data?['invoice_number'] ?? 'FAC-2026-00001-A1B2';
    final planName = widget.data?['plan_name'] ?? 'Plan Profesional Mensual';
    final amountSoles = widget.data?['amount_soles'] ?? '89.00';

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 110,
        leading: TextButton.icon(
          key: const Key('receipt_back_button'),
          onPressed: () => context.go('/settings'),
          style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 8)),
          icon: const Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
          label: const Text(
            'Ajustes',
            style: TextStyle(
              color: textDark,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        title: const Text(
          'Comprobante de membresía',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: [
            // Tarjeta de Comprobante de Membresía Electrónica (Figma O-087)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'DentiScan Perú S.A.C.',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'RUC: 20608976543 (DEMO)',
                            style: TextStyle(
                              fontSize: 12,
                              color: textMuted,
                            ),
                          ),
                        ],
                      ),
                      // Estado pagado
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF86EFAC)),
                        ),
                        child: const Text(
                          'PAGADO',
                          style: TextStyle(
                            color: Color(0xFF166534),
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Divider(color: borderColor),
                  const SizedBox(height: 16),

                  // Número de operación
                  _buildFieldRow('Número de Operación', opNumber),
                  const SizedBox(height: 12),

                  // Membresía / plan
                  _buildFieldRow('Membresía / Plan', planName),
                  const SizedBox(height: 12),

                  _buildFieldRow('Fecha de emisión', '26 de Octubre de 2026'),
                  const SizedBox(height: 12),

                  _buildFieldRow('Cliente', 'Dr. Valentin Paredes'),
                  const SizedBox(height: 12),

                  _buildFieldRow('Método', widget.data?['method']?.toString() ?? 'Tarjeta de Débito / Crédito'),
                  const SizedBox(height: 16),
                  const Divider(color: borderColor),
                  const SizedBox(height: 14),

                  // Importe
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Importe Total',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                      Text(
                        'S/ $amountSoles',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: primaryTeal,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Subtotal S/ 75.42 + I.G.V. 18% S/ 13.58',
                      style: TextStyle(fontSize: 11, color: textMuted),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: const Text(
                      'DEMO — Sin validez tributaria ante SUNAT / OSE',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 10, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Botón "Descargar comprobante PDF" (Figma O-087) -> Genera PDF y abre O-133
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('download_pdf_button'),
                onPressed: _isGeneratingPdf
                    ? null
                    : () => _handleDownloadPdf(opNumber, planName, amountSoles),
                icon: _isGeneratingPdf
                    ? const Icon(Icons.hourglass_top_rounded, size: 20)
                    : const Icon(Icons.picture_as_pdf_outlined, size: 20),
                label: Text(
                  _isGeneratingPdf ? 'Generando PDF...' : 'Descargar comprobante PDF',
                  style: const TextStyle(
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

            // Botón "Enviar al correo" (Figma O-087) -> Disparo funcional hacia O-134 o O-089
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('send_email_button'),
                onPressed: _isSendingEmail
                    ? null
                    : () => _handleSendEmail(opNumber, planName, amountSoles),
                icon: _isSendingEmail
                    ? const Icon(Icons.hourglass_top_rounded, size: 20)
                    : const Icon(Icons.mail_outline_rounded, size: 20),
                label: Text(
                  _isSendingEmail ? 'Enviando...' : 'Enviar al correo',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A), // Dark navy Figma
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Botón "Volver a ajustes" (Figma O-087) -> Regresar a Ajustes (O-038)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                key: const Key('back_to_settings_button'),
                onPressed: () => context.go('/settings'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textDark,
                  side: const BorderSide(color: borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  backgroundColor: Colors.white,
                ),
                child: const Text(
                  'Volver a ajustes',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Botón "Volver al panel" (Figma O-087) -> Regresar al Dashboard
            SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton.icon(
                key: const Key('back_to_dashboard_button'),
                onPressed: () => context.go('/dashboard'),
                icon: const Icon(Icons.dashboard_outlined, size: 18, color: textMuted),
                label: const Text(
                  'Volver al panel',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: textMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFieldRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }
}
