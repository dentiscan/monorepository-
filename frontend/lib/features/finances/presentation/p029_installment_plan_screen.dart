// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import '../data/clinical_duration_helper.dart';

/// Pantalla Oficial Figma: P-029 · Pago en Cuotas (nodo 1984:48900)
/// Permite al paciente seleccionar entre 3, 6 o 9 cuotas según la duración clínica real del tratamiento.
class P029InstallmentPlanScreen extends StatefulWidget {
  final String planId;
  final int version;
  final double totalAmount;
  final int? durationValue;
  final String? durationUnit;
  final int? initiallySelectedCount;
  final TreatmentInstallmentEligibility? eligibility;

  const P029InstallmentPlanScreen({
    super.key,
    required this.planId,
    required this.version,
    required this.totalAmount,
    this.durationValue,
    this.durationUnit,
    this.initiallySelectedCount,
    this.eligibility,
  });

  @override
  State<P029InstallmentPlanScreen> createState() => _P029InstallmentPlanScreenState();
}

class _P029InstallmentPlanScreenState extends State<P029InstallmentPlanScreen> {
  late int _selectedCount;
  late TreatmentInstallmentEligibility _eligibility;

  @override
  void initState() {
    super.initState();
    _eligibility = widget.eligibility ??
        ClinicalTreatmentDurationHelper.evaluateEligibility(
          durationValue: widget.durationValue,
          durationUnit: widget.durationUnit,
          isCreditCard: true,
        );

    // Inicializar la selección con la mejor opción disponible
    if (widget.initiallySelectedCount != null && _isCountAllowed(widget.initiallySelectedCount!)) {
      _selectedCount = widget.initiallySelectedCount!;
    } else if (_eligibility.allow3) {
      _selectedCount = 3;
    } else {
      _selectedCount = 1;
    }
  }

  bool _isCountAllowed(int count) {
    if (count == 3) return _eligibility.allow3;
    if (count == 6) return _eligibility.allow6;
    if (count == 9) return _eligibility.allow9;
    return false;
  }

