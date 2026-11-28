import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../finances/data/finance_repository.dart';
import '../data/appointment_repository.dart';
import 'widgets/appointment_detail_modal.dart';
import 'widgets/patient_appointment_confirm_modal.dart';
import 'widgets/clinic_calendar_common.dart';

/// P-013: Agenda del paciente / Calendario de Citas (Figma Nodo 1984-38835)
/// Estructura Oficial:
/// Encabezado: "Calendario de Citas"
/// Sección 1: Calendario mensual completo con disponibilidad real de la clínica (O-021)
/// Sección 2: PRÓXIMAS SESIONES (Citas vigentes)
/// Sección 3: SESIONES ANTERIORES (Historial de consultas finalizadas)
class P013PatientAgendaScreen extends StatefulWidget {
  final DateTime? initialDate;
  final AppointmentRepository? repository;
  final FinanceRepository? financeRepository;
  final DateTime? clockNow;
  final String? patientId;
  final String? patientName;
  final bool isDentistView;

  const P013PatientAgendaScreen({
    super.key,
    this.initialDate,
    this.repository,
    this.financeRepository,
    this.clockNow,
    this.patientId,
    this.patientName,
    this.isDentistView = false,
  });

  @override
  State<P013PatientAgendaScreen> createState() => _P013PatientAgendaScreenState();
}

class _P013PatientAgendaScreenState extends State<P013PatientAgendaScreen> {
  late final AppointmentRepository _repo;
  late final FinanceRepository _financeRepo;

  DateTime get _now => widget.clockNow ?? DateTime.now();

  late DateTime _displayedMonth;
  DateTime? _selectedDay;
  bool _filterByDay = false;

  bool _isLoading = true;
  String? _errorMessage;

  ClinicDetailModel? _clinic;
  List<AppointmentModel> _patientAppointments = [];
  List<AppointmentModel> _clinicBusySlots = [];
  Set<String> _paidOrderNumbers = {};

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? AppointmentRepository();
    _financeRepo = widget.financeRepository ?? FinanceRepository();

    if (widget.initialDate != null) {
      _selectedDay = widget.initialDate!;
      _displayedMonth = DateTime(widget.initialDate!.year, widget.initialDate!.month, 1);
      _filterByDay = true;
    } else {
      final today = DateTime(_now.year, _now.month, _now.day);
      _selectedDay = today;
      _displayedMonth = DateTime(today.year, today.month, 1);
      _filterByDay = false;
    }

    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // 1. Cargar datos de la clínica del paciente (horarios y feriados)
      try {
        _clinic = await _repo.getMyClinic();
      } catch (_) {}

      // 2. Cargar todas las citas del paciente (filtradas por patientId si es odontólogo o todas del paciente autenticado)
      if (widget.patientId != null && widget.patientId!.isNotEmpty) {
        _patientAppointments = await _repo.getAppointments(patientId: widget.patientId);
      } else {
        _patientAppointments = await _repo.getAppointments();
      }

      // 3. Cargar pagos del paciente para asociar badges de pago si aplica
      try {
        final pid = widget.patientId ?? (_patientAppointments.isNotEmpty ? _patientAppointments.first.patientId : null);
        if (pid != null && pid.isNotEmpty) {
          final payments = await _financeRepo.getPatientPayments(pid);
          final set = <String>{};
          for (final p in payments) {
            final notes = p.notes ?? '';
            final match = RegExp(r'ORD-\d{4}-\d{4}').firstMatch(notes);
            if (match != null) {
              set.add(match.group(0)!);
            }
            if (p.orderId != null && p.orderId!.isNotEmpty) {
              set.add(p.orderId!);
            }
          }
          _paidOrderNumbers = set;
        }
      } catch (_) {}

      // 4. Cargar slots ocupados del mes para la cuadrícula de disponibilidad
      await _fetchMonthAvailabilityData();

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  Future<void> _fetchMonthAvailabilityData() async {
    final startOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month, 1);
    final endOfMonth = DateTime(_displayedMonth.year, _displayedMonth.month + 1, 0);

