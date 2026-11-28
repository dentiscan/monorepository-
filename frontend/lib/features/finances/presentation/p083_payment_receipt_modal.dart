import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../communications/presentation/p074_treatment_plan_document_screen.dart';
import '../services/payment_receipt_pdf_service.dart';

/// Modal Oficial Figma: P-083 · Comprobante de pago (Nodo 1984:1251)
/// Despliega el comprobante digital estructurado de la operación aprobada,
/// con botón de descarga en PDF institucional junto a la X de cierre,
/// y navegación directa a «Volver al plan» (P-074 en modo consulta) y
/// «Ver pagos» (Dashboard del paciente -> Pestaña Pagos).
class P083PaymentReceiptModal extends StatefulWidget {
  final String planId;
  final String budgetId;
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
  final String? paymentDate;
  final List<Map<String, dynamic>> items;
  final int? treatmentDurationValue;
  final String? treatmentDurationUnit;
  final bool isClinicalOrder;
  final String? orderNumber;
  final String? concept;

  const P083PaymentReceiptModal({
    super.key,
    required this.planId,
    required this.budgetId,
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
    this.paymentDate,
    this.items = const [],
    this.treatmentDurationValue,
    this.treatmentDurationUnit,
    this.isClinicalOrder = false,
    this.orderNumber,
    this.concept,
  });

  bool get isSinglePayment => totalInstallments <= 1;

  static Future<void> show(
    BuildContext context, {
    required String planId,
    required String budgetId,
    required int version,
    required double amountPaid,
    required double remainingBalance,
    int totalInstallments = 1,
    int paidInstallmentNumber = 1,
    required String receiptNumber,
    required String paymentMethodTitle,
    String? patientName,
    String? clinicName,
    String? transactionId,
    String? paymentDate,
    List<Map<String, dynamic>> items = const [],
    int? treatmentDurationValue,
    String? treatmentDurationUnit,
    bool isClinicalOrder = false,
    String? orderNumber,
    String? concept,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => P083PaymentReceiptModal(
        planId: planId,
        budgetId: budgetId,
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
        paymentDate: paymentDate,
        items: items,
        treatmentDurationValue: treatmentDurationValue,
        treatmentDurationUnit: treatmentDurationUnit,
        isClinicalOrder: isClinicalOrder,
        orderNumber: orderNumber,
        concept: concept,
      ),
    );
  }

  @override
  State<P083PaymentReceiptModal> createState() => _P083PaymentReceiptModalState();
}

class _P083PaymentReceiptModalState extends State<P083PaymentReceiptModal> {
  bool _isDownloading = false;

