import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../data/appointment_repository.dart';

/// O-118: Cita cancelada (Figma EXPORTACIONES 1984:51156)
/// Pantalla de confirmación tras registrar la cancelación de una cita en backend.
class O118AppointmentCancelledScreen extends StatelessWidget {
  final AppointmentModel appointment;

  const O118AppointmentCancelledScreen({
    super.key,
    required this.appointment,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final primaryColor = isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7);

    final startDisplay = appointment.startTime.length >= 5 ? appointment.startTime.substring(0, 5) : appointment.startTime;
    final endDisplay = appointment.endTime.length >= 5 ? appointment.endTime.substring(0, 5) : appointment.endTime;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(flex: 1),

              // Ícono de Cancelación
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFCA5A5), width: 2),
                ),
                child: const Icon(
                  Icons.event_busy_rounded,
                  color: Color(0xFFDC2626),
                  size: 40,
                ),
              ),
              const SizedBox(height: 20),

              Text(
                'Cita Cancelada',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'El turno ha sido cancelado y el horario quedó liberado en la agenda del consultorio.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: textMuted, height: 1.4),
              ),
              const SizedBox(height: 28),

              // Tarjeta Resumen
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    _buildRow('Paciente', appointment.patientName, textMuted, textDark, isBold: true),
                    const Divider(height: 20),
                    _buildRow('Fecha anterior', appointment.appointmentDate, textMuted, textDark),
                    const Divider(height: 20),
                    _buildRow('Horario liberado', '$startDisplay - $endDisplay', textMuted, const Color(0xFF16A34A), isBold: true),
                    const Divider(height: 20),
                    _buildRow(
                      'Estado',
                      'CANCELADA',
                      textMuted,
                      const Color(0xFFDC2626),
                      badgeBg: const Color(0xFFFEE2E2),
                    ),
                    if (appointment.cancellationReason != null && appointment.cancellationReason!.isNotEmpty) ...[
                      const Divider(height: 20),
                      _buildRow('Motivo', appointment.cancellationReason!, textMuted, textDark),
                    ],
                  ],
                ),
              ),

              const Spacer(flex: 2),

              // Botones de Acción
              ElevatedButton.icon(
                key: const Key('back_to_agenda_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.calendar_today_outlined),
                label: const Text('Volver a Agenda', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                onPressed: () {
                  context.go('/appointments');
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('schedule_other_appointment_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textDark,
                  side: BorderSide(color: borderColor),
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Agendar otra cita', style: TextStyle(fontWeight: FontWeight.w600)),
                onPressed: () {
                  context.push('/appointments/new');
                },
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value, Color textMuted, Color valueColor, {bool isBold = false, Color? badgeBg}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: textMuted)),
        if (badgeBg != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
            child: Text(
              value,
              style: TextStyle(color: valueColor, fontWeight: FontWeight.bold, fontSize: 11),
            ),
          )
        else
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              color: valueColor,
            ),
          ),
      ],
    );
  }
}

