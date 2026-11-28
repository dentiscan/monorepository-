import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';

/// O-057 · Archivo demasiado grande (Figma Node 1984:74115)
/// Rechaza archivos mayores a 20 MB, mostrando peso real y límite permitido.
class O057FileTooLargeDialog extends StatelessWidget {
  final double currentSizeMB;
  final VoidCallback onSelectAnother;
  final VoidCallback? onReturn;

  const O057FileTooLargeDialog({
    super.key,
    required this.currentSizeMB,
    required this.onSelectAnother,
    this.onReturn,
  });

  static Future<void> show({
    required BuildContext context,
    required double currentSizeMB,
    required VoidCallback onSelectAnother,
    VoidCallback? onReturn,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => O057FileTooLargeDialog(
        currentSizeMB: currentSizeMB,
        onSelectAnother: onSelectAnother,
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
                Icons.folder_zip_outlined,
                color: Color(0xFFF59E0B),
                size: 44,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'O-057 · Archivo demasiado grande',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  Column(
                    children: [
                      Text('Tamaño actual', style: TextStyle(color: textSecondary, fontSize: 11)),
                      const SizedBox(height: 2),
                      Text(
                        '${currentSizeMB.toStringAsFixed(1)} MB',
                        style: const TextStyle(color: Color(0xFFEF4444), fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  Container(width: 1, height: 28, color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                  Column(
                    children: [
                      Text('Límite permitido', style: TextStyle(color: textSecondary, fontSize: 11)),
                      const SizedBox(height: 2),
                      const Text(
                        '20.0 MB',
                        style: TextStyle(color: Color(0xFF10B981), fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'El archivo supera el tamaño máximo de procesamiento seguro. Por favor, comprima la placa o seleccione una versión optimizada.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                key: const Key('o057_select_another_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  onSelectAnother();
                },
                icon: const Icon(Icons.file_upload_outlined, size: 20),
                label: const Text(
                  'Elegir otra imagen',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                key: const Key('o057_return_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textSecondary,
                  side: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  if (onReturn != null) onReturn!();
                },
                child: const Text('Regresar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

