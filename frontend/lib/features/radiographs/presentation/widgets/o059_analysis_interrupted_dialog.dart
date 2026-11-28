import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';

/// O-059 · Análisis interrumpido (Figma Node 1984:74167)
/// Notifica fallos durante la inferencia sin perder la radiografía previamente guardada.
class O059AnalysisInterruptedDialog extends StatelessWidget {
  final String failedStage;
  final String? errorMessage;
  final VoidCallback onRetry;
  final VoidCallback? onReturn;

  const O059AnalysisInterruptedDialog({
    super.key,
    required this.failedStage,
    this.errorMessage,
    required this.onRetry,
    this.onReturn,
  });

  static Future<void> show({
    required BuildContext context,
    required String failedStage,
    String? errorMessage,
    required VoidCallback onRetry,
    VoidCallback? onReturn,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => O059AnalysisInterruptedDialog(
        failedStage: failedStage,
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
                color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.sync_problem_rounded,
                color: Color(0xFFF59E0B),
                size: 44,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'O-059 · Análisis interrumpido',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFFF59E0B), size: 16),
                  const SizedBox(width: 8),
                  Text(
                    'Etapa: $failedStage',
                    style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'El motor de inferencia de IA no pudo completar el procesamiento. La placa radiográfica original y anonimizada permanece almacenada con seguridad en el historial del paciente.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            if (errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFEF4444), fontSize: 11),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                key: const Key('o059_retry_ai_btn'),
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
                  'Reintentar análisis',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                key: const Key('o059_return_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textSecondary,
                  side: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  if (onReturn != null) onReturn!();
                },
                child: const Text('Volver a la radiografía'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

