import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';

/// Modal informativo profesional cuando se intenta una operación restringida
/// con período de prueba o membresía finalizada en modo solo lectura.
class MembershipRestrictionDialog {
  static bool _isShowing = false;

  /// Retorna si el modal se encuentra actualmente visible para evitar apilamientos.
  static bool get isShowing => _isShowing;

  static Future<void> show(
    BuildContext context, {
    String? operationName,
    bool isTrial = true,
    Map<String, dynamic>? subscriptionData,
    VoidCallback? onRenew,
  }) async {
    // Protección contra apilamiento o llamadas concurrentes
    if (_isShowing) return;
    _isShowing = true;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Determinar si es prueba gratuita o membresía pagada
    final actualIsTrial = subscriptionData != null
        ? (subscriptionData['is_trial'] == true ||
            (subscriptionData['plan']?['code'] ?? '').toString().toUpperCase() == 'TRIAL')
        : isTrial;

    final title = actualIsTrial
        ? 'Tu período de prueba ha finalizado'
        : 'Tu membresía ha finalizado';

    const description =
        'Tu cuenta se encuentra en modo solo lectura. Para realizar nuevas operaciones clínicas, renueva tu membresía.';

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (ctx) => AlertDialog(
          backgroundColor: isDark ? AppColors.figmaDarkCardElevated : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.lock_clock_outlined,
                  color: Color(0xFFD97706),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (operationName != null && operationName.trim().isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF27272A) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.block,
                        size: 14,
                        color: isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          operationName.trim(),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text(
                description,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF475569),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'Seguir consultando',
                style: TextStyle(
                  color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEA580C),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                if (onRenew != null) {
                  onRenew();
                } else {
                  context.push('/settings/subscription/plans');
                }
              },
              child: const Text(
                'Renovar membresía',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    } finally {
      _isShowing = false;
    }
  }
}

/// Función auxiliar para compatibilidad hacia atrás
void showMembershipRestrictionDialog(
  BuildContext context, {
  required String operationName,
  Map<String, dynamic>? subscriptionData,
}) {
  final isTrial = subscriptionData?['is_trial'] ?? true;
  MembershipRestrictionDialog.show(
    context,
    operationName: operationName,
    isTrial: isTrial == true,
    subscriptionData: subscriptionData,
  );
}

/// Función principal recomendada para mostrar el aviso profesional de membresía
void showMembershipRestrictionNotice(
  BuildContext context, {
  String? operationName,
  bool isTrial = true,
  Map<String, dynamic>? subscriptionData,
  VoidCallback? onRenew,
}) {
  MembershipRestrictionDialog.show(
    context,
    operationName: operationName,
    isTrial: isTrial,
    subscriptionData: subscriptionData,
    onRenew: onRenew,
  );
}
