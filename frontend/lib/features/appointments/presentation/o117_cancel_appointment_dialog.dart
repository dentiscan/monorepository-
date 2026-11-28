import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../data/appointment_repository.dart';
import 'o118_appointment_cancelled_screen.dart';

/// O-117: Cancelar Cita (Figma EXPORTACIONES 1984:51146)
/// Modal de confirmación para cancelar una cita existente y liberar su horario.
class O117CancelAppointmentDialog extends StatefulWidget {
  final AppointmentModel appointment;
  final AppointmentRepository? repository;
  final VoidCallback? onCancelledSuccess;

  const O117CancelAppointmentDialog({
    super.key,
    required this.appointment,
    this.repository,
    this.onCancelledSuccess,
  });

  static Future<void> show(
    BuildContext context, {
    required AppointmentModel appointment,
    AppointmentRepository? repository,
    VoidCallback? onCancelledSuccess,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => O117CancelAppointmentDialog(
        appointment: appointment,
        repository: repository,
        onCancelledSuccess: onCancelledSuccess,
      ),
    );
  }

  @override
  State<O117CancelAppointmentDialog> createState() => _O117CancelAppointmentDialogState();
}

class _O117CancelAppointmentDialogState extends State<O117CancelAppointmentDialog> {
  late final AppointmentRepository _repository;
  final TextEditingController _reasonCtrl = TextEditingController();
  bool _isCancelling = false;
  String? _errorMessage;

  static const List<String> _suggestedReasons = [
    'Paciente solicitó postergación',
    'Emergencia médica del profesional',
    'Problemas de disponibilidad en clínica',
    'Fuerza mayor / Inasistencia previa',
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppointmentRepository();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleCancel() async {
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      setState(() => _errorMessage = 'Debe ingresar un motivo de cancelación');
      return;
    }

    setState(() {
      _isCancelling = true;
      _errorMessage = null;
    });

    try {
      final cancelledApp = await _repository.cancelAppointment(
        appointmentId: widget.appointment.id,
        cancellationReason: reason,
      );

      if (mounted) {
        Navigator.of(context).pop(); // Close dialog
        widget.onCancelledSuccess?.call();

        // Navigate to O-118
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => O118AppointmentCancelledScreen(appointment: cancelledApp),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isCancelling = false;
          _errorMessage = e.toString().contains('Exception:')
              ? e.toString().replaceFirst('Exception: ', '')
              : 'Error al cancelar cita: ${e.toString()}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final startDisplay = widget.appointment.startTime.length >= 5
        ? widget.appointment.startTime.substring(0, 5)
        : widget.appointment.startTime;
    final endDisplay = widget.appointment.endTime.length >= 5
        ? widget.appointment.endTime.substring(0, 5)
        : widget.appointment.endTime;

    return AlertDialog(
      backgroundColor: cardBg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '¿Cancelar Cita Médica?',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textDark,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12),
                  ),
                ),
              ],
              Text(
                'Esta acción cancelará el turno y liberará el horario inmediatamente en la agenda del consultorio.',
                style: TextStyle(fontSize: 13, color: textMuted, height: 1.4),
              ),
              const SizedBox(height: 16),

              // Tarjeta Resumen de la Cita
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    _buildInfoRow('Paciente', widget.appointment.patientName, textDark, textMuted, isBold: true),
                    const SizedBox(height: 6),
                    _buildInfoRow('Fecha', widget.appointment.appointmentDate, textDark, textMuted),
                    const SizedBox(height: 6),
                    _buildInfoRow('Horario', '$startDisplay - $endDisplay', textDark, textMuted),
                    if (widget.appointment.reason != null && widget.appointment.reason!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      _buildInfoRow('Motivo', widget.appointment.reason!, textDark, textMuted),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Motivo de Cancelación
              Text(
                'Motivo de cancelación:',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textDark),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: _suggestedReasons.map((reason) {
                  return ActionChip(
                    label: Text(reason, style: TextStyle(fontSize: 11, color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155))),
                    backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() {
                        _reasonCtrl.text = reason;
                        _errorMessage = null;
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('cancellation_reason_input'),
                controller: _reasonCtrl,
                maxLines: 2,
                style: TextStyle(fontSize: 13, color: textDark),
                decoration: InputDecoration(
                  hintText: 'Ingresa el motivo de la cancelación...',
                  hintStyle: TextStyle(color: textMuted, fontSize: 13),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFDC2626)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('keep_appointment_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textDark,
                  side: BorderSide(color: borderColor),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _isCancelling ? null : () => Navigator.of(context).pop(),
                child: const Text('Conservar cita', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton(
                key: const Key('confirm_cancel_appointment_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: _isCancelling ? null : _handleCancel,
                child: _isCancelling
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text(
                        'Sí, cancelar cita',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildInfoRow(String label, String value, Color textDark, Color textMuted, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: textMuted)),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: textDark,
          ),
        ),
      ],
    );
  }
}