  String _formatDuration() {
    if (widget.durationValue != null && widget.durationUnit != null) {
      return '${widget.durationValue} ${widget.durationUnit}';
    }
    return 'no registrada';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final cleanShortId = widget.planId.isNotEmpty
        ? (widget.planId.length > 8 ? widget.planId.substring(0, 8).toUpperCase() : widget.planId.toUpperCase())
        : 'TX-${widget.version}';

    final res3 = ClinicalTreatmentDurationHelper.calculateInstallments(
      baseAmount: widget.totalAmount,
      count: 3,
    );
    final res6 = ClinicalTreatmentDurationHelper.calculateInstallments(
      baseAmount: widget.totalAmount,
      count: 6,
    );
    final res9 = ClinicalTreatmentDurationHelper.calculateInstallments(
      baseAmount: widget.totalAmount,
      count: 9,
      applyTeaFor9: true,
    );

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0.5,
        leading: IconButton(
          key: const Key('p029_back_btn'),
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
          tooltip: 'Regresar',
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pago en Cuotas',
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
                          Text(
                            'TOTAL A FINANCIAR',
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
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF15803D),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Divider(height: 1, color: borderColor),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFF0284C7)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Financiamiento directo con la clínica según duración del tratamiento (${_formatDuration()}).',
                                  style: TextStyle(fontSize: 11, color: textMuted),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    Text(
                      'SELECCIONA TU MODALIDAD DE CUOTAS',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Opción 1: 3 Cuotas
                    _buildInstallmentCard(
                      key: const Key('p029_option_3_installments'),
                      radioKey: const Key('p029_radio_3'),
                      count: 3,
                      title: '3 Cuotas sin intereses',
                      amountPerMonth: res3.firstInstallmentAmount,
                      totalToPay: res3.totalAmount,
                      isAllowed: _eligibility.allow3,
                      disabledReason: 'Requiere tratamiento con duración > 3 meses.',
                      isDark: isDark,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      textDark: textDark,
                      textMuted: textMuted,
                    ),
                    const SizedBox(height: 12),

                    // Opción 2: 6 Cuotas
                    _buildInstallmentCard(
                      key: const Key('p029_option_6_installments'),
                      radioKey: const Key('p029_radio_6'),
                      count: 6,
                      title: '6 Cuotas sin intereses',
                      amountPerMonth: res6.firstInstallmentAmount,
                      totalToPay: res6.totalAmount,
                      isAllowed: _eligibility.allow6,
                      disabledReason: 'Requiere tratamiento con duración > 6 meses (duración actual: ${_formatDuration()}).',
                      isDark: isDark,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      textDark: textDark,
                      textMuted: textMuted,
                    ),
                    const SizedBox(height: 12),

                    // Opción 3: 9 Cuotas
                    _buildInstallmentCard(
                      key: const Key('p029_option_9_installments'),
                      radioKey: const Key('p029_radio_9'),
                      count: 9,
                      title: '9 Cuotas (+10% TEA)',
                      amountPerMonth: res9.firstInstallmentAmount,
                      totalToPay: res9.totalAmount,
                      isAllowed: _eligibility.allow9,
                      disabledReason: 'Requiere tratamiento con duración > 9 meses (duración actual: ${_formatDuration()}).',
                      badgeTag: '+10% TEA',
                      isDark: isDark,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      textDark: textDark,
                      textMuted: textMuted,
                    ),
                  ],
                ),
              ),
            ),

            // Barra inferior con botón de confirmación
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  key: const Key('p029_confirm_plan_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    final selectedResult = ClinicalTreatmentDurationHelper.calculateInstallments(
                      baseAmount: widget.totalAmount,
                      count: _selectedCount,
                      applyTeaFor9: true,
                    );
                    Navigator.pop(context, selectedResult);
                  },
                  child: Text(
                    'Confirmar Plan ($_selectedCount Cuotas)',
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

  Widget _buildInstallmentCard({
    required Key key,
    required Key radioKey,
    required int count,
    required String title,
    required double amountPerMonth,
    required double totalToPay,
    required bool isAllowed,
    required String disabledReason,
    String? badgeTag,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color textDark,
    required Color textMuted,
  }) {
    final isSelected = _selectedCount == count && isAllowed;

    return Material(
      color: isAllowed
          ? (isSelected
              ? (isDark ? const Color(0xFF0369A1).withValues(alpha: 0.2) : const Color(0xFFF0FDF4))
              : cardBg)
          : (isDark ? const Color(0xFF1E293B).withValues(alpha: 0.5) : const Color(0xFFF1F5F9)),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(14),
        onTap: isAllowed
            ? () {
                setState(() => _selectedCount = count);
              }
            : null,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF16A34A)
                  : (isAllowed ? borderColor : borderColor.withValues(alpha: 0.5)),
              width: isSelected ? 2.0 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Radio<int>(
                    key: radioKey,
                    value: count,
                    groupValue: isAllowed ? _selectedCount : -1,
                    activeColor: const Color(0xFF16A34A),
                    onChanged: isAllowed ? (val) => setState(() => _selectedCount = count) : null,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: isAllowed ? textDark : textMuted,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (badgeTag != null && isAllowed) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  badgeTag,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFB45309),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isAllowed
                              ? '$count cuotas mensuales de S/ ${amountPerMonth.toStringAsFixed(2)}'
                              : disabledReason,
                          style: TextStyle(
                            fontSize: 12,
                            color: isAllowed ? textMuted : const Color(0xFFDC2626),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isAllowed)
                    Text(
                      'S/ ${amountPerMonth.toStringAsFixed(2)}/m',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        color: isSelected ? const Color(0xFF15803D) : textDark,
                      ),
                    ),
                ],
              ),
              if (isAllowed) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.only(left: 48),
                  child: Text(
                    'Total acumulado a pagar: S/ ${totalToPay.toStringAsFixed(2)}',
                    style: TextStyle(fontSize: 11, color: textMuted),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
