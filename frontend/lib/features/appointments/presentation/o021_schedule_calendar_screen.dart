import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../data/appointment_repository.dart';
import 'widgets/clinic_calendar_common.dart';
export 'widgets/clinic_calendar_common.dart';

class SlotSelectionResult {
  final DateTime date;
  final String formattedDate;
  final String startTime;
  final String endTime;

  const SlotSelectionResult({
    required this.date,
    required this.formattedDate,
    required this.startTime,
    required this.endTime,
  });
}

class _SlotDisplayItem {
  final String startTime;
  final String endTime;
  final bool isOccupied;

  const _SlotDisplayItem({
    required this.startTime,
    required this.endTime,
    required this.isOccupied,
  });
}

/// O-021: Calendario de Horarios (Figma EXPORTACIONES 1984:50865)
/// Permite al odontólogo seleccionar el mes, año, día y bloque horario exacto,
/// respetando la jornada real de la clínica, descansos, cierres y la duración clínica.
class O021ScheduleCalendarScreen extends StatefulWidget {
  final DateTime? initialDate;
  final String? initialStartTime;
  final String? initialEndTime;
  final int durationMinutes;
  final bool isRescheduling;
  final String? existingAppointmentId;
  final AppointmentRepository? repository;
  final DateTime? clockNow;

  const O021ScheduleCalendarScreen({
    super.key,
    this.initialDate,
    this.initialStartTime,
    this.initialEndTime,
    this.durationMinutes = 60,
    this.isRescheduling = false,
    this.existingAppointmentId,
    this.repository,
    this.clockNow,
  });

  @override
  State<O021ScheduleCalendarScreen> createState() => _O021ScheduleCalendarScreenState();
}

class _O021ScheduleCalendarScreenState extends State<O021ScheduleCalendarScreen> {
  late final AppointmentRepository _repository;
  DateTime get _now => widget.clockNow ?? DateTime.now();

  late DateTime _displayedMonth;
  late DateTime _selectedDay;
  String? _selectedStartTime;
  String? _selectedEndTime;

  bool _isLoading = false;
  ClinicDetailModel? _clinic;
  List<AppointmentModel> _monthAppointments = [];

  static const List<String> _monthNames = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppointmentRepository();

    final today = DateTime(_now.year, _now.month, _now.day);
    if (widget.initialDate != null && !widget.initialDate!.isBefore(today)) {
      _selectedDay = widget.initialDate!;
    } else {
      _selectedDay = today;
    }
    _displayedMonth = DateTime(_selectedDay.year, _selectedDay.month, 1);
    _selectedStartTime = widget.initialStartTime;
    _selectedEndTime = widget.initialEndTime;

