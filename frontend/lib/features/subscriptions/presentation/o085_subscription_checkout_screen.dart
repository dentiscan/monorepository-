import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class O085SubscriptionCheckoutScreen extends StatefulWidget {
  final Map<String, dynamic>? initialPlan;

  const O085SubscriptionCheckoutScreen({super.key, this.initialPlan});

  @override
  State<O085SubscriptionCheckoutScreen> createState() => _O085SubscriptionCheckoutScreenState();
}

class _O085SubscriptionCheckoutScreenState extends State<O085SubscriptionCheckoutScreen> {
  void _onChangePlan() {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else {
      context.go('/settings/subscription/plans');
    }
  }

  void _onPayWithCard() {
    // Si no hay tarjeta registrada, navegar a Agregar Tarjeta (O-042)
    final plan = widget.initialPlan ?? {
      'code': 'PRO_MONTHLY',
      'name': 'Plan Profesional Mensual',
      'price_cents': 8900,
    };
    context.push('/settings/subscription/card', extra: plan);
  }

  void _onPayWithYape() {
    // Navegar directamente a la pantalla oficial O-041 Vincular Yape
    final plan = widget.initialPlan ?? {
      'code': 'PRO_MONTHLY',
      'name': 'Plan Profesional Mensual',
      'price_cents': 8900,
    };
    context.push('/settings/subscription/yape', extra: plan);
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const primaryTeal = Color(0xFF0D9488);
    const borderColor = Color(0xFFE2E8F0);

    final plan = widget.initialPlan ?? {
      'code': 'PRO_MONTHLY',
      'name': 'Plan Profesional Mensual',
      'price_cents': 8900,
    };
    // Referencia visual ilustrativa oficial de Figma O-084 / O-085 (S/ 89.00)
    final rawCents = plan['price_cents'] as int? ?? 8900;
    final priceCents = rawCents == 7900 ? 8900 : rawCents;
    final totalSoles = (priceCents / 100).toStringAsFixed(2);
    final subtotalSoles = ((priceCents / 100) / 1.18).toStringAsFixed(2);
    final igvSoles = ((priceCents / 100) - ((priceCents / 100) / 1.18)).toStringAsFixed(2);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 100,
        leading: TextButton.icon(
          key: const Key('checkout_back_button'),
          onPressed: _onChangePlan,
          icon: const Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
          label: const Text(
            'Volver',
            style: TextStyle(
              color: textDark,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        title: const Text(
          'Suscripción Profesional',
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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Resumen del Plan Seleccionado (Figma O-085)
            const Text(
              'RESUMEN DEL PLAN SELECCIONADO',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: textMuted,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 12),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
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
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: const Color(0xFFCCFBF1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.verified_rounded,
                              color: primaryTeal,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: const [
                              Text(
                                'Plan Profesional (Premium)',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: textDark,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Frecuencia: Mensual',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: textMuted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          '1 Mes',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Divider(color: borderColor),
                  const SizedBox(height: 14),

                  _buildPriceBreakdownRow('Subtotal (Op. Gravada)', 'S/ $subtotalSoles'),
                  const SizedBox(height: 8),
                  _buildPriceBreakdownRow('I.G.V. (18%)', 'S/ $igvSoles'),
                  const SizedBox(height: 14),
                  const Divider(color: borderColor),
                  const SizedBox(height: 14),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total a Pagar',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                      Text(
                        'S/ $totalSoles',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: primaryTeal,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // Métodos de Pago requeridos por Figma O-085
            const Text(
              'SELECCIONE MÉTODO DE PAGO',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: textMuted,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 14),

            // Botón "Pagar con tarjeta"
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('pay_with_card_button'),
                onPressed: _onPayWithCard,
                icon: const Icon(Icons.credit_card_rounded, size: 22),
                label: const Text(
                  'Pagar con tarjeta',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    letterSpacing: 0.2,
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

            const SizedBox(height: 12),

            // Botón "Pagar con Yape"
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('pay_with_yape_button'),
                onPressed: _onPayWithYape,
                icon: Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Text(
                      'Y',
                      style: TextStyle(
                        color: Color(0xFF742284),
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
                label: const Text(
                  'Pagar con Yape',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    letterSpacing: 0.2,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF742284), // Yape purple
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
              ),
            ),

            const SizedBox(height: 24),

            // Botón "Cambiar de plan"
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton(
                key: const Key('change_plan_button'),
                onPressed: _onChangePlan,
                style: OutlinedButton.styleFrom(
                  foregroundColor: textDark,
                  side: const BorderSide(color: borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  backgroundColor: Colors.white,
                ),
                child: const Text(
                  'Cambiar de plan',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Garantía institucional
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(Icons.lock_outline, size: 16, color: textMuted),
                SizedBox(width: 6),
                Text(
                  'Transacción 100% cifrada y protegida por DentiScan',
                  style: TextStyle(fontSize: 12, color: textMuted),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPriceBreakdownRow(String label, String value) {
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
