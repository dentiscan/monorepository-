import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../data/appointment_repository.dart';
import 'o021_schedule_calendar_screen.dart';
import 'o117_cancel_appointment_dialog.dart';

/// O-116: Cita registrada (Figma EXPORTACIONES 1984:51130)
/// Pantalla de confirmación tras registrar una cita exitosamente en backend.
class O116AppointmentSuccessScreen extends StatelessWidget {
  final AppointmentModel appointment;
  final AppointmentRepository? repository;

  const O116AppointmentSuccessScreen({
    super.key,
    required this.appointment,
    this.repository,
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

    DateTime? parsedDate;
    try {
      parsedDate = DateTime.parse(appointment.appointmentDate);
    } catch (_) {
      parsedDate = null;
    }

    String dateDisplay = appointment.appointmentDate;
    if (parsedDate != null) {
      try {
        dateDisplay = DateFormat("EEEE d 'de' MMMM, yyyy", 'es').format(parsedDate);
      } catch (_) {
        dateDisplay = appointment.appointmentDate;
      }
    }

    final startDisplay = appointment.startTime.length >= 5
        ? appointment.startTime.substring(0, 5)
        : appointment.startTime;
    final endDisplay = appointment.endTime.length >= 5
        ? appointment.endTime.substring(0, 5)
        : appointment.endTime;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 20),

              // Ícono de Éxito
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFA7F3D0), width: 2),
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF10B981),
                  size: 44,
                ),
              ),
              const SizedBox(height: 20),

              Text(
                '¡Cita Registrada!',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'La cita ha sido programada exitosamente y sincronizada con el perfil del paciente.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: textMuted, height: 1.4),
              ),
              const SizedBox(height: 28),

              // Tarjeta Resumen de la Cita
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Paciente
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: primaryColor.withValues(alpha: 0.15),
                          child: Text(
                            appointment.patientName.isNotEmpty
                                ? appointment.patientName[0].toUpperCase()
                                : 'P',
                            style: TextStyle(
                              color: primaryColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                appointment.patientName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: textDark,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'ID: ${appointment.patientId}',
                                style: TextStyle(fontSize: 12, color: textMuted),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            appointment.status.toUpperCase(),
                            style: const TextStyle(
                              color: Color(0xFF15803D),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Divider(color: borderColor, height: 1),
                    const SizedBox(height: 16),

                    // Fecha
                    _buildDetailRow(
                      icon: Icons.calendar_today_rounded,
                      label: 'Fecha',
                      value: dateDisplay[0].toUpperCase() + dateDisplay.substring(1),
                      iconColor: primaryColor,
                      textColor: textDark,
                    ),
                    const SizedBox(height: 12),

                    // Horario
                    _buildDetailRow(
                      icon: Icons.access_time_rounded,
                      label: 'Horario',
                      value: '$startDisplay - $endDisplay',
                      iconColor: primaryColor,
                      textColor: textDark,
                    ),
                    const SizedBox(height: 12),

                    // Tipo de Cita
                    _buildDetailRow(
                      icon: Icons.medical_services_outlined,
                      label: 'Tipo',
                      value: appointment.appointmentType,
                      iconColor: primaryColor,
                      textColor: textDark,
                    ),

                    if (appointment.reason != null && appointment.reason!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildDetailRow(
                        icon: Icons.notes_rounded,
                        label: 'Motivo',
                        value: appointment.reason!,
                        iconColor: primaryColor,
                        textColor: textDark,
                      ),
                    ],

                    if (appointment.notes != null && appointment.notes!.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _buildDetailRow(
                        icon: Icons.info_outline_rounded,
                        label: 'Notas',
                        value: appointment.notes!,
                        iconColor: primaryColor,
                        textColor: textDark,
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Botón Principal: Ver en Agenda
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  key: const Key('o116_view_agenda_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.calendar_month_rounded, size: 20),
                  label: const Text(
                    'Ver en Agenda',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    if (context.canPop()) {
                      // Regresar a la agenda O-018
                      Navigator.of(context).popUntil((route) => route.isFirst || route.settings.name == '/appointments');
                    } else {
                      context.go('/appointments');
                    }
                  },
                ),
              ),
              const SizedBox(height: 12),

              // Botón Secundario: Reprogramar Horario
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  key: const Key('o116_reschedule_btn'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textDark,
                    side: BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.update_rounded, size: 18),
                  label: const Text(
                    'Reprogramar Horario',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  onPressed: () async {
                    final newSlot = await Navigator.of(context).push<SlotSelectionResult>(
                      MaterialPageRoute(
                        builder: (_) => O021ScheduleCalendarScreen(
                          initialDate: parsedDate,
                          initialStartTime: startDisplay,
                          initialEndTime: endDisplay,
                          isRescheduling: true,
                          existingAppointmentId: appointment.id,
                          repository: repository,
                        ),
                      ),
                    );

                    if (newSlot != null && context.mounted) {
                      final repo = repository ?? AppointmentRepository();
                      try {
                        final updated = await repo.rescheduleAppointment(
                          appointmentId: appointment.id,
                          appointmentDate: newSlot.formattedDate,
                          startTime: newSlot.startTime,
                          endTime: newSlot.endTime,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Cita reprogramada exitosamente'),
                              backgroundColor: Color(0xFF10B981),
                            ),
                          );
                          Navigator.of(context).pushReplacement(
                            MaterialPageRoute(
                              builder: (_) => O116AppointmentSuccessScreen(
                                appointment: updated,
                                repository: repository,
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Error al reprogramar: $e'),
                              backgroundColor: const Color(0xFFEF4444),
                            ),
                          );
                        }
                      }
                    }
                  },
                ),
              ),
              const SizedBox(height: 12),

              // Botón Peligro: Cancelar Cita
              TextButton.icon(
                key: const Key('o116_cancel_btn'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFEF4444),
                ),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text(
                  'Cancelar esta cita',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                onPressed: () {
                  O117CancelAppointmentDialog.show(
                    context,
                    appointment: appointment,
                    repository: repository,
                    onCancelledSuccess: () {
                      // Cerrar y refrescar
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
    required Color iconColor,
    required Color textColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 10),
        SizedBox(
          width: 70,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Color(0xFF64748B),
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }
}
