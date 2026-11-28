import 'package:flutter/material.dart';

/// Modal Oficial Figma: P-065 · Plan actualizado / Nueva versión del presupuesto (nodo 1984:980)
/// Desplegado cuando el paciente intenta revisar o aceptar una versión histórica de un presupuesto
/// que ha sido sustituido por una versión más reciente, o cuando el backend responde HTTP 409 Conflict (BUDGET_SUPERSEDED).
class P065OutdatedPlanModal extends StatelessWidget {
  final int historicalVersion;
  final String historicalBudgetId;
  final int currentVersion;
  final String currentBudgetId;
  final double currentTotalAmount;
  final VoidCallback onReviewCurrentVersion;
  final VoidCallback onViewHistoricalPlan;

  const P065OutdatedPlanModal({
    super.key,
    required this.historicalVersion,
    required this.historicalBudgetId,
    required this.currentVersion,
    required this.currentBudgetId,
    required this.currentTotalAmount,
    required this.onReviewCurrentVersion,
    required this.onViewHistoricalPlan,
  });

  static Future<void> show({
    required BuildContext context,
    required int historicalVersion,
    required String historicalBudgetId,
    required int currentVersion,
    required String currentBudgetId,
    required double currentTotalAmount,
    required VoidCallback onReviewCurrentVersion,
    required VoidCallback onViewHistoricalPlan,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => P065OutdatedPlanModal(
        historicalVersion: historicalVersion,
        historicalBudgetId: historicalBudgetId,
        currentVersion: currentVersion,
        currentBudgetId: currentBudgetId,
        currentTotalAmount: currentTotalAmount,
        onReviewCurrentVersion: onReviewCurrentVersion,
        onViewHistoricalPlan: onViewHistoricalPlan,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final cardBgColor = isDark ? const Color(0xFF1E293B) : Colors.white;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      contentPadding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // A. Encabezado Figma P-065
              Center(
                child: Column(
                  children: [
                    Text(
                      'Plan actualizado',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                        color: textDark,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'DENTISCAN · PACIENTE',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                        color: textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // B. Tarjeta amarilla de advertencia Figma P-065
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF78350F).withValues(alpha: 0.35) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0xFFB45309) : const Color(0xFFFDE68A),
                    width: 1.2,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.update_rounded,
                          color: Color(0xFFD97706),
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Hay una nueva versión del presupuesto',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF92400E),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'La propuesta anterior queda sin vigencia y debe revisarse de nuevo.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFFB45309),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // C. Rótulo «DETALLE» Figma P-065
              Text(
                'DETALLE',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                  color: textMuted,
                ),
              ),
              const SizedBox(height: 6),

              // Tarjeta blanca con 3 secciones divididas por separadores horizontales
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: cardBgColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor, width: 1.1),
                ),
                child: Column(
                  children: [
                    // Sección 1: Versión anterior
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Versión anterior',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'V$historicalVersion · No aceptable',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textMuted,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 14, color: borderColor),

                    // Sección 2: Versión vigente
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Versión vigente',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'V$currentVersion · S/ ${currentTotalAmount.toStringAsFixed(2)}',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 14, color: borderColor),

                    // Sección 3: Estado
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Estado',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Flexible(
                          child: Text(
                            'Esperando tu aprobación',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFEA580C),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // D. Botón principal naranja: «Revisar versión [N]» Figma P-065
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  key: const Key('p065_review_current_version_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEA580C),
                    foregroundColor: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    onReviewCurrentVersion();
                  },
                  child: Text(
                    'Revisar versión $currentVersion',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // E. Botón secundario naranja sutil: «Consultar plan» Figma P-065
              SizedBox(
                width: double.infinity,
                height: 42,
                child: OutlinedButton(
                  key: const Key('p065_view_historical_plan_btn'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    foregroundColor: const Color(0xFFEA580C),
                    side: const BorderSide(color: Color(0xFFFED7AA), width: 1.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    onViewHistoricalPlan();
                  },
                  child: const Text(
                    'Consultar plan',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
