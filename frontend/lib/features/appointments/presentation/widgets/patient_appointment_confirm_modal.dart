import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/appointment_repository.dart';

/// Modal oficial de confirmación y detalle de cita para el paciente (P-013)
class PatientAppointmentConfirmModal extends StatefulWidget {
  final AppointmentModel appointment;
  final ClinicDetailModel? clinic;
  final bool isPast;
  final AppointmentRepository? repository;
  final VoidCallback? onConfirmed;
  final VoidCallback? onCancelled;

  const PatientAppointmentConfirmModal({
    super.key,
    required this.appointment,
    this.clinic,
    this.isPast = false,
    this.repository,
    this.onConfirmed,
    this.onCancelled,
  });

  static Future<void> show(
    BuildContext context, {
    required AppointmentModel appointment,
    ClinicDetailModel? clinic,
    bool isPast = false,
    AppointmentRepository? repository,
    VoidCallback? onConfirmed,
    VoidCallback? onCancelled,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PatientAppointmentConfirmModal(
        appointment: appointment,
        clinic: clinic,
        isPast: isPast,
        repository: repository,
        onConfirmed: onConfirmed,
        onCancelled: onCancelled,
      ),
    );
  }

  @override
  State<PatientAppointmentConfirmModal> createState() =>
      _PatientAppointmentConfirmModalState();
}

