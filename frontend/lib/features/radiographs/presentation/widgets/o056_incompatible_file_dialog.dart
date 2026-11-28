import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';

/// O-056 · Archivo incompatible (Figma Node 1984:74087)
/// Rechaza formatos no compatibles (ej. PDF, TXT) y muestra formatos admitidos.
class O056IncompatibleFileDialog extends StatelessWidget {
  final String filename;
  final VoidCallback onSelectAnother;
  final VoidCallback? onReturn;

  const O056IncompatibleFileDialog({
    super.key,
    required this.filename,
    required this.onSelectAnother,
    this.onReturn,
  });

  static Future<void> show({
    required BuildContext context,
    required String filename,
    required VoidCallback onSelectAnother,
    VoidCallback? onReturn,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => O056IncompatibleFileDialog(
        filename: filename,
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
                color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                color: Color(0xFFEF4444),
                size: 44,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'O-056 · Archivo incompatible',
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
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Archivo: $filename',
                style: const TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'El formato seleccionado no es admitido. DentiScan requiere imágenes radiográficas auténticas para ejecutar la anonimización e inferencia.\n\nFormatos admitidos: DICOM (.dcm, .dicom, .ima), JPG, PNG, WEBP, BMP, TIFF • Máximo 20 MB',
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
                key: const Key('o056_select_another_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  onSelectAnother();
                },
                icon: const Icon(Icons.photo_library, size: 20),
                label: const Text(
                  'Seleccionar otra imagen',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                key: const Key('o056_return_btn'),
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

