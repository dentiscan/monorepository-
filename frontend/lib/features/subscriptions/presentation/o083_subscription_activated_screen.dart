import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import '../data/subscription_repository.dart';
import 'controllers/subscription_controller.dart';

class O083SubscriptionActivatedScreen extends StatefulWidget {
  final Map<String, dynamic>? data;

  const O083SubscriptionActivatedScreen({super.key, this.data});

  @override
  State<O083SubscriptionActivatedScreen> createState() =>
      _O083SubscriptionActivatedScreenState();
}

class _O083SubscriptionActivatedScreenState
    extends State<O083SubscriptionActivatedScreen> {
  bool _isRefreshing = false;

  Future<void> _handleBackToPanel() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);

    try {
      ProviderContainer? container;
      try {
        container = ProviderScope.containerOf(context, listen: false);
      } catch (_) {
        container = null;
      }

      if (container != null && !SubscriptionRepository.isDemoMode) {
        await container.read(subscriptionControllerProvider.notifier).fetchStatus(force: true);
        var subState = container.read(subscriptionControllerProvider);

        // Si el pago estuvo confirmado pero la vigencia aún figura bloqueada, ejecutar conciliación autorizada
        if (subState.isExpired || !subState.isActive) {
          await container.read(subscriptionControllerProvider.notifier).reconcileAndRefresh();
          subState = container.read(subscriptionControllerProvider);
        }

        if (!mounted) return;

        if (!subState.hasData && subState.errorMessage != null) {
          setState(() => _isRefreshing = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No se pudo confirmar tu membresía por conexión. Intenta nuevamente sin repetir el pago.',
              ),
              backgroundColor: Color(0xFFD97706),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        if (subState.isExpired || !subState.isActive) {
          setState(() => _isRefreshing = false);
          O005ClinicDashboardScreen.fromExpiredScreen = true;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'El backend aún reporta membresía pendiente o vencida. Modo solo lectura vigente.',
              ),
              backgroundColor: Color(0xFFB45309),
              behavior: SnackBarBehavior.floating,
            ),
          );
          context.go('/subscription/expired', extra: subState.data);
          return;
        }

        // Renovación confirmada por backend -> retirar bandera de solo lectura y recargar panel real
        O005ClinicDashboardScreen.fromExpiredScreen = false;
        await container.read(authControllerProvider.notifier).fetchProfile();
        await container.read(dashboardControllerProvider.notifier).loadDashboard();
      } else {
        O005ClinicDashboardScreen.fromExpiredScreen = false;
      }

      if (!mounted) return;
      context.go('/dashboard');
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final primaryTeal = isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final plan = data?['plan'] as Map<String, dynamic>? ?? {
      'name': 'Plan Profesional (Premium)',
      'price_cents': 8900,
    };
    final checkoutResult = data?['checkout_result'] as Map<String, dynamic>? ?? {};
    final subResult = checkoutResult['subscription'] as Map<String, dynamic>?;
    final paymentResult = checkoutResult['payment'] as Map<String, dynamic>?;
    final invoiceResult = checkoutResult['invoice'] as Map<String, dynamic>?;

    final paymentStatus = (paymentResult?['status'] ?? '').toString().toUpperCase();
    final isPending = (checkoutResult['requires_confirmation'] == true) ||
        (subResult != null && subResult['is_active'] != true) ||
        paymentStatus == 'PENDING' ||
        paymentStatus == 'PENDING_ACCREDITATION';

    final txnCode = paymentResult?['transaction_code']?.toString() ?? '';
    final paymentOrigin = checkoutResult['payment_origin']?.toString() ??
        subResult?['payment_origin']?.toString() ??
        (checkoutResult['is_demo'] == true ? 'DEMO' : '');
    final isQaSandbox = paymentOrigin == 'QA_SANDBOX' ||
        txnCode.startsWith('QA-SBX-') ||
        (subResult?['is_qa_sandbox_payment'] == true);
    final isDemo = checkoutResult['is_demo'] == true || paymentOrigin == 'DEMO';

    final lastFour = data?['card_last_four'] ??
        paymentResult?['card_last_four'] ??
        '4242';
    final invoiceNumber = invoiceResult?['invoice_number']?.toString() ??
        checkoutResult['invoice_number']?.toString() ??
        (isPending ? 'Pendiente de emisión' : 'FAC-2026-00001-A1B2');

    final int amountCents = (invoiceResult?['total_cents'] as num?)?.toInt() ??
        (paymentResult?['amount_cents'] as num?)?.toInt() ??
        (plan['price_cents'] as num?)?.toInt() ??
        8900;
    final amountSoles = checkoutResult['amount_soles']?.toString() ??
        (amountCents / 100.0).toStringAsFixed(2);

    final planCode = (plan['code'] ?? subResult?['plan']?['code'] ?? 'PRO_MONTHLY').toString().toUpperCase();
    final frequencyLabel = planCode.contains('ANNUAL') ? 'Anual' : 'Mensual';

    final paymentMethodDisplay = data?['method']?.toString() ??
        (data?['payment_method'] == 'YAPE'
            ? 'Yape (Autopago)'
            : 'Tarjeta terminada en $lastFour');

    final Color heroColor = isPending ? const Color(0xFFD97706) : primaryTeal;
    final Color heroBg = isPending
        ? (isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7))
        : (isDark ? const Color(0xFF134E4A) : const Color(0xFFCCFBF1));

    final String statusBadgeLabel = isPending
        ? 'Pendiente'
        : (isQaSandbox ? 'Activa (Prueba QA)' : (isDemo ? 'Activa (DEMO)' : 'Activa'));

    final String receiptRowLabel = (isQaSandbox || isDemo)
        ? 'Comprobante QA (No SUNAT)'
        : 'Comprobante electrónico';

    final String? customerName = invoiceResult?['customer_name']?.toString() ??
        data?['customer_name']?.toString();
    final String? customerEmail = data?['customer_email']?.toString();

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: Text(
          isPending ? 'Pago pendiente de confirmación' : 'Suscripción activada',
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
            // Ícono de confirmación o pendiente
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: heroBg,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: heroColor.withValues(alpha: 0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Icon(
                isPending ? Icons.hourglass_top_rounded : Icons.check_circle_rounded,
                color: heroColor,
                size: 50,
              ),
            ),
            const SizedBox(height: 20),

            // Estado de suscripción confirmada o pendiente
            Text(
              isPending ? 'Pago pendiente de confirmación' : '¡Suscripción Activada!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: textDark,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isPending
                  ? (checkoutResult['status_message']?.toString() ??
                      'Tu operación fue registrada y está pendiente de acreditación por la pasarela.')
                  : (isQaSandbox
                      ? 'Tu membresía QA Sandbox fue confirmada en el backend sin cobros reales con dinero.'
                      : 'Tu membresía $frequencyLabel está activa y todas las funciones clínicas han sido habilitadas.'),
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
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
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
                      Text(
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
                          color: isPending
                              ? (isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7))
                              : (isDark ? const Color(0xFF064E3B) : const Color(0xFFF0FDF4)),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isPending
                                ? (isDark ? const Color(0xFFD97706) : const Color(0xFFFCD34D))
                                : (isDark ? const Color(0xFF059669) : const Color(0xFF86EFAC)),
                          ),
                        ),
                        child: Text(
                          statusBadgeLabel,
                          style: TextStyle(
                            color: isPending
                                ? (isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E))
                                : (isDark ? const Color(0xFFA7F3D0) : const Color(0xFF166534)),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildDetailRow('Plan contratado', plan['name'] ?? 'Plan Profesional (Premium)', isDark: isDark),
                  const SizedBox(height: 10),
                  _buildDetailRow('Frecuencia', frequencyLabel, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildDetailRow('Monto', 'S/ $amountSoles', isDark: isDark),
                  const SizedBox(height: 10),
                  _buildDetailRow('Método de pago', paymentMethodDisplay, isDark: isDark),
                  const SizedBox(height: 10),
                  _buildDetailRow(receiptRowLabel, invoiceNumber, isDark: isDark),
                ],
              ),
            ),

            const SizedBox(height: 36),

            // Botón "Consultar comprobante" (Figma O-083) -> Navega a O-087
            if (!isPending)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  key: const Key('view_receipt_button'),
                  onPressed: () {
                    context.push('/settings/subscription/receipt', extra: {
                      'invoice_number': invoiceNumber,
                      'plan_name': plan['name'] ?? 'Plan Profesional Mensual',
                      'amount_soles': amountSoles,
                      'method': paymentMethodDisplay,
                      'customer_name': ?customerName,
                      'customer_email': ?customerEmail,
                      'is_qa_sandbox': isQaSandbox,
                      'is_demo': isDemo,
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
                    backgroundColor: isDark ? const Color(0xFF0D9488) : primaryTeal,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                ),
              ),

            if (!isPending) const SizedBox(height: 14),

            // Botón "Volver al panel" (Figma O-083) -> Sincroniza estado real y regresa al Dashboard
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('back_to_dashboard_button'),
                onPressed: _isRefreshing ? null : _handleBackToPanel,
                icon: _isRefreshing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: textDark),
                      )
                    : const Icon(Icons.home_outlined, size: 20),
                label: Text(
                  _isRefreshing ? 'Verificando estado...' : 'Volver al panel',
                  style: const TextStyle(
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

  Widget _buildDetailRow(String label, String value, {bool isDark = false}) {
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
