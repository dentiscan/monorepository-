import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/appointment_repository.dart';

/// Estados de disponibilidad de un día en el calendario de la clínica.
enum DayAvailabilityStatus {
  past,            // Fecha anterior al día actual -> atenuado, deshabilitado para reserva
  closed,          // Clínica cerrada (no laborable habitual o feriado especial) -> ROJO
  fullyBooked,     // Clínica abierta pero todas las horas ocupadas -> ROJO
  noFit,           // Clínica abierta pero ningún intervalo alcanza la duración -> ROJO
  partiallyBooked, // Clínica abierta, al menos 1 horario disponible, pero con citas ya reservadas -> VERDE con PUNTO ROJO
  available,       // Al menos 1 horario disponible y sin citas previas (totalmente libre) -> VERDE con PUNTO VERDE
}

const List<String> kMonthNames = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
];

/// Convierte string 'HH:mm' o 'HH:mm:ss' a minutos desde las 00:00.
int timeStrToMinutes(String timeStr) {
  final parts = timeStr.split(':');
  final h = int.tryParse(parts[0]) ?? 0;
  final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
  return h * 60 + m;
}

/// Convierte minutos totales a string 'HH:mm'.
String formatMinutesToTimeStr(int totalMinutes) {
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

/// Obtiene los intervalos de apertura de la clínica para un día específico,
/// aplicando feriados y excepciones con precedencia estricta sobre horarios regulares.
List<List<int>> getOperatingIntervalsForDay(DateTime day, ClinicDetailModel? clinic) {
  final dateStr = DateFormat('yyyy-MM-dd').format(day);

  // 1. Excepciones / Feriados específicos de la clínica
  if (clinic != null) {
    for (final spec in clinic.specialSchedules) {
      if (spec.specificDate == dateStr) {
        if (spec.isClosed) return [];
        if (spec.openingTime != null && spec.closingTime != null) {
          final op = timeStrToMinutes(spec.openingTime!);
          final cl = timeStrToMinutes(spec.closingTime!);
          if (op < cl) return [[op, cl]];
        }
      }
    }

    // 2. Horarios regulares
    final dow = day.weekday;
    final dayScheds = clinic.schedules.where((s) => s.dayOfWeek == dow && !s.isClosed).toList();
    if (dayScheds.isNotEmpty) {
      final intervals = <List<int>>[];
      for (final s in dayScheds) {
        if (s.openingTime != null && s.closingTime != null) {
          final op = timeStrToMinutes(s.openingTime!);
          final cl = timeStrToMinutes(s.closingTime!);
          if (op < cl) intervals.add([op, cl]);
        }
      }
      return intervals;
    }

    if (clinic.schedules.isNotEmpty) {
      return [];
    }
  }

  // Fallback estándar si no hay clínica cargada o schedules vacíos
  final dow = day.weekday;
  if (dow >= DateTime.monday && dow <= DateTime.friday) {
    return [
      [8 * 60, 13 * 60],
      [14 * 60, 18 * 60],
    ];
  } else if (dow == DateTime.saturday) {
    return [
      [8 * 60, 13 * 60],
    ];
  } else {
    return []; // Domingo cerrado por defecto
  }
}

/// Calcula el estado de disponibilidad de un día evaluando jornada, feriados, excepciones y citas activas.
DayAvailabilityStatus computeDayAvailabilityStatus({
  required DateTime day,
  required ClinicDetailModel? clinic,
  required List<AppointmentModel> appointments,
  required int durationMinutes,
  required DateTime now,
  bool allowPastEvaluation = false,
  bool isRescheduling = false,
  String? existingAppointmentId,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final isBeforeToday = day.isBefore(today);

  if (isBeforeToday && !allowPastEvaluation) {
    return DayAvailabilityStatus.past;
  }

  final dateStr = DateFormat('yyyy-MM-dd').format(day);

  // 1. Verificar si la clínica está cerrada (feriados / excepciones con prioridad estricta)
  if (clinic != null) {
    bool? isSpecialClosed;
    for (final spec in clinic.specialSchedules) {
      if (spec.specificDate == dateStr) {
        isSpecialClosed = spec.isClosed;
        break;
      }
    }

    if (isSpecialClosed != null) {
      if (isSpecialClosed) {
        return DayAvailabilityStatus.closed;
      }
    } else {
      final dow = day.weekday;
      final dayScheds = clinic.schedules.where((s) => s.dayOfWeek == dow && !s.isClosed).toList();
      if (dayScheds.isEmpty && clinic.schedules.isNotEmpty) {
        return DayAvailabilityStatus.closed;
      }
    }
  } else {
    if (day.weekday == DateTime.sunday) {
      return DayAvailabilityStatus.closed;
    }
  }

  // 2. Obtener los intervalos de apertura del día
  final intervals = getOperatingIntervalsForDay(day, clinic);
  if (intervals.isEmpty) {
    return DayAvailabilityStatus.closed;
  }

  if (isBeforeToday) {
    return DayAvailabilityStatus.past;
  }

  // 3. Comprobar si existe al menos 1 horario disponible para durationMinutes
  final isToday = day.year == now.year && day.month == now.month && day.day == now.day;
  final nowMins = now.hour * 60 + now.minute;
  final step = (durationMinutes % 30 != 0) ? 15 : 30;

  final dayAppts = appointments.where((a) {
    return a.appointmentDate == dateStr && a.status != 'CANCELADA';
  }).toList();

  bool hasAnySlotFit = false;
  bool hasAnySlotAvailable = false;

  for (final interval in intervals) {
    final openM = interval[0];
    final closeM = interval[1];

    int curStart = openM;
    while (curStart + durationMinutes <= closeM) {
      hasAnySlotFit = true;
      final curEnd = curStart + durationMinutes;

      if (isToday && curStart <= nowMins) {
        curStart += step;
        continue;
      }

      final hasOverlap = dayAppts.any((a) {
        if (isRescheduling && existingAppointmentId == a.id) return false;
        final aStart = timeStrToMinutes(a.startTime);
        final aEnd = timeStrToMinutes(a.endTime);
        return curStart < aEnd && curEnd > aStart;
      });

      if (!hasOverlap) {
        hasAnySlotAvailable = true;
        break;
      }

      curStart += step;
    }
    if (hasAnySlotAvailable) break;
  }

  if (hasAnySlotAvailable) {
    if (dayAppts.isNotEmpty) {
      return DayAvailabilityStatus.partiallyBooked;
    }
    return DayAvailabilityStatus.available;
  }

  if (!hasAnySlotFit) {
    return DayAvailabilityStatus.noFit;
  }

  return DayAvailabilityStatus.fullyBooked;
}

/// Formatea fecha de cita a formato Figma: ej. 'JUE 12 NOV'.
String formatAppointmentHeaderDate(String dateStr) {
  try {
    final clean = dateStr.split('T')[0].trim();
    final dt = DateTime.parse(clean);
    const weekdays = ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'];
    const months = ['ENE', 'FEB', 'MAR', 'ABR', 'MAY', 'JUN', 'JUL', 'AGO', 'SET', 'OCT', 'NOV', 'DIC'];
    final wd = weekdays[dt.weekday - 1];
    final m = months[dt.month - 1];
    final dayStr = dt.day.toString().padLeft(2, '0');
    return '$wd $dayStr $m';
  } catch (_) {
    return dateStr;
  }
}

/// Widget de encabezado de día de semana.
class WeekdayHeaderWidget extends StatelessWidget {
  final String label;

  const WeekdayHeaderWidget(this.label, {super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    return SizedBox(
      width: 36,
      child: Center(
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: textMuted,
          ),
        ),
      ),
    );
  }
}

/// Leyenda accesible y comprensible del calendario (Figma P-013 & O-021).
class CalendarLegendWidget extends StatelessWidget {
  final Color primaryColor;
  final Color borderColor;
  final Color cardBg;

  const CalendarLegendWidget({
    super.key,
    required this.primaryColor,
    required this.borderColor,
    required this.cardBg,
  });

  Widget _buildLegendItem({
    required String label,
    required Color color,
    required Color bgColor,
    required Color textColor,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: bgColor,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: textColor,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildLegendItem(
                label: 'Libre',
                color: const Color(0xFF16A34A),
                bgColor: const Color(0xFFDCFCE7),
                textColor: const Color(0xFF15803D),
              ),
              _buildLegendItem(
                label: 'Ocupado / No disponible',
                color: const Color(0xFFDC2626),
                bgColor: const Color(0xFFFEE2E2),
                textColor: const Color(0xFFB91C1C),
              ),
              _buildLegendItem(
                label: 'Seleccionado',
                color: primaryColor,
                bgColor: primaryColor.withValues(alpha: 0.15),
                textColor: primaryColor,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFF22C55E),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'Punto verde: Totalmente libre',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: textMuted),
              ),
              const SizedBox(width: 14),
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFFDC2626),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'Punto rojo: Ocupación parcial',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: textMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

