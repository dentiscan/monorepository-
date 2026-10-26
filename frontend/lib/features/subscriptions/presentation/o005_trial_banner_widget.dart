import 'package:flutter/material.dart';
import '../data/subscription_repository.dart';

class O005TrialBannerWidget extends StatefulWidget {
  final VoidCallback? onUpgradeTap;

  const O005TrialBannerWidget({super.key, this.onUpgradeTap});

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
    _loadStatus();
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

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _status == null) return const SizedBox.shrink();

    final isTrial = _status!['is_trial'] == true;
    final isWarning = _status!['is_warning'] == true;
    final isReadOnly = _status!['is_read_only'] == true;
    final isActive = _status!['is_active'] == true;
    final daysRemaining = _status!['days_remaining'] ?? 0;
    final monthsRemaining = _status!['months_remaining'] ?? 0;

    // HU0034 CA3: If paid subscriber (not trial) and active, banner disappears
    if (!isTrial && isActive && !isReadOnly) {
      return const SizedBox.shrink();
    }

    Color bgColor;
    Color borderColor;
    Color textColor;
    IconData icon;
    String title;
    String message;
    String buttonText;

    if (isReadOnly) {
      // HU0038: Modo solo lectura
      bgColor = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFF87171);
      textColor = const Color(0xFF991B1B);
      icon = Icons.lock_clock;
      title = 'Modo Sólo Lectura (Suscripción Vencida)';
      message = 'Su período de prueba o suscripción ha vencido. Regularice su pago para habilitar nuevas citas y órdenes.';
      buttonText = 'Renovar Plan';
    } else if (isWarning) {
      // HU0034 CA2: Alerta roja de vencimiento próximo (<= 3 días)
      bgColor = const Color(0xFFFFF1F2);
      borderColor = const Color(0xFFFDA4AF);
      textColor = const Color(0xFFBE123C);
      icon = Icons.warning_amber_rounded;
      title = '¡Atención! Su prueba gratuita está por finalizar';
      message = 'Le quedan únicamente $daysRemaining días de prueba. Revise los planes de suscripción para mantener el acceso completo.';
      buttonText = 'Ver Planes';
    } else {
      // HU0034 CA1: Conteo regresivo normal (banner verde/teal)
      bgColor = const Color(0xFFF0FDF4);
      borderColor = const Color(0xFF86EFAC);
      textColor = const Color(0xFF166534);
      icon = Icons.verified;
      title = 'Período de Prueba Profesional Activo';
      message = 'Le quedan $daysRemaining días ($monthsRemaining meses) gratuitos de su plan TRIAL.';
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
          ElevatedButton(
            onPressed: () {
              if (widget.onUpgradeTap != null) {
                widget.onUpgradeTap!();
              } else {
                Navigator.of(context).pushNamed('/settings/subscription/plans');
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: textColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(buttonText),
          ),
        ],
      ),
    );
  }
}
