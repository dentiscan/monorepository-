import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class O086PaymentUnauthorizedScreen extends StatelessWidget {
  final Map<String, dynamic>? data;

  const O086PaymentUnauthorizedScreen({super.key, this.data});

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const redAlert = Color(0xFFDC2626);
    const borderColor = Color(0xFFE2E8F0);

    final errorMessage = data?['error_message'] ??
        'La tarjeta fue rechazada por la entidad bancaria. Por favor intente con otra tarjeta o medio de pago.';
    final plan = data?['plan'] as Map<String, dynamic>? ?? {
      'name': 'Plan Profesional (Premium)',
      'price_cents': 8900,
    };
    final method = data?['method']?.toString() ?? 'Tarjeta de Débito / Crédito';
    final isYape = method.toLowerCase().contains('yape');

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: const Text(
          'Pago no autorizado',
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
            // Ícono de pago rechazado / error
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: redAlert.withValues(alpha: 0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: redAlert,
                size: 50,
              ),
            ),
            const SizedBox(height: 20),

            // Título
            const Text(
              'Pago no autorizado',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: textDark,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),

            // Mensaje de pago rechazado / no autorizado
            Text(
              errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                color: textMuted,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 28),

            // Detalle de la transacción fallida
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFECACA)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'ESTADO DE LA OPERACIÓN',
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
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: const Text(
                          'Rechazado',
                          style: TextStyle(
                            color: Color(0xFF991B1B),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildRow('Membresía', plan['name'] ?? 'Plan Profesional Mensual'),
                  const SizedBox(height: 10),
                  _buildRow('Método intentado', method),
                  const SizedBox(height: 10),
                  _buildRow('Importe intentado', 'S/ 89.00'),
                  const SizedBox(height: 10),
                  _buildRow('Código de respuesta', 'HTTP 402 - DECLINED'),
                  const SizedBox(height: 10),
                  _buildRow(
                    'Sugerencia',
                    isYape
                        ? 'Verifique el código en Yape o genere un nuevo código'
                        : 'Verifique saldo o intente con otra tarjeta',
                  ),
                ],
              ),
            ),

            const SizedBox(height: 36),

            // Botón "Reintentar pago" (Figma O-086) -> Vuelve al método según el utilizado (O-042 o O-041)
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                key: const Key('retry_payment_button'),
                onPressed: () {
                  if (isYape) {
                    context.pushReplacement('/settings/subscription/yape', extra: plan);
                  } else {
                    context.pushReplacement('/settings/subscription/card', extra: plan);
                  }
                },
                icon: const Icon(Icons.refresh_rounded, size: 20),
                label: const Text(
                  'Reintentar pago',
                  style: TextStyle(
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

            // Botón "Cambiar método" (Figma O-086) -> Regresa a O-085
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('change_method_button'),
                onPressed: () {
                  context.pushReplacement('/settings/subscription/checkout', extra: plan);
                },
                icon: const Icon(Icons.payment_rounded, size: 20),
                label: const Text(
                  'Cambiar método',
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

  Widget _buildRow(String label, String value) {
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
