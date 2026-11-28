import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';

/// P-066: Horario Ocupado / Conflicto al agendar cita (Figma Nodo 1984-47829)
/// Se despliega cuando el horario seleccionado se ocupa antes de confirmar la reserva.
class P066SlotOccupiedScreen extends StatelessWidget {
  final String requestedDate;
  final String requestedTime;
  final String? reason;

  const P066SlotOccupiedScreen({
    super.key,
    required this.requestedDate,
    required this.requestedTime,
    this.reason = 'Radiografía Panorámica',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bg = isDark ? AppColors.figmaDarkBg : Colors.white;
    final cardBg = isDark ? AppColors.figmaDarkCard : const Color(0xFFF8FAFC);
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        title: Text(
          'Agendar cita',
          style: TextStyle(color: textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () => Navigator.of(context).pop('ANOTHER_SLOT'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 16),
              // Icono de advertencia / reloj ocupado
              Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFFDE68A), width: 2),
                  ),
                  child: const Icon(
                    Icons.access_time_filled_rounded,
                    color: Color(0xFFD97706),
                    size: 42,
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Título y aviso Figma P-066
              Text(
                'Esta hora acaba de ocuparse',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Selecciona uno de los horarios disponibles para continuar tu solicitud.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: textSecondary,
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),

              // Tarjeta con detalle del horario en conflicto
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: surfaceBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, color: Color(0xFF0284C7), size: 18),
                        const SizedBox(width: 10),
                        Text('Fecha solicitada:', style: TextStyle(color: textSecondary, fontSize: 13)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            requestedDate,
                            textAlign: TextAlign.end,
                            style: TextStyle(color: textPrimary, fontSize: 13.5, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.schedule_outlined, color: Color(0xFF0284C7), size: 18),
                        const SizedBox(width: 10),
                        Text('Hora solicitada:', style: TextStyle(color: textSecondary, fontSize: 13)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            requestedTime,
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              color: Color(0xFFDC2626),
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.medical_services_outlined, color: Color(0xFF0284C7), size: 18),
                        const SizedBox(width: 10),
                        Text('Procedimiento:', style: TextStyle(color: textSecondary, fontSize: 13)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            reason ?? 'Radiografía Panorámica',
                            textAlign: TextAlign.end,
                            style: TextStyle(color: textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Botón «Ver otro horario» (permite seleccionar otra hora conservando la orden)
              ElevatedButton(
                key: const Key('p066_view_another_slot_button'),
                onPressed: () => Navigator.of(context).pop('ANOTHER_SLOT'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 1,
                ),
                child: const Text(
                  'Ver otro horario',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 12),

              // Botón «Volver al calendario»
              OutlinedButton(
                key: const Key('p066_back_to_calendar_button'),
                onPressed: () => Navigator.of(context).pop('CALENDAR'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textPrimary,
                  side: BorderSide(color: surfaceBorder),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text(
                  'Volver al calendario',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
