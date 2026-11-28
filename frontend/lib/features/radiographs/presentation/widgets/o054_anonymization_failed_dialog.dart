import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';

/// O-054 · Anonimización fallida (Figma Node 1984:74061)
/// Bloquea el envío al motor de inferencia cuando falla el proceso de sanitización PHI.
class O054AnonymizationFailedDialog extends StatelessWidget {
  final String? errorMessage;
  final VoidCallback onRetry;
  final VoidCallback? onReturn;

  const O054AnonymizationFailedDialog({
    super.key,
    this.errorMessage,
    required this.onRetry,
    this.onReturn,
  });

  static Future<void> show({
    required BuildContext context,
    String? errorMessage,
    required VoidCallback onRetry,
    VoidCallback? onReturn,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => O054AnonymizationFailedDialog(
        errorMessage: errorMessage,
        onRetry: onRetry,
        onReturn: onReturn,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1E293B);
    final textSecondary = isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);

    return Dialog(
      backgroundColor: cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.security_update_warning_rounded,
                color: Color(0xFFEF4444),
                size: 44,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'O-054 · Anonimización fallida',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'No fue posible sanitizar ni validar los metadatos sensibles de la placa (PHI). Por gobernanza bioética y privacidad del paciente, se bloquea el procesamiento de IA.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            if (errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                ),
                child: Text(
                  errorMessage!,
                  style: const TextStyle(color: Color(0xFFEF4444), fontSize: 11),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                key: const Key('o054_retry_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  onRetry();
                },
                icon: const Icon(Icons.refresh, size: 20),
                label: const Text(
                  'Reintentar anonimización',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                key: const Key('o054_return_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textSecondary,
                  side: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  if (onReturn != null) onReturn!();
                },
                child: const Text('Volver'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

