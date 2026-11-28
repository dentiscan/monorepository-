import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/appointment_repository.dart';
import '../o020_schedule_appointment_screen.dart';
import '../o117_cancel_appointment_dialog.dart';

/// Modal de Detalle de Cita Odontológica (Invocado desde «Ver» en O-018)
/// Conecta la Agenda con el Perfil Clínico O-022, Reprogramación O-021 y Cancelación O-117.
class AppointmentDetailModal extends StatefulWidget {
  final AppointmentModel appointment;
  final AppointmentRepository? repository;
  final VoidCallback? onRefresh;
  final bool? isPast;

  const AppointmentDetailModal({
    super.key,
    required this.appointment,
    this.repository,
    this.onRefresh,
    this.isPast,
  });

  static Future<void> show(
    BuildContext context, {
    required AppointmentModel appointment,
    AppointmentRepository? repository,
    VoidCallback? onRefresh,
    bool? isPast,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AppointmentDetailModal(
        appointment: appointment,
        repository: repository,
        onRefresh: onRefresh,
        isPast: isPast,
      ),
    );
  }

  @override
  State<AppointmentDetailModal> createState() => _AppointmentDetailModalState();
}

class _AppointmentDetailModalState extends State<AppointmentDetailModal> {
  late final AppointmentRepository _repository;
  late AppointmentModel _currentApp;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppointmentRepository();
    _currentApp = widget.appointment;
  }

  Future<void> _updateStatus(String newStatus) async {
    setState(() => _isUpdating = true);
    try {
      final updated = await _repository.updateAppointmentStatus(
        appointmentId: _currentApp.id,
        status: newStatus,
      );
      if (mounted) {
        setState(() {
          _currentApp = updated;
          _isUpdating = false;
        });
        widget.onRefresh?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Estado actualizado a $newStatus'),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUpdating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al actualizar estado: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }

  Future<void> _reschedule() async {
    final nav = Navigator.of(context);
    final refresh = widget.onRefresh;
    final app = _currentApp;
    nav.pop();

    DateTime? parsedDate;
    try {
      parsedDate = DateTime.parse(app.appointmentDate);
    } catch (_) {
      parsedDate = null;
    }

    final updated = await nav.push<AppointmentModel?>(
      MaterialPageRoute(
        builder: (_) => O020ScheduleAppointmentScreen(
          repository: _repository,
          isRescheduling: true,
          existingAppointmentId: app.id,
          initialPatientId: app.patientId,
          initialPatientName: app.patientName,
          initialDate: parsedDate,
          initialStartTime: app.startTime,
          initialEndTime: app.endTime,
          initialReason: app.reason,
          initialNotes: app.notes,
          initialAppointmentType: app.appointmentType,
          initialDurationMinutes: app.durationMinutes,
        ),
      ),
    );

    if (updated != null) {
      refresh?.call();
    }
  }

  bool _isPastApp(AppointmentModel app) {
    if (widget.isPast != null) return widget.isPast!;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final primaryColor = isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7);

    DateTime? parsedDate;
    try {
      parsedDate = DateTime.parse(_currentApp.appointmentDate);
    } catch (_) {
      parsedDate = null;
    }

    String dateDisplay = _currentApp.appointmentDate;
    if (parsedDate != null) {
      try {
        dateDisplay = DateFormat("EEEE d 'de' MMMM, yyyy", 'es').format(parsedDate);
      } catch (_) {
        dateDisplay = _currentApp.appointmentDate;
      }
    }

    final startDisplay = _currentApp.startTime.length >= 5
        ? _currentApp.startTime.substring(0, 5)
        : _currentApp.startTime;
    final endDisplay = _currentApp.endTime.length >= 5
        ? _currentApp.endTime.substring(0, 5)
        : _currentApp.endTime;

    Color statusBg;
    Color statusTextColor;
    switch (_currentApp.status.toUpperCase()) {
      case 'CONFIRMADA':
        statusBg = const Color(0xFFDCFCE7);
        statusTextColor = const Color(0xFF15803D);
        break;
      case 'ATENDIDA':
        statusBg = const Color(0xFFF1F5F9);
        statusTextColor = const Color(0xFF475569);
        break;
      case 'CANCELADA':
        statusBg = const Color(0xFFFEE2E2);
        statusTextColor = const Color(0xFFDC2626);
        break;
      case 'PROGRAMADA':
      default:
        statusBg = const Color(0xFFDBEAFE);
        statusTextColor = const Color(0xFF1D4ED8);
        break;
    }

    final isPast = _isPastApp(_currentApp);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Barra de arrastre superior
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: textMuted.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Encabezado con estado y botón cerrar
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _currentApp.status.toUpperCase(),
                  style: TextStyle(
                    color: statusTextColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(Icons.close, color: textMuted, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Ficha del Paciente
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: primaryColor.withValues(alpha: 0.15),
                child: Text(
                  _currentApp.patientName.isNotEmpty ? _currentApp.patientName[0].toUpperCase() : 'P',
                  style: TextStyle(
                    color: primaryColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _currentApp.patientName,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ID Clínico: ${_currentApp.patientId}',
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Divider(color: borderColor, height: 1),
          const SizedBox(height: 16),

          // Detalles de la Cita
          _buildDetailItem(
            icon: Icons.calendar_today_rounded,
            label: 'Fecha',
            value: dateDisplay[0].toUpperCase() + dateDisplay.substring(1),
            primaryColor: primaryColor,
            textDark: textDark,
          ),
          const SizedBox(height: 12),
          _buildDetailItem(
            icon: Icons.access_time_rounded,
            label: 'Horario',
            value: '$startDisplay - $endDisplay',
            primaryColor: primaryColor,
            textDark: textDark,
          ),
          const SizedBox(height: 12),
          _buildDetailItem(
            icon: Icons.medical_services_outlined,
            label: 'Tipo',
            value: _currentApp.appointmentType,
            primaryColor: primaryColor,
            textDark: textDark,
          ),

          if (_currentApp.reason != null && _currentApp.reason!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildDetailItem(
              icon: Icons.description_outlined,
              label: 'Motivo',
              value: _currentApp.reason!,
              primaryColor: primaryColor,
              textDark: textDark,
            ),
          ],

          if (_currentApp.notes != null && _currentApp.notes!.isNotEmpty) ...[
            const SizedBox(height: 12),
            _buildDetailItem(
              icon: Icons.note_outlined,
              label: 'Notas',
              value: _currentApp.notes!,
              primaryColor: primaryColor,
              textDark: textDark,
            ),
          ],

          if (_currentApp.cancellationReason != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFFDC2626), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Motivo de cancelación: ${_currentApp.cancellationReason}',
                      style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 24),

          // Acciones Clínicas
          if (_isUpdating)
            const Center(child: Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(),
            ))
          else ...[
            // 1. Ver Perfil Clínico O-022
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('modal_view_clinical_profile_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.folder_shared_outlined, size: 20),
                label: const Text(
                  'Ver Perfil Clínico (O-022)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  context.push('/patients/${_currentApp.patientId}');
                },
              ),
            ),
            const SizedBox(height: 10),

            // Acciones si no está cancelada, atendida ni vencida en el pasado (Modo Consulta Histórico)
            if (_currentApp.status != 'CANCELADA' && _currentApp.status != 'ATENDIDA' && !isPast) ...[
              Row(
                children: [
                  // Reprogramar
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('modal_reschedule_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textDark,
                        side: BorderSide(color: borderColor),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.schedule, size: 16),
                      label: const Text('Reprogramar'),
                      onPressed: _reschedule,
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Cancelar
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('modal_cancel_btn'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFEF4444),
                        side: const BorderSide(color: Color(0xFFFCA5A5)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Cancelar Cita'),
                      onPressed: () {
                        Navigator.of(context).pop();
                        O117CancelAppointmentDialog.show(
                          context,
                          appointment: _currentApp,
                          repository: _repository,
                          onCancelledSuccess: widget.onRefresh,
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Marcar Consulta como Atendida (Solo cuando el procedimiento ya fue realizado)
              if (_currentApp.status == 'CONFIRMADA')
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    key: const Key('modal_mark_attended_btn'),
                    style: TextButton.styleFrom(foregroundColor: const Color(0xFF475569)),
                    icon: const Icon(Icons.task_alt, size: 18),
                    label: const Text('Marcar Consulta como Atendida'),
                    onPressed: () => _updateStatus('ATENDIDA'),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildDetailItem({
    required IconData icon,
    required String label,
    required String value,
    required Color primaryColor,
    required Color textDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: primaryColor),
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
              color: textDark,
            ),
          ),
        ),
      ],
    );
  }
}