    final startStr = DateFormat('yyyy-MM-dd').format(startOfMonth);
    final endStr = DateFormat('yyyy-MM-dd').format(endOfMonth);

    try {
      final List<AppointmentModel> busy;
      if (widget.isDentistView) {
        busy = await _repo.getAppointments(startDate: startStr, endDate: endStr);
      } else {
        busy = await _repo.getClinicBusySlots(startDate: startStr, endDate: endStr);
      }
      if (mounted) {
        setState(() {
          _clinicBusySlots = busy;
        });
      }
    } catch (_) {}
  }

  void _changeMonth(int delta) {
    final nextMonthDate = DateTime(_displayedMonth.year, _displayedMonth.month + delta, 1);
    _setDisplayedMonth(nextMonthDate.year, nextMonthDate.month);
  }

  void _setDisplayedMonth(int year, int month) {
    setState(() {
      _displayedMonth = DateTime(year, month, 1);

      if (_selectedDay != null &&
          (_selectedDay!.year != year || _selectedDay!.month != month)) {
        final daysInMonth = DateTime(year, month + 1, 0).day;
        final clampedDay = _selectedDay!.day.clamp(1, daysInMonth);
        _selectedDay = DateTime(year, month, clampedDay);
      }
    });

    _fetchMonthAvailabilityData();
  }

  void _onMonthPicked(int selectedMonth) {
    _setDisplayedMonth(_displayedMonth.year, selectedMonth);
  }

  void _onYearPicked(int selectedYear) {
    _setDisplayedMonth(selectedYear, _displayedMonth.month);
  }

  void _onDaySelected(DateTime day) {
    setState(() {
      if (_selectedDay != null &&
          _selectedDay!.year == day.year &&
          _selectedDay!.month == day.month &&
          _selectedDay!.day == day.day &&
          _filterByDay) {
        // Al tocar el mismo día ya seleccionado, desactiva el filtro para ver todas las sesiones
        _filterByDay = false;
      } else {
        _selectedDay = day;
        _filterByDay = true;
      }
    });
  }

  DayAvailabilityStatus _computeDayStatus(DateTime day) {
    // Combinamos las citas ocupadas de la clínica con las del propio paciente para evaluar disponibilidad real
    final combinedAppointments = <AppointmentModel>[
      ..._clinicBusySlots,
      ..._patientAppointments,
    ];

    return computeDayAvailabilityStatus(
      day: day,
      clinic: _clinic,
      appointments: combinedAppointments,
      durationMinutes: 60, // 60 min según requerimiento de Radiografía / Evaluación Inicial
      now: _now,
      allowPastEvaluation: false,
    );
  }

  List<AppointmentModel> get _upcomingAppointments {
    final list = _patientAppointments.where((a) {
      return !_isAppointmentPast(a);
    }).toList();

    list.sort((a, b) => _compareAppointments(a, b, ascending: true));

    if (_filterByDay && _selectedDay != null) {
      final selectedDateStr = DateFormat('yyyy-MM-dd').format(_selectedDay!);
      return list.where((a) => a.appointmentDate.split('T')[0].trim() == selectedDateStr).toList();
    }

    return list;
  }

  List<AppointmentModel> get _pastAppointments {
    final list = _patientAppointments.where((a) {
      return _isAppointmentPast(a);
    }).toList();

    list.sort((a, b) => _compareAppointments(a, b, ascending: false));

    if (_filterByDay && _selectedDay != null) {
      final selectedDateStr = DateFormat('yyyy-MM-dd').format(_selectedDay!);
      return list.where((a) => a.appointmentDate.split('T')[0].trim() == selectedDateStr).toList();
    }

    return list;
  }

  bool _isAppointmentPast(AppointmentModel appt) {
    try {
      final clean = appt.appointmentDate.split('T')[0].trim();
      final parts = clean.split('-');
      if (parts.length == 3) {
        final y = int.parse(parts[0]);
        final m = int.parse(parts[1]);
        final d = int.parse(parts[2]);

        final timeParts = appt.endTime.split(':');
        final endH = int.parse(timeParts[0]);
        final endM = int.parse(timeParts.length > 1 ? timeParts[1] : '0');

        final apptEnd = DateTime(y, m, d, endH, endM);
        return apptEnd.isBefore(_now);
      }
    } catch (_) {}
    return false;
  }

  int _compareAppointments(AppointmentModel a, AppointmentModel b, {required bool ascending}) {
    try {
      final aDate = a.appointmentDate.split('T')[0].trim();
      final bDate = b.appointmentDate.split('T')[0].trim();
      final aTime = a.startTime.length >= 5 ? a.startTime.substring(0, 5) : a.startTime;
      final bTime = b.startTime.length >= 5 ? b.startTime.substring(0, 5) : b.startTime;

      final aStr = '$aDate $aTime';
      final bStr = '$bDate $bTime';

      return ascending ? aStr.compareTo(bStr) : bStr.compareTo(aStr);
    } catch (_) {
      return 0;
    }
  }

  String _formatTime(String timeStr) {
    if (timeStr.length >= 5) {
      return timeStr.substring(0, 5);
    }
    return timeStr;
  }

  bool _isAppointmentPaid(AppointmentModel appt) {
    if (appt.notes != null) {
      for (final orderNum in _paidOrderNumbers) {
        if (appt.notes!.contains(orderNum)) return true;
      }
      if (appt.notes!.contains('ORD-')) return true;
    }
    final st = appt.status.toUpperCase();
    return st == 'CONFIRMADA' || st == 'CONFIRMED';
  }

  String _formatFilterDate(DateTime day) {
    const weekdays = [
      'Lunes',
      'Martes',
      'Miércoles',
      'Jueves',
      'Viernes',
      'Sábado',
      'Domingo',
    ];
    const months = [
      'enero',
      'febrero',
      'marzo',
      'abril',
      'mayo',
      'junio',
      'julio',
      'agosto',
      'septiembre',
      'octubre',
      'noviembre',
      'diciembre',
    ];
    final wd = weekdays[day.weekday - 1];
    final m = months[day.month - 1];
    return '$wd ${day.day} de $m';
  }

  // ==========================================
  // WIDGET BUILDERS: CALENDARIO FIGMA
  // ==========================================

  Widget _buildMonthDropdownButton(Color primaryColor, Color textDark, Color borderColor, Color cardBg) {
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
        key: const Key('patient_month_picker_btn'),
        tooltip: 'Seleccionar mes',
        offset: const Offset(0, 42),
        onSelected: (monthIndex) => _onMonthPicked(monthIndex),
        itemBuilder: (ctx) {
          return List.generate(12, (i) {
            final monthIndex = i + 1;
            final isCurrent = _displayedMonth.month == monthIndex;

            return PopupMenuItem<int>(
              key: Key('patient_month_option_$monthIndex'),
              value: monthIndex,
              child: Text(
                kMonthNames[i],
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                  color: isCurrent ? primaryColor : textDark,
                ),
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
                kMonthNames[_displayedMonth.month - 1],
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
    // Permite navegar años pasados y futuros: desde currentYear - 2 hasta currentYear + 5
    final allowedYears = List.generate(8, (i) => currentYear - 2 + i);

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
        key: const Key('patient_year_picker_btn'),
        tooltip: 'Seleccionar año',
        offset: const Offset(0, 42),
        onSelected: (yr) => _onYearPicked(yr),
        itemBuilder: (ctx) {
          return allowedYears.map((yr) {
            final isSelected = _displayedMonth.year == yr;
            return PopupMenuItem<int>(
              key: Key('patient_year_option_$yr'),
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

    // Celdas vacías previas al día 1
    for (int i = 1; i < startingWeekday; i++) {
      dayWidgets.add(const SizedBox(height: 42));
    }

    // Días del mes
    for (int day = 1; day <= daysInMonth; day++) {
      final currentDay = DateTime(_displayedMonth.year, _displayedMonth.month, day);
      final isSelected = _selectedDay != null &&
          currentDay.year == _selectedDay!.year &&
          currentDay.month == _selectedDay!.month &&
          currentDay.day == _selectedDay!.day;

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
        cellText = textMuted.withValues(alpha: 0.4);
        dotColor = null;
        semanticsStatus = 'fecha pasada';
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
        semanticsStatus = 'sin disponibilidad';
      } else if (isPartiallyBooked) {
        // Ocupación parcial: verde con PUNTO ROJO
        cellBg = const Color(0xFFF0FDF4);
        cellBorder = const BorderSide(color: Color(0xFFBBF7D0));
        cellText = const Color(0xFF15803D);
        dotColor = const Color(0xFFDC2626);
        semanticsStatus = 'ocupación parcial disponible';
      } else {
        // Totalmente libre: verde con PUNTO VERDE
        cellBg = const Color(0xFFF0FDF4);
        cellBorder = const BorderSide(color: Color(0xFFBBF7D0));
        cellText = const Color(0xFF15803D);
        dotColor = const Color(0xFF22C55E);
        semanticsStatus = 'totalmente libre disponible';
      }

      dayWidgets.add(
        Semantics(
          label: 'Día $day, $semanticsStatus',
          button: true,
          child: InkWell(
            key: Key('patient_calendar_day_$day'),
            onTap: () => _onDaySelected(currentDay),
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

  // ==========================================
  // WIDGET BUILDERS: TARJETAS DE SESIONES FIGMA
  // ==========================================

  Widget _buildAppointmentCard({
    required AppointmentModel appt,
    required bool isPast,
    required Color cardBg,
    required Color surfaceBorder,
    required Color textPrimary,
    required Color textSecondary,
    required bool isDark,
  }) {
    final st = appt.status.toUpperCase();
    final isConfirmed = st == 'CONFIRMADA' || st == 'CONFIRMED';
    final isCancelled = st == 'CANCELADA' || st == 'CANCELLED';
    final isCompleted = st == 'ATENDIDA' || st == 'COMPLETADA' || st == 'COMPLETED';

    Color statusColor;
    Color statusBg;
    Color statusBorder;
    String statusLabel;

    if (isCancelled) {
      statusColor = const Color(0xFFDC2626);
      statusBg = const Color(0xFFFEE2E2);
      statusBorder = const Color(0xFFFECACA);
      statusLabel = 'Cancelada';
    } else if (isCompleted) {
      statusColor = const Color(0xFF0369A1);
      statusBg = const Color(0xFFE0F2FE);
      statusBorder = const Color(0xFFBAE6FD);
      statusLabel = 'Atendida';
    } else if (isConfirmed) {
      statusColor = const Color(0xFF15803D);
      statusBg = const Color(0xFFDCFCE7);
      statusBorder = const Color(0xFF86EFAC);
      statusLabel = isPast ? 'Confirmada (Fecha pasada)' : 'Confirmada';
    } else {
      statusColor = const Color(0xFF0284C7);
      statusBg = const Color(0xFFE0F2FE);
      statusBorder = const Color(0xFFBAE6FD);
      statusLabel = isPast ? 'Programada (Fecha pasada)' : 'Programada';
    }

    final headerDateStr = formatAppointmentHeaderDate(appt.appointmentDate);
    final startTime = _formatTime(appt.startTime);
    final endTime = _formatTime(appt.endTime);
    final durationMin = appt.durationMinutes;
    final isPaid = _isAppointmentPaid(appt);

    return InkWell(
      key: Key('appointment_card_${appt.id}'),
      onTap: () {
        if (widget.isDentistView) {
          AppointmentDetailModal.show(
            context,
            appointment: appt,
            isPast: isPast,
            repository: _repo,
            onRefresh: _loadInitialData,
          );
        } else {
          PatientAppointmentConfirmModal.show(
            context,
            appointment: appt,
            clinic: _clinic,
            isPast: isPast,
            repository: _repo,
            onConfirmed: _loadInitialData,
          );
        }
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: surfaceBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Fila superior: Fecha, Status Badge, Paid Badge
            Row(
              children: [
                Text(
                  headerDateStr,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0369A1),
                    letterSpacing: 0.5,
                  ),
                ),
                const Spacer(),
                if (isPaid && !isCancelled) ...[
                  Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF86EFAC)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.check_circle_outline_rounded, size: 12, color: Color(0xFF15803D)),
                        SizedBox(width: 3),
                        Text(
                          'Pagado',
                          style: TextStyle(
                            color: Color(0xFF15803D),
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: statusBorder),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Motivo o Procedimiento
            Text(
              appt.reason ?? 'Radiografía Panorámica',
              style: TextStyle(
                color: textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),

            // Horario y Duración
            Row(
              children: [
                const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF0284C7)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$startTime – $endTime ($durationMin min)',
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Clínica
            Row(
              children: [
                const Icon(Icons.local_hospital_outlined, size: 16, color: Color(0xFF0284C7)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    appt.notes != null && appt.notes!.startsWith('Clínica')
                        ? appt.notes!
                        : (_clinic?.name ?? 'Clínica Dental Controlada QA'),
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 12.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            // Referencia de Orden Clínica
            if (appt.notes != null && appt.notes!.contains('ORD-')) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  appt.notes!,
                  style: TextStyle(
                    color: textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],

            // Motivo de cancelación si existe
            if (isCancelled && appt.cancellationReason != null && appt.cancellationReason!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 14, color: Color(0xFFDC2626)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Motivo: ${appt.cancellationReason}',
                        style: const TextStyle(
                          color: Color(0xFFB91C1C),
                          fontSize: 11.5,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyStateCard({
    required String message,
    required IconData icon,
    required Color cardBg,
    required Color surfaceBorder,
    required Color textSecondary,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: surfaceBorder),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFE0F2FE),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: const Color(0xFF0284C7), size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: textSecondary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final primaryColor = isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7);

    final upcoming = _upcomingAppointments;
    final past = _pastAppointments;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0.5,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Calendario de Citas',
              style: TextStyle(color: textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            if (widget.isDentistView && widget.patientName != null && widget.patientName!.isNotEmpty)
              Text(
                widget.patientName!,
                style: TextStyle(color: textSecondary, fontSize: 12, fontWeight: FontWeight.w500),
              ),
          ],
        ),
        centerTitle: false,
        leading: IconButton(
          key: const Key('patient_agenda_back_button'),
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go(widget.isDentistView ? '/dashboard' : '/patient/dashboard');
            }
          },
        ),
        actions: [
          IconButton(
            key: const Key('patient_agenda_refresh_button'),
            icon: Icon(Icons.refresh_rounded, color: textSecondary),
            onPressed: _loadInitialData,
          ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? Center(
                child: CircularProgressIndicator(color: primaryColor),
              )
            : _errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 40),
                          const SizedBox(height: 12),
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: textPrimary, fontSize: 14),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _loadInitialData,
                            child: const Text('Reintentar'),
                          ),
                        ],
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _loadInitialData,
                    color: primaryColor,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ==========================================
                          // SECCIÓN 1: CALENDARIO MENSUAL COMPLETO (FIGMA P-013)
                          // ==========================================
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: surfaceBorder),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.03),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                // Navegación mensual interactiva
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    IconButton(
                                      key: const Key('patient_prev_month_btn'),
                                      icon: const Icon(Icons.chevron_left_rounded),
                                      color: textPrimary,
                                      onPressed: () => _changeMonth(-1),
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _buildMonthDropdownButton(primaryColor, textPrimary, surfaceBorder, cardBg),
                                        const SizedBox(width: 8),
                                        _buildYearDropdownButton(primaryColor, textPrimary, surfaceBorder, cardBg),
                                      ],
                                    ),
                                    IconButton(
                                      key: const Key('patient_next_month_btn'),
                                      icon: const Icon(Icons.chevron_right_rounded),
                                      color: textPrimary,
                                      onPressed: () => _changeMonth(1),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),

                                // Encabezados de días de la semana
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                                  children: const [
                                    WeekdayHeaderWidget('L'),
                                    WeekdayHeaderWidget('M'),
                                    WeekdayHeaderWidget('M'),
                                    WeekdayHeaderWidget('J'),
                                    WeekdayHeaderWidget('V'),
                                    WeekdayHeaderWidget('S'),
                                    WeekdayHeaderWidget('D'),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Divider(height: 1, color: surfaceBorder),
                                const SizedBox(height: 8),

                                // Cuadrícula de fechas con disponibilidad
                                _buildCalendarDaysGrid(primaryColor, textPrimary, textSecondary, surfaceBorder),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Leyenda accesible oficial
                          CalendarLegendWidget(
                            primaryColor: primaryColor,
                            borderColor: surfaceBorder,
                            cardBg: cardBg,
                          ),
                          const SizedBox(height: 16),

                          // Barra de filtro por fecha seleccionada
                          if (_selectedDay != null && _filterByDay) ...[
                            Container(
                              key: const Key('patient_day_filter_bar'),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: primaryColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: primaryColor.withValues(alpha: 0.25)),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.filter_alt_outlined, size: 18, color: primaryColor),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Filtrando por día: ${_formatFilterDate(_selectedDay!)}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: primaryColor,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  TextButton(
                                    key: const Key('patient_clear_filter_button'),
                                    onPressed: () {
                                      setState(() {
                                        _filterByDay = false;
                                      });
                                    },
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: const Text(
                                      'Ver todas',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // ==========================================
                          // SECCIÓN 2: PRÓXIMAS SESIONES (FIGMA P-013)
                          // ==========================================
                          Row(
                            children: [
                              Text(
                                'PRÓXIMAS SESIONES (${upcoming.length})',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0369A1),
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'Vigentes',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          if (upcoming.isEmpty)
                            _buildEmptyStateCard(
                              message: _filterByDay
                                  ? 'No tienes próximas sesiones programadas para la fecha seleccionada.'
                                  : 'No tienes próximas sesiones programadas.',
                              icon: Icons.event_available_outlined,
                              cardBg: cardBg,
                              surfaceBorder: surfaceBorder,
                              textSecondary: textSecondary,
                            )
                          else
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: upcoming.length,
                              separatorBuilder: (ctx, i) => const SizedBox(height: 10),
                              itemBuilder: (ctx, i) {
                                return _buildAppointmentCard(
                                  appt: upcoming[i],
                                  isPast: false,
                                  cardBg: cardBg,
                                  surfaceBorder: surfaceBorder,
                                  textPrimary: textPrimary,
                                  textSecondary: textSecondary,
                                  isDark: isDark,
                                );
                              },
                            ),
                          const SizedBox(height: 24),

                          // ==========================================
                          // SECCIÓN 3: SESIONES ANTERIORES (FIGMA P-013)
                          // ==========================================
                          Row(
                            children: [
                              Text(
                                'SESIONES ANTERIORES (${past.length})',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: textSecondary,
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                'Historial',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          if (past.isEmpty)
                            _buildEmptyStateCard(
                              message: _filterByDay
                                  ? 'No hay sesiones anteriores para la fecha seleccionada.'
                                  : 'No hay sesiones anteriores registradas en tu historial.',
                              icon: Icons.history_rounded,
                              cardBg: cardBg,
                              surfaceBorder: surfaceBorder,
                              textSecondary: textSecondary,
                            )
                          else
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: past.length,
                              separatorBuilder: (ctx, i) => const SizedBox(height: 10),
                              itemBuilder: (ctx, i) {
                                return _buildAppointmentCard(
                                  appt: past[i],
                                  isPast: true,
                                  cardBg: cardBg,
                                  surfaceBorder: surfaceBorder,
                                  textPrimary: textPrimary,
                                  textSecondary: textSecondary,
                                  isDark: isDark,
                                );
                              },
                            ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }
}
