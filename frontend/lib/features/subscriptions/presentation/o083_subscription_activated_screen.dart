import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class O083SubscriptionActivatedScreen extends StatelessWidget {
  final Map<String, dynamic>? data;

  const O083SubscriptionActivatedScreen({super.key, this.data});

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const primaryTeal = Color(0xFF0D9488);
    const borderColor = Color(0xFFE2E8F0);

    final plan = data?['plan'] as Map<String, dynamic>? ?? {
      'name': 'Plan Profesional (Premium)',
      'price_cents': 8900,
    };
    final lastFour = data?['card_last_four'] ?? '4242';
    final invoiceNumber = data?['checkout_result']?['invoice']?['invoice_number'] ??
        data?['checkout_result']?['invoice_number'] ??
        'FAC-2026-00001-A1B2';
    final paymentMethodDisplay = data?['method']?.toString() ??
        (data?['payment_method'] == 'YAPE'
            ? 'Yape (Autopago)'
            : 'Tarjeta terminada en $lastFour');

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: const Text(
          'Suscripción activada',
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
            // Ícono de confirmación exitosa
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: const Color(0xFFCCFBF1),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: primaryTeal.withValues(alpha: 0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: primaryTeal,
                size: 50,
              ),
            ),
            const SizedBox(height: 20),

            // Estado de suscripción activa
            const Text(
              '¡Suscripción Activada!',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: textDark,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tu membresía mensual está activa y todas las funciones clínicas han sido habilitadas.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: textMuted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 28),

            // Detalle del plan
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
                      const Text(
                        'DETALLE DE MEMBRESÍA',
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
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF86EFAC)),
                        ),
                        child: const Text(
                          'Activa',
                          style: TextStyle(
                            color: Color(0xFF166534),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildDetailRow('Plan contratado', plan['name'] ?? 'Plan Profesional (Premium)'),
                  const SizedBox(height: 10),
                  _buildDetailRow('Frecuencia', 'Mensual (Auto-renovable)'),
                  const SizedBox(height: 10),
                  _buildDetailRow('Monto cobrado', 'S/ 89.00'),
                  const SizedBox(height: 10),
                  _buildDetailRow('Método de pago', paymentMethodDisplay),
                  const SizedBox(height: 10),
                  _buildDetailRow('Comprobante SUNAT', invoiceNumber),
                ],
              ),
            ),

            const SizedBox(height: 36),

            // Botón "Consultar comprobante" (Figma O-083) -> Navega a O-087
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('view_receipt_button'),
                onPressed: () {
                  context.push('/settings/subscription/receipt', extra: {
                    'invoice_number': invoiceNumber,
                    'plan_name': plan['name'] ?? 'Plan Profesional Mensual',
                    'amount_soles': '89.00',
                  });
                },
                icon: const Icon(Icons.receipt_long_outlined, size: 20),
                label: const Text(
                  'Consultar comprobante',
                  style: TextStyle(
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

            // Botón "Volver al panel" (Figma O-083) -> Navega al Dashboard / Inicio
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('back_to_dashboard_button'),
                onPressed: () {
                  context.go('/dashboard');
                },
                icon: const Icon(Icons.home_outlined, size: 20),
                label: const Text(
                  'Volver al panel',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textDark,
                  side: const BorderSide(color: borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  backgroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
      ],
    );
  }
}