  Future<void> _downloadReceiptPdf() async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);

    try {
      final pdfBytes = await PaymentReceiptPdfService.generateReceiptPdf(
        planId: widget.planId,
        budgetId: widget.budgetId,
        version: widget.version,
        amountPaid: widget.amountPaid,
        remainingBalance: widget.remainingBalance,
        totalInstallments: widget.totalInstallments,
        paidInstallmentNumber: widget.paidInstallmentNumber,
        receiptNumber: widget.receiptNumber,
        paymentMethodTitle: widget.paymentMethodTitle,
        patientName: widget.patientName,
        clinicName: widget.clinicName,
        transactionId: widget.transactionId,
        paymentDate: widget.paymentDate,
        items: widget.items,
        treatmentDurationValue: widget.treatmentDurationValue,
        treatmentDurationUnit: widget.treatmentDurationUnit,
        isClinicalOrder: widget.isClinicalOrder,
        orderNumber: widget.orderNumber,
        concept: widget.concept,
      );

      final file = await PaymentReceiptPdfService.savePdfLocally(
        bytes: pdfBytes,
        receiptNumber: widget.receiptNumber,
      );

      if (!mounted) return;

      final filename = file.uri.pathSegments.isNotEmpty ? file.uri.pathSegments.last : 'comprobante.pdf';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Comprobante descargado: $filename',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF15803D),
          duration: const Duration(seconds: 5),
          action: SnackBarAction(
            label: 'Abrir',
            textColor: Colors.white,
            onPressed: () => PaymentReceiptPdfService.openPdf(file),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al descargar comprobante: ${e.toString()}'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isDownloading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final cleanShortId = widget.planId.isNotEmpty
        ? (widget.planId.length > 8 ? widget.planId.substring(0, 8).toUpperCase() : widget.planId.toUpperCase())
        : (widget.budgetId.isNotEmpty
            ? (widget.budgetId.length > 8 ? widget.budgetId.substring(0, 8).toUpperCase() : widget.budgetId.toUpperCase())
            : 'TX-${widget.version}');

    final effectiveDate = widget.paymentDate ?? _getCurrentDateFormatted();

    return AlertDialog(
      backgroundColor: cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCFCE7),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF86EFAC), width: 1.5),
                ),
                child: const Icon(Icons.receipt_long_rounded, color: Color(0xFF15803D), size: 20),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Comprobante de Pago',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: textDark,
                    ),
                  ),
                  Text(
                    'DentiScan · Documento Digital',
                    style: TextStyle(fontSize: 11, color: textMuted),
                  ),
                ],
              ),
            ],
          ),
          // Botones de acción del encabezado: [Descargar PDF] [X]
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const Key('p083_download_pdf_btn'),
                tooltip: 'Descargar comprobante PDF',
                icon: _isDownloading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0284C7)),
                        ),
                      )
                    : const Icon(
                        Icons.picture_as_pdf_outlined,
                        size: 22,
                        color: Color(0xFF0284C7),
                      ),
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(),
                onPressed: _isDownloading ? null : _downloadReceiptPdf,
              ),
              const SizedBox(width: 4),
              IconButton(
                key: const Key('p083_close_receipt_modal_btn'),
                tooltip: 'Cerrar',
                icon: Icon(Icons.close_rounded, size: 20, color: textMuted),
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ],
      ),
      content: SizedBox(
        width: MediaQuery.of(context).size.width * 0.9,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Divider(height: 1, color: borderColor),
              const SizedBox(height: 14),

              // Caja destacada de importe abonado
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF064E3B).withValues(alpha: 0.35) : const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF86EFAC), width: 1),
                ),
                child: Column(
                  children: [
                    Text(
                      'TOTAL ABONADO',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'S/ ${widget.amountPaid.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF15803D),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        widget.isClinicalOrder
                            ? 'PAGO AL CONTADO · ORDEN CLÍNICA INICIAL'
                            : (widget.isSinglePayment
                                ? 'PAGO AL CONTADO'
                                : 'CUOTA ${widget.paidInstallmentNumber} DE ${widget.totalInstallments}'),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Detalles estructurados en filas multilínea adaptables
              if (widget.isClinicalOrder) ...[
                _buildDetailItem('Orden Clínica', 'Orden #${widget.orderNumber ?? cleanShortId}', textDark, textMuted, isBold: true),
                const SizedBox(height: 8),
                _buildDetailItem('Procedimiento', 'Radiografía Panorámica', textDark, textMuted),
              ] else ...[
                _buildDetailItem('Plan Clínico', 'Plan #$cleanShortId · Versión ${widget.version}', textDark, textMuted, isBold: true),
              ],
              const SizedBox(height: 8),
              _buildDetailItem('Fecha de operación', effectiveDate, textDark, textMuted),
              const SizedBox(height: 8),
              _buildDetailItem('Método de pago', widget.paymentMethodTitle, textDark, textMuted),
              const SizedBox(height: 8),
              _buildDetailItem('Nº de Operación', widget.receiptNumber, textDark, textMuted),
              const SizedBox(height: 8),
              _buildDetailItem('Paciente titular', widget.patientName ?? 'Paciente', textDark, textMuted),
              const SizedBox(height: 8),
              _buildDetailItem(
                'Concepto',
                widget.isClinicalOrder
                    ? (widget.concept ?? 'Orden Clínica Inicial — Radiografía Panorámica (Orden #${widget.orderNumber ?? cleanShortId})')
                    : (widget.isSinglePayment
                        ? 'Liquidación integral de tratamiento dental (Plan #$cleanShortId)'
                        : 'Abono de cuota ${widget.paidInstallmentNumber} de ${widget.totalInstallments} (Plan #$cleanShortId)'),
                textDark,
                textMuted,
                isMultiLine: true,
              ),
              const SizedBox(height: 8),
              _buildDetailItem(
                'Estado de la operación',
                'Pago Aprobado (Simulación QA)',
                const Color(0xFF15803D),
                textMuted,
                isBold: true,
              ),
              const SizedBox(height: 8),

              if (!widget.isClinicalOrder && !widget.isSinglePayment) ...[
                _buildDetailItem(
                  'Saldo restante',
                  'S/ ${widget.remainingBalance.toStringAsFixed(2)}',
                  const Color(0xFFEA580C),
                  textMuted,
                  isBold: true,
                ),
                const SizedBox(height: 8),
                _buildDetailItem(
                  'Cuotas restantes',
                  '${widget.totalInstallments - widget.paidInstallmentNumber}',
                  textDark,
                  textMuted,
                ),
              ] else ...[
                _buildDetailItem(
                  'Saldo restante',
                  'S/ 0.00 (Totalmente cancelado)',
                  const Color(0xFF15803D),
                  textMuted,
                  isBold: true,
                ),
              ],

              if (widget.transactionId != null && widget.transactionId!.isNotEmpty) ...[
                const SizedBox(height: 8),
                _buildDetailItem(
                  'Identificador seguro',
                  widget.transactionId!,
                  textDark,
                  textMuted,
                  isSmall: true,
                ),
              ],

              const SizedBox(height: 12),
              Divider(height: 1, color: borderColor),
              const SizedBox(height: 10),

              // Nota de simulación QA sin falsos datos de SUNAT
              Center(
                child: Text(
                  'Comprobante de simulación para fines académicos y pruebas controladas.\nNo constituye documento tributario emitido ante SUNAT.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: textMuted,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      actions: [
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                if (widget.isClinicalOrder) ...[
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: OutlinedButton.icon(
                        key: const Key('p083_back_to_plan_btn'),
                        icon: const Icon(Icons.arrow_back_rounded, size: 16),
                        label: const Text(
                          'Volver',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0284C7),
                          side: const BorderSide(color: Color(0xFF7DD3FC), width: 1.2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: ElevatedButton.icon(
                        key: const Key('p083_view_payments_btn'),
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: const Text(
                          'Aceptar',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          elevation: 1,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                  ),
                ] else ...[
                  // Botón 1: Volver al plan (P-074 en modo consulta)
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: OutlinedButton.icon(
                        key: const Key('p083_back_to_plan_btn'),
                        icon: const Icon(Icons.assignment_outlined, size: 16),
                        label: const Text(
                          'Volver al plan',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0284C7),
                          side: const BorderSide(color: Color(0xFF7DD3FC), width: 1.2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          _navigateToTreatmentPlan(context);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Botón 2: Ver pagos (Dashboard del paciente -> Pestaña Pagos)
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: ElevatedButton.icon(
                        key: const Key('p083_view_payments_btn'),
                        icon: const Icon(Icons.payments_outlined, size: 16),
                        label: const Text(
                          'Ver pagos',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          elevation: 1,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () {
                          Navigator.of(context).pop();
                          _navigateToPaymentsTab(context);
                        },
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDetailItem(
    String label,
    String value,
    Color textColor,
    Color textMuted, {
    bool isBold = false,
    bool isSmall = false,
    bool isMultiLine = false,
  }) {
    if (isMultiLine) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11, color: textMuted)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 130,
          child: Text(
            label,
            style: TextStyle(fontSize: isSmall ? 10.5 : 11.5, color: textMuted),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: isSmall ? 10.5 : 12,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }

  void _navigateToTreatmentPlan(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => P074TreatmentPlanScreen(
          budgetId: widget.budgetId,
          planId: widget.planId,
          version: widget.version,
          patientName: widget.patientName ?? 'Paciente',
          patientId: '',
          totalAmount: widget.amountPaid + widget.remainingBalance,
          items: widget.items,
          createdAt: widget.paymentDate,
          treatmentDurationValue: widget.treatmentDurationValue,
          treatmentDurationUnit: widget.treatmentDurationUnit,
          isReadOnly: true,
          financialStatus: widget.isSinglePayment ? 'PAID' : 'ACTIVE_INSTALLMENTS',
        ),
      ),
    );
  }

  void _navigateToPaymentsTab(BuildContext context) {
    try {
      context.go('/patient/dashboard?tab=3');
    } catch (_) {
      try {
        GoRouter.of(context).go('/patient/dashboard?tab=3');
      } catch (_) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  String _getCurrentDateFormatted() {
    final now = DateTime.now();
    final d = now.day.toString().padLeft(2, '0');
    final m = now.month.toString().padLeft(2, '0');
    final y = now.year.toString();
    final h = now.hour.toString().padLeft(2, '0');
    final min = now.minute.toString().padLeft(2, '0');
    return '$d/$m/$y $h:$min';
  }
}
