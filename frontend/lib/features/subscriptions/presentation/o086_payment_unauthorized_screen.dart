import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';

class O086PaymentUnauthorizedScreen extends StatelessWidget {
  final Map<String, dynamic>? data;

  const O086PaymentUnauthorizedScreen({super.key, this.data});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    const redAlert = Color(0xFFDC2626);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final errorMessage = data?['error_message'] ??
        'La tarjeta fue rechazada por la entidad bancaria. Por favor intente con otra tarjeta o medio de pago.';
    final plan = data?['plan'] as Map<String, dynamic>? ?? {
      'name': 'Plan Profesional (Premium)',
      'price_cents': 8900,
    };
    final method = data?['method']?.toString() ?? 'Tarjeta de Débito / Crédito';
    final isYape = method.toLowerCase().contains('yape');

    final isPatient = data?['is_patient'] == true;
    final errorType = (data?['error_type'] ?? 'DECLINED').toString().toUpperCase();
    final responseCode = data?['response_code']?.toString() ??
        (errorType == 'POLICY_BLOCKED'
            ? 'BLOQUEO POLÍTICA PO'
            : errorType == 'GATEWAY_UNAVAILABLE'
                ? 'HTTP 503 - PASARELA NO DISPONIBLE'
                : errorType == 'NETWORK_ERROR'
                    ? 'ERROR DE CONEXIÓN'
                    : errorType == 'VALIDATION_ERROR'
                        ? 'HTTP 400 - VALIDACIÓN'
                        : 'HTTP 402 - DECLINED');
    final statusBadgeText = errorType == 'POLICY_BLOCKED'
        ? 'Restringido PO'
        : errorType == 'GATEWAY_UNAVAILABLE'
            ? 'No Disponible'
            : errorType == 'NETWORK_ERROR'
                ? 'Sin Conexión'
                : errorType == 'VALIDATION_ERROR'
                    ? 'Datos Inválidos'
                    : 'Rechazado';
    final planCents = plan['price_cents'] as int? ?? 8900;
    final dynamicSubAmount = data?['amount_soles']?.toString() ?? (planCents / 100.0).toStringAsFixed(2);
    final conceptLabel = isPatient ? 'Tratamiento' : 'Membresía';
    final conceptValue = isPatient
        ? (data?['concept']?.toString() ?? 'Tratamiento Odontológico · Plan #TX-01')
        : (plan['name'] ?? 'Plan Profesional Mensual');
    final amountValue = isPatient
        ? (data?['amount_soles'] != null ? 'S/ ${data!['amount_soles']}' : 'S/ 100.00')
        : 'S/ $dynamicSubAmount';

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: Text(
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
                color: isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: redAlert.withValues(alpha: 0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(
                Icons.error_outline_rounded,
                color: isDark ? const Color(0xFFF87171) : redAlert,
                size: 50,
              ),
            ),
            const SizedBox(height: 20),

            // Título
            Text(
              'Pago no autorizado',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: textDark,
                letterSpacing: -0.5,
              ),
            ),
            if (isPatient) ...[
              const SizedBox(height: 4),
              Text(
                'Pago No Realizado',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: redAlert,
                ),
              ),
            ],
            const SizedBox(height: 8),

            // Mensaje de pago rechazado / no autorizado
            Text(
              errorMessage,
              textAlign: TextAlign.center,
              style: TextStyle(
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
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: isDark ? const Color(0xFF991B1B) : const Color(0xFFFECACA)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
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
                          color: isDark ? const Color(0xFF450A0A) : const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isDark ? const Color(0xFF991B1B) : const Color(0xFFFCA5A5)),
                        ),
                        child: Text(
                          statusBadgeText,
                          style: TextStyle(
                            color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildRow(conceptLabel, conceptValue, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Método intentado', method, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Importe intentado', amountValue, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow('Código de respuesta', responseCode, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildRow(
                    'Sugerencia',
                    errorType == 'POLICY_BLOCKED'
                        ? 'Los pagos reales están deshabilitados por política de seguridad del Product Owner.'
                        : errorType == 'GATEWAY_UNAVAILABLE'
                            ? 'Verifique el estado de la pasarela QA/Sandbox o cambie de método.'
                            : errorType == 'NETWORK_ERROR'
                                ? 'Compruebe su conexión e intente nuevamente.'
                                : (isYape
                                    ? 'Verifique el código en Yape o genere un nuevo código'
                                    : 'Verifique saldo o intente con otra tarjeta'),
                    isDark: isDark,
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
                  if (isPatient) {
                    if (isYape) {
                      context.pushReplacement('/patient/payments/link-yape', extra: data);
                    } else {
                      context.pushReplacement('/patient/payments/add-card', extra: data);
                    }
                  } else {
                    if (isYape) {
                      context.pushReplacement('/settings/subscription/yape', extra: plan);
                    } else {
                      context.pushReplacement('/settings/subscription/card', extra: plan);
                    }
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
                  backgroundColor: isDark ? AppColors.figmaDarkCardElevated : const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  side: isDark ? const BorderSide(color: AppColors.figmaDarkBorder) : BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Botón "Cambiar método" (Figma O-086) -> Regresa a selección de método
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('change_method_button'),
                onPressed: () {
                  if (isPatient) {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      context.pushReplacement('/patient/payments/treatment-payment', extra: data);
                    }
                  } else {
                    context.pushReplacement('/settings/subscription/checkout', extra: plan);
                  }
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
                  side: BorderSide(color: borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  backgroundColor: cardBg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value, {bool isDark = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 13, color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A),
            ),
          ),
        ),
      ],
    );
  }
}
