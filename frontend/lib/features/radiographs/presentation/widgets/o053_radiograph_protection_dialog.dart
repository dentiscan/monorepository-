import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';

/// O-053 · Protección de radiografía (Figma Node 1984:74030)
/// Muestra el estado de preparación, disociación de metadatos DICOM y autorización para continuar al análisis.
class O053RadiographProtectionDialog extends StatefulWidget {
  final String radiographId;
  final String anonymizedFilename;
  final String patientName;
  final Future<void> Function() onContinueToAi;
  final VoidCallback onViewRecord;
  final VoidCallback? onClose;

  const O053RadiographProtectionDialog({
    super.key,
    required this.radiographId,
    required this.anonymizedFilename,
    required this.patientName,
    required this.onContinueToAi,
    required this.onViewRecord,
    this.onClose,
  });

  static Future<bool?> show({
    required BuildContext context,
    required String radiographId,
    required String anonymizedFilename,
    required String patientName,
    required Future<void> Function() onContinueToAi,
    required VoidCallback onViewRecord,
    VoidCallback? onClose,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => O053RadiographProtectionDialog(
        radiographId: radiographId,
        anonymizedFilename: anonymizedFilename,
        patientName: patientName,
        onContinueToAi: onContinueToAi,
        onViewRecord: onViewRecord,
        onClose: onClose,
      ),
    );
  }

  @override
  State<O053RadiographProtectionDialog> createState() =>
      _O053RadiographProtectionDialogState();
}

class _O053RadiographProtectionDialogState
    extends State<O053RadiographProtectionDialog> {
  bool _isSubmitting = false;
  String? _errorMessage;

  Future<void> _handleContinue() async {
    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await widget.onContinueToAi();
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF1E293B);
    final textSecondary =
        isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B);

    return Dialog(
      backgroundColor: cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.verified_user_rounded,
                    color: Color(0xFF10B981),
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'O-053 · Protección de radiografía',
                        style: TextStyle(
                          color: textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'HU0007: Anonimización clínica validada',
                        style: TextStyle(
                          color: Color(0xFF10B981),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Card informativa de protección
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0F172A)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildDataRow(
                    label: 'Paciente asociado:',
                    value: widget.patientName,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 8),
                  _buildDataRow(
                    label: 'Archivo protegido:',
                    value: widget.anonymizedFilename,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 8),
                  _buildDataRow(
                    label: 'Metadatos DICOM:',
                    value: 'Despojados (Nombre, DNI, Centro eliminados)',
                    isDark: isDark,
                    valueColor: const Color(0xFF10B981),
                  ),
                  const SizedBox(height: 8),
                  _buildDataRow(
                    label: 'Destino de procesamiento:',
                    value: 'Pipeline Deep Learning DentiScan QA (:8008)',
                    isDark: isDark,
                  ),
                ],
              ),
            ),

            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('o053_error_banner'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline,
                        color: Colors.redAccent, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Botón Trazabilidad O-135
            TextButton.icon(
              key: const Key('o053_view_record_btn'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF0284C7),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onPressed: _isSubmitting ? null : widget.onViewRecord,
              icon: const Icon(Icons.shield_outlined, size: 16),
              label: const Text(
                'Ver Registro de Anonimización (O-135)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 12),

            // Botón Continuar a Análisis con estado de envío y protección anti-doble pulsación
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('o053_continue_ai_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFF0284C7).withValues(alpha: 0.6),
                  disabledForegroundColor: Colors.white70,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _isSubmitting ? null : _handleContinue,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.auto_awesome,
                        size: 18, color: Colors.amberAccent),
                label: Text(
                  _isSubmitting
                      ? 'Iniciando análisis...'
                      : 'Continuar al Análisis IA',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Botón Cerrar
            SizedBox(
              height: 42,
              child: OutlinedButton(
                key: const Key('o053_cancel_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textSecondary,
                  side: BorderSide(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFCBD5E1),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _isSubmitting
                    ? null
                    : () {
                        Navigator.of(context).pop(false);
                        if (widget.onClose != null) widget.onClose!();
                      },
                child: const Text('Cancelar'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDataRow({
    required String label,
    required String value,
    required bool isDark,
    Color? valueColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          value,
          style: TextStyle(
            color: valueColor ??
                (isDark ? Colors.white : const Color(0xFF1E293B)),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
