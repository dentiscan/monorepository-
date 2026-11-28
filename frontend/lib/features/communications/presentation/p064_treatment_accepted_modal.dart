import 'package:flutter/material.dart';

/// Modal Oficial Figma: P-064 · Confirmar tratamiento / Plan aceptado (nodos 1984:952 y 1984:1008)
/// Desplegado cuando el paciente confirma formalmente la aceptación de una versión vigente
/// y el backend responde HTTP 200 OK guardando la identidad y timestamp de aceptación.
class P064TreatmentAcceptedModal extends StatelessWidget {
  final String planId;
  final int version;
  final int procedureCount;
  final double totalAmount;
  final VoidCallback onContinueToPayment;
  final VoidCallback onViewMyPlan;

  const P064TreatmentAcceptedModal({
    super.key,
    required this.planId,
    required this.version,
    required this.procedureCount,
    required this.totalAmount,
    required this.onContinueToPayment,
    required this.onViewMyPlan,
  });

  static Future<void> show({
    required BuildContext context,
    required String planId,
    required int version,
    required int procedureCount,
    required double totalAmount,
    required VoidCallback onContinueToPayment,
    required VoidCallback onViewMyPlan,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => P064TreatmentAcceptedModal(
        planId: planId,
        version: version,
        procedureCount: procedureCount,
        totalAmount: totalAmount,
        onContinueToPayment: onContinueToPayment,
        onViewMyPlan: onViewMyPlan,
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

    // Identificador visual limpio del plan
    final cleanShortId = planId.isNotEmpty
        ? (planId.length > 8 ? planId.substring(0, 8).toUpperCase() : planId.toUpperCase())
        : 'TX-$version';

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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // A. Encabezado Figma P-064
              Text(
                'Confirmar tratamiento',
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
                'DENTISCAN AI · SALUD BUCAL',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                  color: textMuted,
                ),
              ),
              const SizedBox(height: 12),

              // B. Tarjeta principal verde con check Figma P-064
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF064E3B).withValues(alpha: 0.35) : const Color(0xFFDCFCE7),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark ? const Color(0xFF059669) : const Color(0xFFBBF7D0),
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
                          Icons.check_rounded,
                          color: Color(0xFF16A34A),
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '¡Plan de tratamiento aceptado!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF15803D),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tu odontólogo recibió la confirmación. Puedes consultar los procedimientos y continuar con el pago.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF166534),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // C. Tarjeta blanca con 3 apartados separados por divisores Figma P-064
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
                    // Apartado 1: N.º del plan
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'N.º del plan',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Plan v$version · #$cleanShortId',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 14, color: borderColor),

                    // Apartado 2: Procedimientos
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Procedimientos',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '$procedureCount tratamiento${procedureCount == 1 ? '' : 's'}',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 14, color: borderColor),

                    // Apartado 3: Presupuesto
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Presupuesto',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: textMuted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'S/ ${totalAmount.toStringAsFixed(2)}',
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF15803D),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // D. Botón principal: «Continuar al pago»
              SizedBox(
                key: const Key('p076_continue_to_payment_btn'),
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  key: const Key('p064_continue_to_payment_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    onContinueToPayment();
                  },
                  child: const Text(
                    'Continuar al pago',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // E. Botón secundario: «Consultar mi plan»
              SizedBox(
                width: double.infinity,
                height: 42,
                child: OutlinedButton(
                  key: const Key('p064_view_my_plan_btn'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    foregroundColor: const Color(0xFF0284C7),
                    side: const BorderSide(color: Color(0xFFBAE6FD), width: 1.2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    onViewMyPlan();
                  },
                  child: const Text(
                    'Consultar mi plan',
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
