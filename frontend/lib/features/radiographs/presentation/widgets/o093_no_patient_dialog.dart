import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';

/// O-093 · Radiografía sin paciente (Figma Node 1984:74192)
/// Bloquea el guardado o análisis si no hay paciente seleccionado y ofrece asociar uno.
class O093NoPatientDialog extends StatelessWidget {
  final VoidCallback onChoosePatient;
  final VoidCallback? onReturn;

  const O093NoPatientDialog({
    super.key,
    required this.onChoosePatient,
    this.onReturn,
  });

  static Future<void> show({
    required BuildContext context,
    required VoidCallback onChoosePatient,
    VoidCallback? onReturn,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => O093NoPatientDialog(
        onChoosePatient: onChoosePatient,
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
                Icons.person_off_outlined,
                color: Color(0xFFF59E0B),
                size: 44,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'O-093 · Radiografía sin paciente',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Para guardar o analizar una placa panorámica, es obligatorio asociarla primero a un paciente registrado de la clínica.',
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
                key: const Key('o093_choose_patient_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  onChoosePatient();
                },
                icon: const Icon(Icons.person_search, size: 20),
                label: const Text(
                  'Elegir paciente',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                key: const Key('o093_return_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textSecondary,
                  side: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  if (onReturn != null) onReturn!();
                },
                child: const Text('Volver a carga'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