    _loadClinicAndMonthData();
  }

  Future<void> _loadClinicAndMonthData() async {
    setState(() => _isLoading = true);

    try {
      _clinic = await _repository.getMyClinic();
    } catch (_) {}

    await _fetchAppointmentsForDisplayedMonth();

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchAppointmentsForDisplayedMonth() async {
    final startOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month, 1);
    final endOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month + 1, 0);

    final startStr = DateFormat('yyyy-MM-dd').format(startOfMonth);
    final endStr = DateFormat('yyyy-MM-dd').format(endOfMonth);

    try {
      final list = await _repository.getAppointments(
        startDate: startStr,
        endDate: endStr,
      );
      if (mounted) {
        setState(() {
          _monthAppointments = list;
        });
      }
    } catch (_) {}
  }

  bool get _canGoToPreviousMonth {
    if (_displayedMonth.year < _now.year) return false;
    if (_displayedMonth.year == _now.year && _displayedMonth.month <= _now.month) return false;
    return true;
  }

  void _changeMonth(int delta) {
    if (delta < 0 && !_canGoToPreviousMonth) return;
    final nextMonthDate = DateTime(_displayedMonth.year, _displayedMonth.month + delta, 1);
    _setDisplayedMonth(nextMonthDate.year, nextMonthDate.month);
  }

  void _setDisplayedMonth(int year, int month) {
    setState(() {
      _displayedMonth = DateTime(year, month, 1);

      final daysInMonth = DateTime(year, month + 1, 0).day;
      final clampedDay = _selectedDay.day.clamp(1, daysInMonth);
      DateTime candidate = DateTime(year, month, clampedDay);

      final today = DateTime(_now.year, _now.month, _now.day);
      if (candidate.isBefore(today)) {
        if (year == _now.year && month == _now.month) {
          candidate = today;
        } else {
          candidate = DateTime(year, month, 1);
        }
      }

      _selectedDay = candidate;
      _selectedStartTime = null;
      _selectedEndTime = null;
    });

    _fetchAppointmentsForDisplayedMonth();
  }

  void _onMonthPicked(int selectedMonth) {
    final currentYear = _now.year;
    final currentMonth = _now.month;
    int targetYear = _displayedMonth.year;

    // Regla Sección 8: Si el mes seleccionado es anterior al actual en el año en curso,
    // se interpreta automáticamente como el mes del siguiente año.
    if (targetYear == currentYear) {
      if (selectedMonth < currentMonth) {
        targetYear = currentYear + 1;
      }
    }
    // Si targetYear > currentYear, se respeta la selección explícita del año futuro.

    _setDisplayedMonth(targetYear, selectedMonth);
  }

  void _onYearPicked(int selectedYear) {
    int targetMonth = _displayedMonth.month;
    // Si se selecciona el año actual pero el mes visualizado es anterior al actual,
    // ajustar al mes actual para no entrar en fechas pasadas
    if (selectedYear == _now.year && targetMonth < _now.month) {
      targetMonth = _now.month;
    }
    _setDisplayedMonth(selectedYear, targetMonth);
  }

  void _onDaySelected(DateTime day) {
    final today = DateTime(_now.year, _now.month, _now.day);
    if (day.isBefore(today)) return;

    setState(() {
      _selectedDay = day;
      _selectedStartTime = null;
      _selectedEndTime = null;
    });
  }

  List<List<int>> _getOperatingIntervalsForDay(DateTime day) {
    final dateStr = DateFormat('yyyy-MM-dd').format(day);

    // 1. Excepciones / Feriados específicos de la clínica
    if (_clinic != null) {
      for (final spec in _clinic!.specialSchedules) {
        if (spec.specificDate == dateStr) {
          if (spec.isClosed) return [];
          if (spec.openingTime != null && spec.closingTime != null) {
            final op = _timeStrToMinutes(spec.openingTime!);
            final cl = _timeStrToMinutes(spec.closingTime!);
            if (op < cl) return [[op, cl]];
          }
        }
      }

      // 2. Horarios regulares
      final dow = day.weekday;
      final dayScheds = _clinic!.schedules.where((s) => s.dayOfWeek == dow && !s.isClosed).toList();
      if (dayScheds.isNotEmpty) {
        final intervals = <List<int>>[];
        for (final s in dayScheds) {
          if (s.openingTime != null && s.closingTime != null) {
            final op = _timeStrToMinutes(s.openingTime!);
            final cl = _timeStrToMinutes(s.closingTime!);
            if (op < cl) intervals.add([op, cl]);
          }
        }
        return intervals;
      }

      if (_clinic!.schedules.isNotEmpty) {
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

  DayAvailabilityStatus _computeDayStatus(DateTime day) {
    final today = DateTime(_now.year, _now.month, _now.day);
    if (day.isBefore(today)) {
      return DayAvailabilityStatus.past;
    }

    final dateStr = DateFormat('yyyy-MM-dd').format(day);

    // 1. Verificar si la clínica está cerrada (feriados / excepciones con prioridad estricta)
    if (_clinic != null) {
      bool? isSpecialClosed;
      for (final spec in _clinic!.specialSchedules) {
        if (spec.specificDate == dateStr) {
          isSpecialClosed = spec.isClosed;
          break;
        }
      }

      if (isSpecialClosed != null) {
        if (isSpecialClosed) {
          return DayAvailabilityStatus.closed;
        }
        // Si isSpecialClosed == false (apertura extraordinaria), tiene prioridad sobre el horario habitual
      } else {
        final dow = day.weekday;
        final dayScheds = _clinic!.schedules.where((s) => s.dayOfWeek == dow && !s.isClosed).toList();
        if (dayScheds.isEmpty && _clinic!.schedules.isNotEmpty) {
          return DayAvailabilityStatus.closed;
        }
      }
    } else {
      if (day.weekday == DateTime.sunday) {
        return DayAvailabilityStatus.closed;
      }
    }

    // 2. Obtener los intervalos de apertura del día
    final intervals = _getOperatingIntervalsForDay(day);
    if (intervals.isEmpty) {
      return DayAvailabilityStatus.closed;
    }

    // 3. Comprobar si existe al menos 1 horario disponible para widget.durationMinutes
    final isToday = day.year == _now.year && day.month == _now.month && day.day == _now.day;
    final nowMins = _now.hour * 60 + _now.minute;
    final step = (widget.durationMinutes % 30 != 0) ? 15 : 30;

    final dayAppts = _monthAppointments.where((a) {
      return a.appointmentDate == dateStr && a.status != 'CANCELADA';
    }).toList();

    bool hasAnySlotFit = false;
    bool hasAnySlotAvailable = false;

    for (final interval in intervals) {
      final openM = interval[0];
      final closeM = interval[1];

      int curStart = openM;
      while (curStart + widget.durationMinutes <= closeM) {
        hasAnySlotFit = true;
        final curEnd = curStart + widget.durationMinutes;

        if (isToday && curStart <= nowMins) {
          curStart += step;
          continue;
        }

        final hasOverlap = dayAppts.any((a) {
          if (widget.isRescheduling && widget.existingAppointmentId == a.id) return false;
          final aStart = _timeStrToMinutes(a.startTime);
          final aEnd = _timeStrToMinutes(a.endTime);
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

  List<_SlotDisplayItem> _computeSlotsForSelectedDay() {
    final intervals = _getOperatingIntervalsForDay(_selectedDay);
    if (intervals.isEmpty) return [];

    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDay);
    final isToday = _selectedDay.year == _now.year &&
        _selectedDay.month == _now.month &&
        _selectedDay.day == _now.day;
    final nowMins = _now.hour * 60 + _now.minute;

    final step = (widget.durationMinutes % 30 != 0) ? 15 : 30;
    final items = <_SlotDisplayItem>[];

    final dayAppts = _monthAppointments.where((a) {
      return a.appointmentDate == dateStr && a.status != 'CANCELADA';
    }).toList();

    for (final interval in intervals) {
      final openM = interval[0];
      final closeM = interval[1];

      int curStart = openM;
      while (curStart + widget.durationMinutes <= closeM) {
        final curEnd = curStart + widget.durationMinutes;
        final startStr = _formatMinutesToTimeStr(curStart);
        final endStr = _formatMinutesToTimeStr(curEnd);

        bool isOccupied = false;

        // Horario pasado hoy
        if (isToday && curStart <= nowMins) {
          isOccupied = true;
        }

        // Solapamiento con cita activa
        if (!isOccupied) {
          for (final a in dayAppts) {
            if (widget.isRescheduling && widget.existingAppointmentId == a.id) continue;
            final aStart = _timeStrToMinutes(a.startTime);
            final aEnd = _timeStrToMinutes(a.endTime);
            if (curStart < aEnd && curEnd > aStart) {
              isOccupied = true;
              break;
            }
          }
        }

        items.add(_SlotDisplayItem(
          startTime: startStr,
          endTime: endStr,
          isOccupied: isOccupied,
        ));

        curStart += step;
      }
    }

    return items;
  }

  int _timeStrToMinutes(String timeStr) {
    final parts = timeStr.split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    return h * 60 + m;
  }

  String _formatMinutesToTimeStr(int totalMinutes) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  void _selectSlot(String slot, String endSlot) {
    setState(() {
      _selectedStartTime = slot;
      _selectedEndTime = endSlot;
    });
  }

  void _confirmSelection() {
    if (_selectedStartTime == null || _selectedEndTime == null) return;

    Navigator.of(context).pop(SlotSelectionResult(
      date: _selectedDay,
      formattedDate: DateFormat('yyyy-MM-dd').format(_selectedDay),
      startTime: _selectedStartTime!,
      endTime: _selectedEndTime!,
    ));
  }

  Widget _buildMonthDropdownButton(Color primaryColor, Color textDark, Color borderColor, Color cardBg) {
    final currentYear = _now.year;
    final currentMonth = _now.month;
    final targetYear = _displayedMonth.year;

    return Theme(
      data: Theme.of(context).copyWith(
        popupMenuTheme: PopupMenuThemeData(
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: borderColor),
          ),
          elevation: 6,
        ),
      ),
      child: PopupMenuButton<int>(
        key: const Key('month_picker_btn'),
        tooltip: 'Seleccionar mes',
        offset: const Offset(0, 42),
        onSelected: (monthIndex) => _onMonthPicked(monthIndex),
        itemBuilder: (ctx) {
          return List.generate(12, (i) {
            final monthIndex = i + 1;
            final isCurrent = _displayedMonth.month == monthIndex;
            final isPastInCurrentYear = (targetYear == currentYear && monthIndex < currentMonth);

            return PopupMenuItem<int>(
              key: Key('month_option_$monthIndex'),
              value: monthIndex,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _monthNames[i],
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                      color: isCurrent ? primaryColor : (isPastInCurrentYear ? const Color(0xFFB45309) : textDark),
                    ),
                  ),
                  if (isPastInCurrentYear) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '-> ${_now.year + 1}',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                      ),
                    ),
                  ],
                ],
              ),
            );
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _monthNames[_displayedMonth.month - 1],
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textDark,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: primaryColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildYearDropdownButton(Color primaryColor, Color textDark, Color borderColor, Color cardBg) {
    final currentYear = _now.year;
    final allowedYears = List.generate(11, (i) => currentYear + i); // Dinámico hasta +10 años

    return Theme(
      data: Theme.of(context).copyWith(
        popupMenuTheme: PopupMenuThemeData(
          color: cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: borderColor),
          ),
          elevation: 6,
        ),
      ),
      child: PopupMenuButton<int>(
        key: const Key('year_picker_btn'),
        tooltip: 'Seleccionar año',
        offset: const Offset(0, 42),
        onSelected: (yr) => _onYearPicked(yr),
        itemBuilder: (ctx) {
          return allowedYears.map((yr) {
            final isSelected = _displayedMonth.year == yr;
            return PopupMenuItem<int>(
              key: Key('year_option_$yr'),
              value: yr,
              child: Text(
                '$yr',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? primaryColor : textDark,
                ),
              ),
            );
          }).toList();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${_displayedMonth.year}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textDark,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: primaryColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarDaysGrid(Color primaryColor, Color textDark, Color textMuted, Color borderColor) {
    final firstDayOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month, 1);
    final daysInMonth = DateTime(_displayedMonth.year, _displayedMonth.month + 1, 0).day;
    final startingWeekday = firstDayOfMonth.weekday; // 1 = Lunes, 7 = Domingo

    final List<Widget> dayWidgets = [];

    // Celdas vacías previas
    for (int i = 1; i < startingWeekday; i++) {
      dayWidgets.add(const SizedBox(height: 42));
    }

    // Días del mes
    for (int day = 1; day <= daysInMonth; day++) {
      final currentDay = DateTime(_displayedMonth.year, _displayedMonth.month, day);
      final isSelected = currentDay.year == _selectedDay.year &&
          currentDay.month == _selectedDay.month &&
          currentDay.day == _selectedDay.day;

      final status = _computeDayStatus(currentDay);
      final isPast = status == DayAvailabilityStatus.past;
      final isClosed = status == DayAvailabilityStatus.closed;
      final isNoSlots = status == DayAvailabilityStatus.fullyBooked || status == DayAvailabilityStatus.noFit;
      final isPartiallyBooked = status == DayAvailabilityStatus.partiallyBooked;

      Color cellBg;
      BorderSide cellBorder;
      Color cellText;
      Color? dotColor;
      String semanticsStatus;

      if (isSelected) {
        cellBg = primaryColor;
        cellBorder = BorderSide.none;
        cellText = Colors.white;
        // Seleccionado: punto verde si sin citas, punto rojo si ocupación parcial
        if (isPartiallyBooked) {
          dotColor = const Color(0xFFEF4444);
        } else if (status == DayAvailabilityStatus.available) {
          dotColor = const Color(0xFF4ADE80);
        } else {
          dotColor = null;
        }
        semanticsStatus = 'seleccionado';
      } else if (isPast) {
        cellBg = Colors.transparent;
        cellBorder = BorderSide.none;
        cellText = textMuted.withValues(alpha: 0.35);
        dotColor = null;
        semanticsStatus = 'fecha pasada no disponible';
      } else if (isClosed) {
        cellBg = const Color(0xFFFEF2F2);
        cellBorder = const BorderSide(color: Color(0xFFFECACA));
        cellText = const Color(0xFFDC2626);
        dotColor = const Color(0xFFEF4444);
        semanticsStatus = 'clínica cerrada';
      } else if (isNoSlots) {
        cellBg = const Color(0xFFFEF2F2);
        cellBorder = const BorderSide(color: Color(0xFFFECACA));
        cellText = const Color(0xFFDC2626);
        dotColor = const Color(0xFFEF4444);
        semanticsStatus = 'sin horarios disponibles';
      } else if (isPartiallyBooked) {
        // Parcialmente ocupado: verde claro, borde verde, texto verde, PUNTO ROJO (seleccionable)
        cellBg = const Color(0xFFF0FDF4);
        cellBorder = const BorderSide(color: Color(0xFFBBF7D0));
        cellText = const Color(0xFF15803D);
        dotColor = const Color(0xFFDC2626);
        semanticsStatus = 'ocupación parcial disponible';
      } else {
        // Totalmente libre: verde claro, borde verde, texto verde, PUNTO VERDE
        cellBg = const Color(0xFFF0FDF4);
        cellBorder = const BorderSide(color: Color(0xFFBBF7D0));
        cellText = const Color(0xFF15803D);
        dotColor = const Color(0xFF22C55E);
        semanticsStatus = 'totalmente libre disponible';
      }

      dayWidgets.add(
        Semantics(
          label: 'Día $day, $semanticsStatus',
          button: !isPast,
          child: InkWell(
            key: Key('calendar_day_$day'),
            onTap: isPast ? null : () => _onDaySelected(currentDay),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: cellBg,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(cellBorder),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: primaryColor.withValues(alpha: 0.35),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        )
                      ]
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                      color: cellText,
                    ),
                  ),
                  if (dotColor != null) ...[
                    const SizedBox(height: 2),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 7,
      mainAxisSpacing: 6,
      crossAxisSpacing: 4,
      children: dayWidgets,
    );
  }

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

  Widget _buildClosedDayCard() {
    final dow = _selectedDay.weekday;
    final weekdayNames = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
    final weekdayName = weekdayNames[dow - 1];

    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDay);
    String? specialReason;
    if (_clinic != null) {
      for (final spec in _clinic!.specialSchedules) {
        if (spec.specificDate == dateStr && spec.isClosed) {
          specialReason = spec.reason ?? 'Feriado / Cierre especial programado';
          break;
        }
      }
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.block_rounded, color: Color(0xFFDC2626), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Clínica cerrada este día',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF991B1B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  specialReason != null
                      ? '$specialReason. La clínica no atenderá en esta fecha.'
                      : 'La clínica no atiende los $weekdayName según su horario de atención configurado. Por favor, selecciona otro día hábil en el calendario.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFB91C1C),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoFitCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.timer_off_outlined, color: Color(0xFFDC2626), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sin intervalos suficientes',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF991B1B),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'La jornada de este día no cuenta con un bloque continuo de ${widget.durationMinutes} minutos libre debido a pausas de atención o citas previas. Intenta con una duración menor o selecciona otra fecha.',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFB91C1C),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFullyBookedCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.event_busy_rounded, color: Color(0xFFDC2626), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Jornada completamente ocupada',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF991B1B),
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Todas las horas de atención de este día se encuentran reservadas por otros pacientes.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFFB91C1C),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildSpecialScheduleBanner(Color primaryColor, Color cardBg, Color borderColor) {
    if (_clinic == null) return null;
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDay);
    for (final spec in _clinic!.specialSchedules) {
      if (spec.specificDate == dateStr && !spec.isClosed) {
        final reason = spec.reason ?? 'Horario especial programado';
        final op = spec.openingTime != null ? (spec.openingTime!.length >= 5 ? spec.openingTime!.substring(0, 5) : spec.openingTime!) : '08:00';
        final cl = spec.closingTime != null ? (spec.closingTime!.length >= 5 ? spec.closingTime!.substring(0, 5) : spec.closingTime!) : '13:00';
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDF4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF86EFAC)),
          ),
          child: Row(
            children: [
              const Icon(Icons.alarm_on_rounded, color: Color(0xFF16A34A), size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$reason: Horario de atención especial de $op a $cl',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                ),
              ),
            ],
          ),
        );
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final primaryColor = isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7);

    String dayFormatted;
    try {
      dayFormatted = DateFormat("EEEE d 'de' MMMM", 'es').format(_selectedDay);
    } catch (_) {
      dayFormatted = DateFormat('yyyy-MM-dd').format(_selectedDay);
    }

    final selectedDayStatus = _computeDayStatus(_selectedDay);
    final slots = _computeSlotsForSelectedDay();
    final availableSlotsCount = slots.where((s) => !s.isOccupied).length;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text(
          widget.isRescheduling ? 'Reprogramar: Horario' : 'Calendario de Horarios',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: textDark),
        ),
        backgroundColor: cardBg,
        foregroundColor: textDark,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ==========================================
                    // 1. SELECTOR DE MES Y CALENDARIO (FIGMA O-021)
                    // ==========================================
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          // Cabecera interactiva con selectores de Mes y Año independientes
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              IconButton(
                                key: const Key('prev_month_btn'),
                                icon: const Icon(Icons.chevron_left_rounded),
                                color: _canGoToPreviousMonth ? textDark : textMuted.withValues(alpha: 0.25),
                                onPressed: _canGoToPreviousMonth ? () => _changeMonth(-1) : null,
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildMonthDropdownButton(primaryColor, textDark, borderColor, cardBg),
                                  const SizedBox(width: 8),
                                  _buildYearDropdownButton(primaryColor, textDark, borderColor, cardBg),
                                ],
                              ),
                              IconButton(
                                key: const Key('next_month_btn'),
                                icon: const Icon(Icons.chevron_right_rounded),
                                color: textDark,
                                onPressed: () => _changeMonth(1),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Días de la Semana
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: const [
                              _WeekdayHeader('L'),
                              _WeekdayHeader('M'),
                              _WeekdayHeader('M'),
                              _WeekdayHeader('J'),
                              _WeekdayHeader('V'),
                              _WeekdayHeader('S'),
                              _WeekdayHeader('D'),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Divider(height: 1, color: borderColor),
                          const SizedBox(height: 8),

                          // Grilla de Días con Estados Coloreados
                          _buildCalendarDaysGrid(primaryColor, textDark, textMuted, borderColor),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ==========================================
                    // 2. LEYENDA OFICIAL COMPLETA (FIGMA O-021)
                    // ==========================================
                    Container(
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
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: textMuted),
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
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500, color: textMuted),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ==========================================
                    // 3. BLOQUES HORARIOS DEL DÍA (FIGMA O-021)
                    // ==========================================
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              Text(
                                'Horarios para ${dayFormatted[0].toUpperCase()}${dayFormatted.substring(1)}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: textDark,
                                ),
                              ),
                              Container(
                                key: const Key('o021_available_slots_badge'),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: availableSlotsCount > 0
                                      ? (isDark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7))
                                      : (isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9)),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: availableSlotsCount > 0
                                        ? (isDark ? const Color(0xFF16A34A) : const Color(0xFF86EFAC))
                                        : (isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1)),
                                  ),
                                ),
                                child: Text(
                                  '$availableSlotsCount disponibles',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: availableSlotsCount > 0
                                        ? (isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D))
                                        : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: primaryColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${widget.durationMinutes} min / cita',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: primaryColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (_buildSpecialScheduleBanner(primaryColor, cardBg, borderColor) != null) ...[
                      _buildSpecialScheduleBanner(primaryColor, cardBg, borderColor)!,
                    ],

                    if (_isLoading)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: CircularProgressIndicator(color: primaryColor),
                        ),
                      )
                    else if (selectedDayStatus == DayAvailabilityStatus.closed)
                      _buildClosedDayCard()
                    else if (selectedDayStatus == DayAvailabilityStatus.noFit)
                      _buildNoFitCard()
                    else if (selectedDayStatus == DayAvailabilityStatus.fullyBooked && slots.isEmpty)
                      _buildFullyBookedCard()
                    else
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: slots.map((slot) {
                          final isOccupied = slot.isOccupied;
                          final isSelected = _selectedStartTime == slot.startTime;

                          Color slotBg;
                          Color slotText;
                          BorderSide slotBorder;
                          String badgeText;

                          if (isSelected) {
                            slotBg = primaryColor;
                            slotText = Colors.white;
                            slotBorder = BorderSide.none;
                            badgeText = 'ELEGIDO';
                          } else if (isOccupied) {
                            slotBg = const Color(0xFFFEF2F2);
                            slotText = const Color(0xFFDC2626);
                            slotBorder = const BorderSide(color: Color(0xFFFECACA));
                            badgeText = 'OCUPADO';
                          } else {
                            slotBg = const Color(0xFFF0FDF4);
                            slotText = const Color(0xFF166534);
                            slotBorder = const BorderSide(color: Color(0xFFBBF7D0));
                            badgeText = 'LIBRE';
                          }

                          return InkWell(
                            key: Key('slot_${slot.startTime}'),
                            onTap: isOccupied ? null : () => _selectSlot(slot.startTime, slot.endTime),
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              width: (MediaQuery.of(context).size.width - 56) / 3,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: slotBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.fromBorderSide(slotBorder),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: primaryColor.withValues(alpha: 0.3),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        )
                                      ]
                                    : null,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    slot.startTime,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: slotText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    badgeText,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                      color: slotText.withValues(alpha: 0.9),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                  ],
                ),
              ),
            ),

            // ==========================================
            // BOTÓN DE CONFIRMACIÓN (FIGMA O-021)
            // ==========================================
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: Row(
                children: [
                  if (_selectedStartTime != null && _selectedEndTime != null) ...[
                    Expanded(
                      flex: 1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Horario elegido:',
                            style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          ),
                          Text(
                            '$_selectedStartTime - $_selectedEndTime',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: textDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Expanded(
                    flex: (_selectedStartTime != null && _selectedEndTime != null) ? 2 : 1,
                    child: ElevatedButton(
                      key: const Key('confirm_date_time_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                        disabledForegroundColor: const Color(0xFF94A3B8),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: (_selectedStartTime == null || _selectedEndTime == null)
                          ? null
                          : _confirmSelection,
                      child: const Text(
                        'Confirmar Fecha y Hora',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeekdayHeader extends StatelessWidget {
  final String label;
  const _WeekdayHeader(this.label);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      child: Center(
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Color(0xFF94A3B8),
          ),
        ),
      ),
    );
  }
}
