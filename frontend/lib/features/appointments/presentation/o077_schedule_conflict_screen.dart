import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import 'o021_schedule_calendar_screen.dart';

/// O-077: Horario no disponible (Figma EXPORTACIONES 1984:51102)
/// Se presenta cuando existe un conflicto de solapamiento o concurrencia
/// de horario en la agenda odontológica.
class O077ScheduleConflictScreen extends StatelessWidget {
  final String patientId;
  final String patientName;
  final DateTime requestedDate;
  final String requestedStartTime;
  final String requestedEndTime;
  final String? reason;
  final String appointmentType;
  final String? conflictMessage;

  const O077ScheduleConflictScreen({
    super.key,
    required this.patientId,
    required this.patientName,
    required this.requestedDate,
    required this.requestedStartTime,
    required this.requestedEndTime,
    this.reason,
    this.appointmentType = 'EVALUACION',
    this.conflictMessage,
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

    String dateStr;
    try {
      dateStr = DateFormat("EEEE d 'de' MMMM, yyyy", 'es').format(requestedDate);
    } catch (_) {
      dateStr = DateFormat('yyyy-MM-dd').format(requestedDate);
    }

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: const Text('Conflicto de Horario'),
        backgroundColor: cardBg,
        foregroundColor: textDark,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(flex: 1),

              // Ícono de Conflicto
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

              // Título y Mensaje
              Text(
                'Horario no disponible',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                conflictMessage ??
                    'El bloque solicitado coincide con otra cita confirmada en el consultorio. Por favor selecciona otro intervalo libre.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: textMuted, height: 1.4),
              ),
              const SizedBox(height: 24),

              // Tarjeta de la Cita Solicitada
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.person_outline, size: 18, color: Color(0xFF64748B)),
                        const SizedBox(width: 8),
                        Text(
                          'Paciente:',
                          style: TextStyle(fontSize: 13, color: textMuted, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            patientName,
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textDark),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 18, color: Color(0xFF64748B)),
                        const SizedBox(width: 8),
                        Text(
                          'Fecha:',
                          style: TextStyle(fontSize: 13, color: textMuted, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            dateStr[0].toUpperCase() + dateStr.substring(1),
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textDark),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.access_time_rounded, size: 18, color: Color(0xFFDC2626)),
                        const SizedBox(width: 8),
                        Text(
                          'Horario solicitado:',
                          style: TextStyle(fontSize: 13, color: textMuted, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '$requestedStartTime - $requestedEndTime',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const Spacer(flex: 2),

              // Botones de Acción
              ElevatedButton.icon(
                key: const Key('choose_other_time_btn'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.calendar_month_outlined),
                label: const Text('Elegir otro horario', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                onPressed: () async {
                  final result = await Navigator.push<SlotSelectionResult>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => O021ScheduleCalendarScreen(
                        initialDate: requestedDate,
                        initialStartTime: requestedStartTime,
                        initialEndTime: requestedEndTime,
                      ),
                    ),
                  );
                  if (result != null && context.mounted) {
                    Navigator.of(context).pop(result);
                  }
                },
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                key: const Key('back_to_form_btn'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textDark,
                  side: BorderSide(color: borderColor),
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Volver al formulario', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}
