import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../data/subscription_repository.dart';

/// Banner dinámico de estado de prueba y membresía para el Dashboard Clínico (Figma O-005).
/// Admite tanto inyección reactiva desde Riverpod (subscriptionData) como consulta autónoma.
class O005TrialBannerWidget extends StatefulWidget {
  final VoidCallback? onUpgradeTap;
  final Map<String, dynamic>? subscriptionData;

  const O005TrialBannerWidget({
    super.key,
    this.onUpgradeTap,
    this.subscriptionData,
  });

  @override
  State<O005TrialBannerWidget> createState() => _O005TrialBannerWidgetState();
}

class _O005TrialBannerWidgetState extends State<O005TrialBannerWidget> {
  final _repository = SubscriptionRepository();
  Map<String, dynamic>? _status;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    if (widget.subscriptionData != null) {
      _status = widget.subscriptionData;
      _isLoading = false;
    } else {
      _loadStatus();
    }
  }

  @override
  void didUpdateWidget(O005TrialBannerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.subscriptionData != oldWidget.subscriptionData) {
      setState(() {
        _status = widget.subscriptionData;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadStatus() async {
    try {
      final res = await _repository.getStatus();
      if (mounted) {
        setState(() {
          _status = res;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _formatDate(DateTime date) {
    const months = [
      'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
      'Jul', 'Ago', 'Set', 'Oct', 'Nov', 'Dic'
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final effectiveData = widget.subscriptionData ?? _status;

    if (_isLoading && effectiveData == null) {
      return const SizedBox.shrink();
    }
    if (effectiveData == null) {
      return const SizedBox.shrink();
    }

    final plan = effectiveData['plan'] as Map<String, dynamic>?;
    final planCode = (plan?['code'] ?? '').toString().toUpperCase();
    final isTrial = effectiveData['is_trial'] == true || planCode == 'TRIAL';
    final isWarning = effectiveData['is_warning'] == true;
    final isReadOnly = effectiveData['is_read_only'] == true;
    final status = (effectiveData['status'] ?? '').toString().toUpperCase();
    final isActive = effectiveData['is_active'] == true;
    final isExpired = isReadOnly || status == 'EXPIRED';
    final isCancelled = effectiveData['is_cancelled'] == true || status == 'CANCELLED';
    final daysRemaining = effectiveData['days_remaining'] as int? ?? 0;
    final monthsRemaining = effectiveData['months_remaining'] as int? ?? 0;

    final endDateStr = effectiveData['end_date'] as String?;
    DateTime? endDate;
    if (endDateStr != null) {
      endDate = DateTime.tryParse(endDateStr)?.toLocal();
    }
    final formattedEndDate = endDate != null ? _formatDate(endDate) : '';

    // Si es suscriptor pagado activo y no está vencido ni cancelado, ocultar banner
    if (!isTrial && isActive && !isReadOnly && !isCancelled && !isExpired) {
      return const SizedBox.shrink();
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color bgColor;
    Color borderColor;
    Color textColor;
    Color btnBgColor;
    IconData icon;
    String title;
    String message;
    String buttonText;

    if (isReadOnly || isExpired) {
      // HU0038 / O-082: Modo solo lectura
      bgColor = isDark ? const Color(0xFF450A0A).withValues(alpha: 0.6) : const Color(0xFFFEF2F2);
      borderColor = isDark ? const Color(0xFFDC2626) : const Color(0xFFF87171);
      textColor = isDark ? const Color(0xFFFCA5A5) : const Color(0xFF991B1B);
      btnBgColor = isDark ? const Color(0xFFDC2626) : const Color(0xFF991B1B);
      icon = Icons.lock_clock;
      title = 'Modo Sólo Lectura (Suscripción Vencida)';
      message =
          'Su período de prueba o suscripción ha vencido. Las operaciones profesionales están en modo sólo lectura.';
      buttonText = 'Renovar Plan';
    } else if (isCancelled) {
      // Suscripción cancelada con período pagado restante (Caso D)
      bgColor = isDark ? const Color(0xFF451A03).withValues(alpha: 0.6) : const Color(0xFFFFFBEB);
      borderColor = isDark ? const Color(0xFFD97706) : const Color(0xFFFDE68A);
      textColor = isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309);
      btnBgColor = isDark ? const Color(0xFFD97706) : const Color(0xFFB45309);
      icon = Icons.event_busy_rounded;
      title = 'Renovación de Membresía Cancelada';
      message = formattedEndDate.isNotEmpty
          ? 'Acceso activo hasta el $formattedEndDate ($daysRemaining días). No habrá cobros automáticos.'
          : 'Acceso activo por $daysRemaining días restantes.';
      buttonText = 'Reactivar';
    } else if (isWarning || (daysRemaining <= 3 && daysRemaining >= 0)) {
      // HU0034 CA2: Alerta roja de vencimiento próximo (<= 3 días)
      bgColor = isDark ? const Color(0xFF4C0519).withValues(alpha: 0.6) : const Color(0xFFFFF1F2);
      borderColor = isDark ? const Color(0xFFF43F5E) : const Color(0xFFFDA4AF);
      textColor = isDark ? const Color(0xFFFECDD3) : const Color(0xFFBE123C);
      btnBgColor = isDark ? const Color(0xFFE11D48) : const Color(0xFFBE123C);
      icon = Icons.warning_amber_rounded;
      title = '¡Atención! Su prueba gratuita está por finalizar';
      message =
          'Le quedan únicamente $daysRemaining días de prueba. Revise los planes de suscripción para mantener el acceso completo.';
      buttonText = 'Ver Planes';
    } else {
      // HU0034 CA1: Conteo regresivo normal (banner verde/teal según datos reales del backend)
      bgColor = isDark ? const Color(0xFF064E3B).withValues(alpha: 0.6) : const Color(0xFFF0FDF4);
      borderColor = isDark ? const Color(0xFF059669) : const Color(0xFF86EFAC);
      textColor = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF166534);
      btnBgColor = isDark ? const Color(0xFF059669) : const Color(0xFF166534);
      icon = Icons.verified;
      title = 'Período de Prueba Profesional Activo';
      message = formattedEndDate.isNotEmpty
          ? 'Le quedan $daysRemaining días ($monthsRemaining meses) gratuitos de su plan TRIAL (vence el $formattedEndDate).'
          : 'Le quedan $daysRemaining días ($monthsRemaining meses) gratuitos de su plan TRIAL.';
      buttonText = 'Ver Planes';
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, color: textColor, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 12,
                    color: textColor.withValues(alpha: 0.9),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Botones de acción contextuales
          if (isReadOnly || isExpired) ...[
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 32,
                  child: OutlinedButton(
                    key: const Key('o005_trial_banner_view_status_button'),
                    onPressed: () {
                      context.push('/subscription/expired', extra: effectiveData);
                    },
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: borderColor),
                      foregroundColor: textColor,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: const Text('Ver Estado'),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 32,
                  child: ElevatedButton(
                    key: const Key('o005_trial_banner_action_button'),
                    onPressed: () {
                      if (widget.onUpgradeTap != null) {
                        widget.onUpgradeTap!();
                      } else {
                        context.push('/settings/subscription/plans');
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: btnBgColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                    child: const Text('Renovar Plan'),
                  ),
                ),
              ],
            ),
          ] else ...[
            ElevatedButton(
              key: const Key('o005_trial_banner_action_button'),
              onPressed: () {
                if (widget.onUpgradeTap != null) {
                  widget.onUpgradeTap!();
                } else {
                  context.push('/settings/subscription/plans');
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: btnBgColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(buttonText),
            ),
          ],
        ],
      ),
    );
  }
}
