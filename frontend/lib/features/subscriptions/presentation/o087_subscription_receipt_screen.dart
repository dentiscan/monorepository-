import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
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

  String _resolveCustomerName() {
    final passed = widget.data?['customer_name']?.toString().trim() ?? '';
    if (passed.isNotEmpty) return passed;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final userData = container.read(authControllerProvider).userData;
      final prof = userData?['professional'] as Map<String, dynamic>?;
      final user = userData?['user'] as Map<String, dynamic>?;
      final full = '${prof?['first_name'] ?? user?['first_name'] ?? ''} ${prof?['last_name'] ?? user?['last_name'] ?? ''}'.trim();
      if (full.isNotEmpty) return full;
    } catch (_) {}
    return 'Odontólogo Titular';
  }

  String _resolveCustomerEmail() {
    final passed = widget.data?['customer_email']?.toString().trim() ?? '';
    if (passed.isNotEmpty) return passed;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final email = container.read(authControllerProvider).userEmail?.trim() ?? '';
      if (email.isNotEmpty) return email;
    } catch (_) {}
    return '';
  }

  String _formatEmissionDate() {
    final passed = widget.data?['date']?.toString().trim() ?? '';
    if (passed.isNotEmpty) return passed;
    final now = DateTime.now();
    const months = [
      'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
      'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
    ];
    return '${now.day} de ${months[now.month - 1]} de ${now.year}';
  }

  Future<void> _handleDownloadPdf(
    String opNumber,
    String planName,
    String amountSoles,
  ) async {
    setState(() => _isGeneratingPdf = true);

    try {
      final customerName = _resolveCustomerName();
      final pdfFile = await ReceiptPdfGenerator.generateAndSavePdf(
        invoiceNumber: opNumber,
        planName: planName,
        amountSoles: amountSoles,
        customerName: customerName,
        paymentMethod: widget.data?['method']?.toString() ?? 'Tarjeta VISA',
        emissionDate: _formatEmissionDate(),
        ruc: '00000000',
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialogBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final dialogTextDark = isDark ? AppColors.figmaDarkText : const Color(0xFF0F172A);
    final dialogTextMuted = isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);
    final dialogBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    // Diálogo funcional para confirmar correo o probar fallo de entrega
    final emailController = TextEditingController(text: _resolveCustomerEmail());
    bool simulateError = widget.data?['simulate_fail'] == true;

    final shouldSend = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: dialogBg,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Enviar comprobante por correo',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: dialogTextDark,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'El comprobante en PDF (DEMO) se registrará para despacho electrónico:',
                style: TextStyle(fontSize: 13, color: dialogTextMuted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                style: TextStyle(color: dialogTextDark),
                decoration: InputDecoration(
                  labelText: 'Correo electrónico',
                  labelStyle: TextStyle(color: dialogTextMuted),
                  hintText: 'correo@ejemplo.com',
                  hintStyle: TextStyle(color: dialogTextMuted.withValues(alpha: 0.7)),
                  prefixIcon: Icon(Icons.email_outlined, size: 20, color: dialogTextMuted),
                  filled: isDark,
                  fillColor: isDark ? AppColors.figmaDarkElevated : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: dialogBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: dialogBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0D9488)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: simulateError,
                activeColor: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0D9488),
                checkColor: Colors.white,
                title: Text(
                  'Simular error de entrega SMTP / red (O-089)',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onChanged: (val) => setDialogState(() => simulateError = val ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('Cancelar', style: TextStyle(color: dialogTextMuted)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0D9488),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkText : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);
    final primaryTeal = isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0D9488);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final opNumber = widget.data?['invoice_number'] ?? 'FAC-2026-00001-A1B2';
    final planName = widget.data?['plan_name'] ?? 'Plan Profesional Mensual';
    final dynamic rawTotalCents = widget.data?['total_cents'];
    final amountSoles = widget.data?['amount_soles']?.toString() ??
        (rawTotalCents is num
            ? (rawTotalCents / 100.0).toStringAsFixed(2)
            : '89.00');
    final customerName = _resolveCustomerName();
    final emissionDate = _formatEmissionDate();
    final double parsedTotal = double.tryParse(amountSoles.toString().replaceAll(',', '')) ?? 89.00;
    final dynamic rawSubCents = widget.data?['subtotal_cents'];
    final dynamic rawIgvCents = widget.data?['igv_cents'];
    final double parsedSub =
        rawSubCents is num ? rawSubCents / 100.0 : parsedTotal / 1.18;
    final double parsedIgv =
        rawIgvCents is num ? rawIgvCents / 100.0 : parsedTotal - parsedSub;
    final bool isQaOrDemo = widget.data?['is_qa_sandbox'] == true ||
        widget.data?['is_demo'] == true ||
        opNumber.toString().startsWith('QA-');

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 110,
        leading: TextButton.icon(
          key: const Key('receipt_back_button'),
          onPressed: () => context.go('/settings'),
          style: TextButton.styleFrom(padding: const EdgeInsets.only(left: 8)),
          icon: Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
          label: Text(
            'Ajustes',
            style: TextStyle(
              color: textDark,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        title: Text(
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
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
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
                        children: [
                          Text(
                            'DentiScan Perú S.A.C.',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'RUC/Doc: 00000000 (Sin Valor Tributario)',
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
                          color: isDark ? const Color(0xFF064E3B).withValues(alpha: 0.5) : const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isDark ? const Color(0xFF059669) : const Color(0xFF86EFAC)),
                        ),
                        child: Text(
                          'PAGADO',
                          style: TextStyle(
                            color: isDark ? const Color(0xFF34D399) : const Color(0xFF166534),
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Divider(color: borderColor),
                  const SizedBox(height: 16),

                  // Número de operación
                  _buildFieldRow('Número de Operación', opNumber, isDark: isDark),
                  const SizedBox(height: 12),

                  // Membresía / plan
                  _buildFieldRow('Membresía / Plan', planName, isDark: isDark),
                  const SizedBox(height: 12),

                  _buildFieldRow('Fecha de emisión', emissionDate, isDark: isDark),
                  const SizedBox(height: 12),

                  _buildFieldRow('Cliente', customerName, isDark: isDark),
                  const SizedBox(height: 12),

                  _buildFieldRow('Método', widget.data?['method']?.toString() ?? 'Tarjeta de Débito / Crédito', isDark: isDark),
                  const SizedBox(height: 16),
                  Divider(color: borderColor),
                  const SizedBox(height: 14),

                  // Importe
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Importe Total',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                      Text(
                        'S/ $amountSoles',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: primaryTeal,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      'Subtotal S/ ${parsedSub.toStringAsFixed(2)} + I.G.V. 18% S/ ${parsedIgv.toStringAsFixed(2)}',
                      style: TextStyle(fontSize: 11, color: textMuted),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF78350F).withValues(alpha: 0.3) : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: isDark ? const Color(0xFFD97706).withValues(alpha: 0.5) : const Color(0xFFFDE68A)),
                    ),
                    child: Text(
                      isQaOrDemo
                          ? 'DOCUMENTO DE PRUEBA QA — Sin validez tributaria ante SUNAT / OSE'
                          : 'DEMO — Sin validez tributaria ante SUNAT / OSE',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        color: isDark ? const Color(0xFFFBBF24) : const Color(0xFF92400E),
                        fontWeight: FontWeight.w600,
                      ),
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
                  backgroundColor: isDark ? AppColors.figmaDarkElevated : const Color(0xFF0F172A),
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
                  side: BorderSide(color: borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  backgroundColor: cardBg,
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
                icon: Icon(Icons.dashboard_outlined, size: 18, color: textMuted),
                label: Text(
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

  Widget _buildFieldRow(String label, String value, {bool isDark = false}) {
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
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: isDark ? AppColors.figmaDarkText : const Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }
}