class _PatientAppointmentConfirmModalState
    extends State<PatientAppointmentConfirmModal> {
  late final AppointmentRepository _repo;
  late AppointmentModel _currentApp;
  bool _isConfirming = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? AppointmentRepository();
    _currentApp = widget.appointment;
  }

  Future<void> _handleConfirm() async {
    setState(() {
      _isConfirming = true;
      _errorMessage = null;
    });

    try {
      final updated = await _repo.confirmAppointment(
        appointmentId: _currentApp.id,
      );

      if (mounted) {
        setState(() {
          _currentApp = updated;
          _isConfirming = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            key: Key('patient_appointment_confirmed_snackbar'),
            content: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '¡Cita confirmada exitosamente!',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            backgroundColor: Color(0xFF10B981),
            duration: Duration(seconds: 3),
          ),
        );

        widget.onConfirmed?.call();
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isConfirming = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  void _showCancellationBottomSheet(BuildContext parentContext) {
    final isDark = Theme.of(parentContext).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final reasonCtrl = TextEditingController();
    String? localError;
    bool isSubmitting = false;

    final clinicName = _currentApp.notes != null && _currentApp.notes!.startsWith('Clínica')
        ? _currentApp.notes!
        : (widget.clinic?.name ?? 'Clínica Dental Controlada QA');

    DateTime? parsedDate;
    try {
      parsedDate = DateTime.parse(_currentApp.appointmentDate);
    } catch (_) {}
    String dateDisplay = _currentApp.appointmentDate;
    if (parsedDate != null) {
      try {
        dateDisplay = DateFormat("d 'de' MMMM, yyyy", 'es').format(parsedDate);
      } catch (_) {}
    }
    final startDisplay = _currentApp.startTime.length >= 5
        ? _currentApp.startTime.substring(0, 5)
        : _currentApp.startTime;
    final endDisplay = _currentApp.endTime.length >= 5
        ? _currentApp.endTime.substring(0, 5)
        : _currentApp.endTime;

    const suggestedReasons = [
      'No podré asistir',
      'Problemas de salud',
      'Motivos personales',
      'Conflicto de horario',
      'Necesito postergar la consulta',
      'Otro motivo',
    ];

    showModalBottomSheet<void>(
      context: parentContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (sheetContext, setModalState) {
          return Container(
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 14,
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                  Row(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: Color(0xFFDC2626), size: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Cancelar Cita',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: textDark,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('patient_cancel_sheet_close_btn'),
                        icon: Icon(Icons.close, color: textMuted, size: 20),
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Esta acción cancelará tu turno reservado y notificará a tu odontólogo tratante.',
                    style: TextStyle(fontSize: 13, color: textMuted, height: 1.4),
                  ),
                  const SizedBox(height: 16),

                  // Resumen de la cita
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      children: [
                        _buildSummaryItem('Fecha', dateDisplay, textDark, textMuted),
                        const SizedBox(height: 6),
                        _buildSummaryItem('Horario', '$startDisplay - $endDisplay', textDark, textMuted),
                        const SizedBox(height: 6),
                        _buildSummaryItem('Motivo', _currentApp.reason ?? 'Consulta Odontológica', textDark, textMuted),
                        const SizedBox(height: 6),
                        _buildSummaryItem('Clínica', clinicName, textDark, textMuted),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Motivo Obligatorio
                  Row(
                    children: [
                      Text(
                        'Motivo de cancelación',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: textDark),
                      ),
                      const Text(
                        ' *',
                        style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: suggestedReasons.map((sug) {
                      return ActionChip(
                        key: Key('cancel_suggested_chip_${sug.replaceAll(' ', '_')}'),
                        label: Text(
                          sug,
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                          ),
                        ),
                        backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setModalState(() {
                            reasonCtrl.text = sug;
                            localError = null;
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),

                  TextField(
                    key: const Key('patient_cancellation_reason_input'),
                    controller: reasonCtrl,
                    maxLines: 2,
                    style: TextStyle(fontSize: 13, color: textDark),
                    onChanged: (_) {
                      if (localError != null) {
                        setModalState(() => localError = null);
                      }
                    },
                    decoration: InputDecoration(
                      hintText: 'Explica el motivo por el cual cancelas la cita...',
                      hintStyle: TextStyle(color: textMuted, fontSize: 13),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: Color(0xFFDC2626)),
                      ),
                    ),
                  ),

                  if (localError != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            localError!,
                            key: const Key('patient_cancellation_error_text'),
                            style: const TextStyle(
                              color: Color(0xFFDC2626),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 20),

                  if (isSubmitting)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: CircularProgressIndicator(color: Color(0xFFDC2626)),
                      ),
                    )
                  else ...[
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        key: const Key('confirm_cancel_appointment_btn'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.check, size: 20),
                        label: const Text(
                          'Confirmar Cancelación',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        onPressed: () async {
                          final text = reasonCtrl.text.trim();
                          if (text.isEmpty) {
                            setModalState(() {
                              localError = 'El motivo de cancelación es obligatorio. No puede estar vacío.';
                            });
                            return;
                          }

                          setModalState(() {
                            isSubmitting = true;
                            localError = null;
                          });

                          final navParent = Navigator.of(parentContext);
                          final navSheet = Navigator.of(sheetContext);
                          final messenger = ScaffoldMessenger.of(parentContext);

                          try {
                            final updated = await _repo.cancelAppointment(
                              appointmentId: _currentApp.id,
                              cancellationReason: text,
                            );

                            if (mounted) {
                              setState(() {
                                _currentApp = updated;
                              });

                              navSheet.pop();
                              navParent.pop();

                              messenger.showSnackBar(
                                const SnackBar(
                                  key: Key('patient_appointment_cancelled_snackbar'),
                                  content: Row(
                                    children: [
                                      Icon(Icons.check_circle, color: Colors.white, size: 20),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Cita cancelada correctamente.',
                                          style: TextStyle(fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  backgroundColor: Color(0xFFDC2626),
                                  duration: Duration(seconds: 3),
                                ),
                              );

                              if (widget.onCancelled != null) {
                                widget.onCancelled!();
                              } else {
                                widget.onConfirmed?.call();
                              }
                            }
                          } catch (e) {
                            setModalState(() {
                              isSubmitting = false;
                              localError = e.toString().replaceAll('Exception: ', '');
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: OutlinedButton(
                        key: const Key('patient_cancel_modal_back_btn'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: textDark,
                          side: BorderSide(color: borderColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        child: const Text('Volver'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryItem(String label, String value, Color textDark, Color textMuted) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 70,
          child: Text(
            label,
            style: TextStyle(fontSize: 12, color: textMuted, fontWeight: FontWeight.w500),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(fontSize: 12, color: textDark, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final primaryColor = isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7);

    final statusUpper = _currentApp.status.toUpperCase();
    final isConfirmed = statusUpper == 'CONFIRMADA' || statusUpper == 'CONFIRMED';
    final isCancelled = statusUpper == 'CANCELADA' || statusUpper == 'CANCELLED';
    final isCompleted = statusUpper == 'ATENDIDA' || statusUpper == 'COMPLETADA';
    final isProgramada = statusUpper == 'PROGRAMADA' || statusUpper == 'SCHEDULED';

    // Formato de fecha
    DateTime? parsedDate;
    try {
      parsedDate = DateTime.parse(_currentApp.appointmentDate);
    } catch (_) {
      parsedDate = null;
    }

    String dateDisplay = _currentApp.appointmentDate;
    if (parsedDate != null) {
      try {
        dateDisplay = DateFormat("d 'de' MMMM, yyyy", 'es').format(parsedDate);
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

    // Badges de estado
    Color statusBg;
    Color statusTextColor;
    String statusLabel;

    if (isCancelled) {
      statusBg = const Color(0xFFFEE2E2);
      statusTextColor = const Color(0xFFDC2626);
      statusLabel = 'CANCELADA';
    } else if (isCompleted) {
      statusBg = const Color(0xFFF1F5F9);
      statusTextColor = const Color(0xFF475569);
      statusLabel = 'ATENDIDA';
    } else if (isConfirmed) {
      statusBg = const Color(0xFFDCFCE7);
      statusTextColor = const Color(0xFF15803D);
      statusLabel = widget.isPast ? 'CONFIRMADA (PASADA)' : 'CONFIRMADA';
    } else {
      statusBg = const Color(0xFFDBEAFE);
      statusTextColor = const Color(0xFF0284C7);
      statusLabel = widget.isPast ? 'PROGRAMADA (PASADA)' : 'PROGRAMADA';
    }

    // Título modal
    String modalTitle;
    if (isProgramada && !widget.isPast) {
      modalTitle = 'Confirmar Cita Odontológica';
    } else if (isConfirmed) {
      modalTitle = 'Cita Confirmada';
    } else if (isCancelled) {
      modalTitle = 'Cita Cancelada';
    } else if (widget.isPast) {
      modalTitle = 'Sesión Anterior';
    } else {
      modalTitle = 'Detalle de Cita';
    }

    final clinicName = _currentApp.notes != null && _currentApp.notes!.startsWith('Clínica')
        ? _currentApp.notes!
        : (widget.clinic?.name ?? 'Clínica Dental Controlada QA');

    final dentistName = _currentApp.dentistId != null
        ? 'Odontólogo Tratante DentiScan'
        : 'Profesional de Turno';

    final canConfirm = isProgramada && !widget.isPast && !isCancelled;
    final canCancel = !isCancelled && !isCompleted && !widget.isPast;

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
      child: SingleChildScrollView(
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
              Expanded(
                child: Text(
                  modalTitle,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusTextColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                key: const Key('patient_modal_close_icon_btn'),
                icon: Icon(Icons.close, color: textMuted, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: borderColor, height: 1),
          const SizedBox(height: 16),

          // Información real estructurada
          _buildDetailRow(
            icon: Icons.local_hospital_outlined,
            label: 'Clínica',
            value: clinicName,
            primaryColor: primaryColor,
            textDark: textDark,
          ),
          const SizedBox(height: 12),

          _buildDetailRow(
            icon: Icons.person_outline,
            label: 'Odontólogo',
            value: dentistName,
            primaryColor: primaryColor,
            textDark: textDark,
          ),
          const SizedBox(height: 12),

          _buildDetailRow(
            icon: Icons.medical_services_outlined,
            label: 'Motivo',
            value: _currentApp.reason ?? 'Consulta Odontológica',
            primaryColor: primaryColor,
            textDark: textDark,
          ),
          const SizedBox(height: 12),

          _buildDetailRow(
            icon: Icons.calendar_today_rounded,
            label: 'Fecha',
            value: dateDisplay,
            primaryColor: primaryColor,
            textDark: textDark,
          ),
          const SizedBox(height: 12),

          _buildDetailRow(
            icon: Icons.access_time_rounded,
            label: 'Horario',
            value: '$startDisplay – $endDisplay',
            primaryColor: primaryColor,
            textDark: textDark,
          ),
          const SizedBox(height: 12),

          _buildDetailRow(
            icon: Icons.timer_outlined,
            label: 'Duración',
            value: '${_currentApp.durationMinutes} minutos',
            primaryColor: primaryColor,
            textDark: textDark,
          ),
          const SizedBox(height: 12),

          _buildDetailRow(
            icon: Icons.info_outline,
            label: 'Estado',
            value: statusLabel,
            primaryColor: primaryColor,
            textDark: statusTextColor,
          ),

          // Mensaje de cancelación si aplica
          if (_currentApp.cancellationReason != null && _currentApp.cancellationReason!.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.cancel_outlined, color: Color(0xFFDC2626), size: 18),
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

          // Mensaje de error si falla la confirmación
          if (_errorMessage != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 24),

          // Botones de acción
          if (_isConfirming)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(),
              ),
            )
          else ...[
            if (canConfirm) ...[
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  key: const Key('patient_confirm_appointment_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 20),
                  label: const Text(
                    'Confirmar Cita',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  onPressed: _handleConfirm,
                ),
              ),
              const SizedBox(height: 10),
            ],

            if (canCancel) ...[
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  key: const Key('patient_cancel_appointment_btn'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.cancel_outlined, size: 18),
                  label: const Text(
                    'Cancelar Cita',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  onPressed: () => _showCancellationBottomSheet(context),
                ),
              ),
              const SizedBox(height: 10),
            ],

            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                key: const Key('patient_modal_back_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textDark,
                  side: BorderSide(color: borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Volver'),
              ),
            ),
          ],
        ],
        ),
      ),
    );
  }

  Widget _buildDetailRow({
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
          width: 85,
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
