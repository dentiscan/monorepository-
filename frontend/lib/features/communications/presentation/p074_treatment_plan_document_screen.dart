import 'package:flutter/material.dart';

/// Pantalla Oficial Figma: P-074 · Plan de tratamiento / Documento Clínico (nodo 1984:1008)
/// Permite al paciente consultar el desglose completo del presupuesto y plan de tratamiento
/// emitido por el odontólogo antes de proceder con su aceptación formal.
class P074TreatmentPlanScreen extends StatelessWidget {
  final String budgetId;
  final String planId;
  final int version;
  final String patientName;
  final String patientId;
  final double totalAmount;
  final List<Map<String, dynamic>> items;
  final String? createdAt;
  final int? treatmentDurationValue;
  final String? treatmentDurationUnit;
  final String? treatmentDurationFormatted;
  final bool isReadOnly;
  final String? financialStatus;
  final VoidCallback? onBackToChat;
  final VoidCallback? onReviewAndAccept;

  const P074TreatmentPlanScreen({
    super.key,
    required this.budgetId,
    required this.planId,
    required this.version,
    required this.patientName,
    required this.patientId,
    required this.totalAmount,
    required this.items,
    this.createdAt,
    this.treatmentDurationValue,
    this.treatmentDurationUnit,
    this.treatmentDurationFormatted,
    this.isReadOnly = false,
    this.financialStatus,
    this.onBackToChat,
    this.onReviewAndAccept,
  });

  String _formatEmissionDate(String? raw) {
    if (raw == null || raw.isEmpty) return '07/11/2026';
    try {
      final dt = DateTime.parse(raw).toLocal();
      final day = dt.day.toString().padLeft(2, '0');
      final month = dt.month.toString().padLeft(2, '0');
      final year = dt.year.toString();
      return '$day/$month/$year';
    } catch (_) {
      return raw.contains('T') ? raw.split('T').first : raw;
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
        : (budgetId.length > 8 ? budgetId.substring(0, 8).toUpperCase() : 'TX-$version');

    final formattedDate = _formatEmissionDate(createdAt);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            Navigator.pop(context, false);
            onBackToChat?.call();
          },
          tooltip: 'Volver al chat',
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Plan de tratamiento',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
                color: textDark,
              ),
            ),
            Row(
              children: [
                Flexible(
                  child: Text(
                    'Plan #$cleanShortId · Versión $version',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (financialStatus == 'PAID' || isReadOnly) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      financialStatus == 'PAID' ? 'PAGADO' : 'CONSULTA',
                      style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                    ),
                  ),
                ],
              ],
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
                    // Tarjeta de cabecera con datos del expediente
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Text(
                                  'PROPUESTA CLÍNICA',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.8,
                                    color: textMuted,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Versión Vigente',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Paciente: $patientName',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Evaluación y plan de tratamiento odontológico emitido por el especialista.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: textMuted,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Título de la sección de procedimientos
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'PROCEDIMIENTOS INCLUIDOS (${items.length})',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                              color: textMuted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Detalle clínico',
                          style: TextStyle(
                            fontSize: 11,
                            color: textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Listado vertical de tratamientos activos
                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          for (int i = 0; i < items.length; i++) ...[
                            _buildProcedureItem(items[i], isDark, textDark, textMuted, borderColor),
                            if (i < items.length - 1)
                              Divider(height: 1, color: borderColor),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Fecha de emisión real de la versión
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.calendar_today_outlined, size: 16, color: textMuted),
                              const SizedBox(width: 8),
                              Text(
                                'Fecha de emisión:',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              formattedDate,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: textDark,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Duración total estimada del tratamiento (Concepto C)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.timer_outlined, size: 16, color: textMuted),
                              const SizedBox(width: 8),
                              Text(
                                'Duración estimada:',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              (treatmentDurationFormatted != null && treatmentDurationFormatted!.trim().isNotEmpty)
                                  ? treatmentDurationFormatted!.trim()
                                  : ((treatmentDurationValue != null && treatmentDurationValue! > 0)
                                      ? '$treatmentDurationValue ${treatmentDurationUnit ?? "meses"}'
                                      : 'No especificada'),
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: textDark,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Tarjeta de total y condiciones clínicas
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF064E3B).withValues(alpha: 0.3) : const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? const Color(0xFF059669) : const Color(0xFFBBF7D0),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text(
                                  'Total del Presupuesto:',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'S/ ${totalAmount.toStringAsFixed(2)}',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF15803D),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Propuesta emitida por el odontólogo tratante sujeta a aceptación informada del paciente. Las condiciones de pago y financiamiento se gestionan en el módulo de pagos.',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF166534),
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Barra inferior fija con dos botones (Figma P-074)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: isReadOnly || financialStatus == 'PAID' || onReviewAndAccept == null
                  ? SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        key: const Key('p074_back_to_chat_btn'),
                        icon: const Icon(Icons.arrow_back_rounded, size: 16),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(color: borderColor, width: 1.2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: () {
                          Navigator.pop(context, false);
                          onBackToChat?.call();
                        },
                        label: Text(
                          'Volver al chat',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textMuted,
                          ),
                        ),
                      ),
                    )
                  : Row(
                      children: [
                        // Botón A: Volver al chat
                        Expanded(
                          child: OutlinedButton(
                            key: const Key('p074_back_to_chat_btn'),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: borderColor, width: 1.2),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () {
                              Navigator.pop(context, false);
                              onBackToChat?.call();
                            },
                            child: Text(
                              'Volver al chat',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: textMuted,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),

                        // Botón B: Revisar y aceptar
                        Expanded(
                          child: ElevatedButton(
                            key: const Key('p074_review_and_accept_btn'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF16A34A),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              elevation: 1,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () {
                              Navigator.pop(context, true);
                              onReviewAndAccept?.call();
                            },
                            child: const Text(
                              'Revisar y aceptar',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProcedureItem(
    Map<String, dynamic> item,
    bool isDark,
    Color textDark,
    Color textMuted,
    Color borderColor,
  ) {
    final name = item['procedure_name']?.toString() ?? 'Procedimiento';
    final price = (item['unit_price'] as num?)?.toDouble() ?? 0.0;
    final toothFdi = item['tooth_fdi'] ?? item['tooth_number'];
    final severity = item['severity']?.toString();
    final duration = item['duration']?.toString() ?? (item['duration_minutes'] != null ? '${item['duration_minutes']} min' : null);
    final notes = item['notes']?.toString();

    final isGeneral = (item['is_general_service'] == true) || toothFdi == null;

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: textDark,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'S/ ${price.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF15803D),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Metadatos clínicos
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              if (!isGeneral)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFBBF7D0), width: 0.8),
                  ),
                  child: Text(
                    'Pieza FDI $toothFdi',
                    style: const TextStyle(
                      color: Color(0xFF15803D),
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              if (severity != null && severity.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Severidad $severity',
                    style: TextStyle(
                      color: textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (duration != null && duration.isNotEmpty)
                Text(
                  'Duración: $duration',
                  style: TextStyle(
                    color: textMuted,
                    fontSize: 11,
                  ),
                ),
            ],
          ),

          if (notes != null && notes.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              notes.trim(),
              style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
