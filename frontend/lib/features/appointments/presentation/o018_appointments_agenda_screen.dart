import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/guards/membership_guard.dart';
import '../data/appointment_repository.dart';
import 'o020_schedule_appointment_screen.dart';
import 'widgets/appointment_detail_modal.dart';
import '../../../../core/widgets/dentist_bottom_nav_bar.dart';
import 'widgets/o061_agenda_filters_modal.dart';

class O018AppointmentsAgendaScreen extends StatefulWidget {
  final AppointmentRepository? repository;
  final DateTime Function()? currentTimeProvider;
  final DateTime? initialDate;
  final String? initialPatientId;
  final String? initialPatientName;

  const O018AppointmentsAgendaScreen({
    super.key,
    this.repository,
    this.currentTimeProvider,
    this.initialDate,
    this.initialPatientId,
    this.initialPatientName,
  });

  @override
  State<O018AppointmentsAgendaScreen> createState() => _O018AppointmentsAgendaScreenState();
}

class _O018AppointmentsAgendaScreenState extends State<O018AppointmentsAgendaScreen> {
  late final AppointmentRepository _repository;
  late DateTime _selectedDate;
  AgendaFilters _filters = AgendaFilters();

  bool _isLoading = false;
  String? _errorMessage;
  List<AppointmentModel> _appointments = [];

  Timer? _minuteTimer;
  late DateTime _currentTime;

  DateTime _getCurrentTime() {
    if (widget.currentTimeProvider != null) {
      return widget.currentTimeProvider!();
    }
    // Hora en consultorio: America/Lima (UTC-5)
    final nowUtc = DateTime.now().toUtc();
    final lima = nowUtc.subtract(const Duration(hours: 5));
    // Normalizar a DateTime local (isUtc = false) para comparar consistentemente
    // con las fechas y horas construidas a partir de los registros de citas.
    return DateTime(lima.year, lima.month, lima.day, lima.hour, lima.minute, lima.second);
  }

  void _startMinuteTimer() {
    _minuteTimer?.cancel();
    final now = _getCurrentTime();
    final secondsUntilNextMinute = 60 - now.second;
    _minuteTimer = Timer(Duration(seconds: secondsUntilNextMinute == 0 ? 60 : secondsUntilNextMinute), () {
      if (!mounted) return;
      setState(() {
        _currentTime = _getCurrentTime();
      });
      _minuteTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          _currentTime = _getCurrentTime();
        });
      });
    });
  }

  bool get _isViewingToday {
    final now = _currentTime;
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  int _parseTimeToMinutes(String timeStr) {
    try {
      final parts = timeStr.trim().split(':');
      return int.parse(parts[0]) * 60 + int.parse(parts[1]);
    } catch (_) {
      return 0;
    }
  }

  bool _isAppointmentPast(AppointmentModel app, DateTime currentDateTime) {
    try {
      final cleanDate = app.appointmentDate.split('T')[0].trim();
      final dateParts = cleanDate.split('-');
      final year = int.parse(dateParts[0]);
      final month = int.parse(dateParts[1]);
      final day = int.parse(dateParts[2]);

      final timeParts = app.endTime.trim().split(':');
      final hour = int.parse(timeParts[0]);
      final minute = int.parse(timeParts[1]);
      final second = timeParts.length > 2 ? int.parse(timeParts[2].split('.')[0]) : 0;

      final apptEndDateTime = DateTime(year, month, day, hour, minute, second);
      return !apptEndDateTime.isAfter(currentDateTime); // fin_de_cita <= fecha_y_hora_actual
    } catch (_) {
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppointmentRepository();
    _currentTime = _getCurrentTime();

    final initial = widget.initialDate ?? _currentTime;
    _selectedDate = DateTime(initial.year, initial.month, initial.day);
    _startMinuteTimer();
    _loadAgenda();

    if (widget.initialPatientId != null && widget.initialPatientId!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openScheduleScreen(
          preselectedId: widget.initialPatientId,
          preselectedName: widget.initialPatientName,
        );
      });
    }
  }

  @override
  void didUpdateWidget(covariant O018AppointmentsAgendaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.currentTimeProvider != null) {
      setState(() {
        _currentTime = _getCurrentTime();
      });
    }
  }

  @override
  void dispose() {
    _minuteTimer?.cancel();
    _minuteTimer = null;
    super.dispose();
  }

  Future<void> _loadAgenda() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final list = await _repository.getAppointments(
        appointmentDate: dateStr,
        status: _filters.status,
        appointmentType: _filters.appointmentType,
        timeBlock: _filters.timeBlock,
      );
      if (mounted) {
        setState(() {
          _appointments = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _changeDate(int days) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: days));
    });
    _loadAgenda();
  }

  void _goToToday() {
    final now = _currentTime;
    setState(() {
      _selectedDate = DateTime(now.year, now.month, now.day);
    });
    _loadAgenda();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2025),
      lastDate: DateTime(2030),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF0284C7),
              onPrimary: Colors.white,
              onSurface: Color(0xFF0F172A),
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDate) {
      setState(() {
        _selectedDate = picked;
      });
      _loadAgenda();
    }
  }

  Future<void> _openFiltersModal() async {
    final result = await showModalBottomSheet<AgendaFilters>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => O061AgendaFiltersModal(initialFilters: _filters),
    );

    if (result != null) {
      setState(() {
        _filters = result;
      });
      _loadAgenda();
    }
  }

  Future<void> _openScheduleScreen({
    AppointmentModel? rescheduleAppt,
    String? preselectedId,
    String? preselectedName,
  }) async {
    final opName = rescheduleAppt != null ? 'Reprogramar cita' : 'Agendar nueva cita';
    if (!MembershipGuard.canPerform(context, operationName: opName)) {
      return;
    }

    final DateTime initialDate = rescheduleAppt != null
        ? DateTime.tryParse(rescheduleAppt.appointmentDate) ?? _selectedDate
        : _selectedDate;

    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => O020ScheduleAppointmentScreen(
          isRescheduling: rescheduleAppt != null,
          existingAppointmentId: rescheduleAppt?.id,
          initialPatientId: rescheduleAppt?.patientId ?? preselectedId,
          initialPatientName: rescheduleAppt?.patientName ?? preselectedName,
          initialDate: initialDate,
          initialStartTime: rescheduleAppt?.startTime,
          initialEndTime: rescheduleAppt?.endTime,
          initialReason: rescheduleAppt?.reason,
          initialNotes: rescheduleAppt?.notes,
          initialDurationMinutes: rescheduleAppt?.durationMinutes ?? 15,
        ),
      ),
    );

    if (result == true) {
      _loadAgenda();
    }
  }

  void _openDetailModal(AppointmentModel app) {
    AppointmentDetailModal.show(
      context,
      appointment: app,
      repository: _repository,
      onRefresh: () => _loadAgenda(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final appBarBg = isDark ? AppColors.figmaDarkBg : Colors.white;
    final primaryColor = isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7);

    const dayNames = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
    const monthNames = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
    final dayName = dayNames[_selectedDate.weekday - 1];
    final monthName = monthNames[_selectedDate.month - 1];
    final dateDisplay = '$dayName ${_selectedDate.day}, $monthName ${_selectedDate.year}';

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        title: Text(
          'Agenda Odontológica',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: textDark),
        ),
        backgroundColor: appBarBg,
        foregroundColor: textDark,
        elevation: 0.5,
        actions: [
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                key: const Key('o018_filters_btn'),
                tooltip: 'Filtros Avanzados (HU0056)',
                icon: Icon(Icons.filter_list_rounded, color: textDark),
                onPressed: _openFiltersModal,
              ),
              if (_filters.hasActiveFilters)
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: primaryColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Selector de Fecha y Navegación
          Container(
            color: cardBg,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: Icon(Icons.chevron_left, color: textDark),
                  onPressed: () => _changeDate(-1),
                ),
                GestureDetector(
                  onTap: _pickDate,
                  child: Row(
                    children: [
                      Icon(Icons.calendar_today_rounded, size: 18, color: primaryColor),
                      const SizedBox(width: 8),
                      Text(
                        dateDisplay[0].toUpperCase() + dateDisplay.substring(1),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: textDark,
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    if (!_isViewingToday)
                      TextButton(
                        onPressed: _goToToday,
                        child: Text(
                          'Hoy',
                          style: TextStyle(
                            color: primaryColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    IconButton(
                      icon: Icon(Icons.chevron_right, color: textDark),
                      onPressed: () => _changeDate(1),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 2. Chips Rápidos de Bloque Horario (Figma O-018 CA3)
          Container(
            color: cardBg,
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildQuickTimeChip('Todos', null),
                  const SizedBox(width: 8),
                  _buildQuickTimeChip('Mañana', 'MANANA'),
                  const SizedBox(width: 8),
                  _buildQuickTimeChip('Tarde', 'TARDE'),
                  const SizedBox(width: 8),
                  _buildQuickTimeChip('Noche', 'NOCHE'),
                ],
              ),
            ),
          ),

          Divider(height: 1, color: borderColor),

          // 3. Timeline / Lista de Citas del Día con Línea Azul Integrada
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: primaryColor))
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
                            const SizedBox(height: 12),
                            Text('Error: $_errorMessage', style: TextStyle(color: textDark)),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                              onPressed: _loadAgenda,
                              child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                            ),
                          ],
                        ),
                      )
                    : _buildTimelineView(
                        primaryColor: primaryColor,
                        textDark: textDark,
                        textMuted: textMuted,
                        cardBg: cardBg,
                        borderColor: borderColor,
                        isDark: isDark,
                      ),
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            color: cardBg,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('o018_fab_add_appointment'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add, size: 20),
                label: const Text(
                  '+ Añadir Nueva Cita',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () => _openScheduleScreen(),
              ),
            ),
          ),
          const DentistBottomNavBar(currentIndex: 1),
        ],
      ),
    );
  }

  Widget _buildQuickTimeChip(String label, String? block) {
    final isSelected = _filters.timeBlock == block;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7);

    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) {
        setState(() {
          _filters = _filters.copyWith(timeBlock: block, clearTimeBlock: block == null);
        });
        _loadAgenda();
      },
      selectedColor: primaryColor.withValues(alpha: 0.15),
      labelStyle: TextStyle(
        color: isSelected ? primaryColor : const Color(0xFF64748B),
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
  }

  Widget _buildTimelineView({
    required Color primaryColor,
    required Color textDark,
    required Color textMuted,
    required Color cardBg,
    required Color borderColor,
    required bool isDark,
  }) {
    final now = _currentTime;
    final isToday = _isViewingToday;
    final currentTimeStr = DateFormat('HH:mm').format(now);
    final currentMins = now.hour * 60 + now.minute;

    if (_appointments.isEmpty) {
      return RefreshIndicator(
        color: primaryColor,
        onRefresh: _loadAgenda,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (isToday) ...[
              CurrentTimeIndicatorLine(timeText: currentTimeStr),
              const SizedBox(height: 24),
            ],
            Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.event_available_outlined, size: 64, color: textMuted),
                  const SizedBox(height: 16),
                  Text(
                    'No hay citas programadas para esta fecha y filtros',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: textMuted),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Comprobar si alguna cita está en curso (Caso C)
    int ongoingIndex = -1;
    if (isToday) {
      for (int i = 0; i < _appointments.length; i++) {
        final app = _appointments[i];
        final sMins = _parseTimeToMinutes(app.startTime);
        final eMins = _parseTimeToMinutes(app.endTime);
        if (currentMins >= sMins && currentMins < eMins) {
          ongoingIndex = i;
          break;
        }
      }
    }

    // Si no hay cita en curso, determinar posición cronológica de la línea azul
    int insertLineBeforeIndex = -1;
    if (isToday && ongoingIndex == -1) {
      final firstAppt = _appointments.first;
      final firstStartMins = _parseTimeToMinutes(firstAppt.startTime);

      final lastAppt = _appointments.last;
      final lastEndMins = _parseTimeToMinutes(lastAppt.endTime);

      if (currentMins < firstStartMins) {
        // Caso A: Hora actual antes de la 1ª cita
        insertLineBeforeIndex = 0;
      } else if (currentMins >= lastEndMins) {
        // Caso D: Hora actual después de la última cita
        insertLineBeforeIndex = _appointments.length;
      } else {
        // Caso B: Hora actual entre dos citas
        for (int i = 0; i < _appointments.length - 1; i++) {
          final currentEnd = _parseTimeToMinutes(_appointments[i].endTime);
          final nextStart = _parseTimeToMinutes(_appointments[i + 1].startTime);
          if (currentMins >= currentEnd && currentMins <= nextStart) {
            insertLineBeforeIndex = i + 1;
            break;
          }
        }
        if (insertLineBeforeIndex == -1) {
          for (int i = 0; i < _appointments.length; i++) {
            final appStart = _parseTimeToMinutes(_appointments[i].startTime);
            if (currentMins < appStart) {
              insertLineBeforeIndex = i;
              break;
            }
          }
        }
      }
    }

    // Construir lista con items y línea de tiempo
    final List<Widget> items = [];

    for (int i = 0; i < _appointments.length; i++) {
      if (isToday && insertLineBeforeIndex == i) {
        items.add(CurrentTimeIndicatorLine(timeText: currentTimeStr));
      }

      final app = _appointments[i];
      final isOngoing = (i == ongoingIndex);
      items.add(
        _buildAppointmentCard(
          app: app,
          isOngoing: isOngoing,
          currentTimeStr: currentTimeStr,
          primaryColor: primaryColor,
          textDark: textDark,
          textMuted: textMuted,
          cardBg: cardBg,
          borderColor: borderColor,
          isDark: isDark,
        ),
      );
    }

    if (isToday && insertLineBeforeIndex == _appointments.length) {
      items.add(CurrentTimeIndicatorLine(timeText: currentTimeStr));
    }

    return RefreshIndicator(
      color: primaryColor,
      onRefresh: _loadAgenda,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) => items[index],
      ),
    );
  }

  Widget _buildAppointmentCard({
    required AppointmentModel app,
    required bool isOngoing,
    required String currentTimeStr,
    required Color primaryColor,
    required Color textDark,
    required Color textMuted,
    required Color cardBg,
    required Color borderColor,
    required bool isDark,
  }) {
    final isPast = _isAppointmentPast(app, _currentTime);

    final startDisplay = app.startTime.length >= 5 ? app.startTime.substring(0, 5) : app.startTime;
    final endDisplay = app.endTime.length >= 5 ? app.endTime.substring(0, 5) : app.endTime;

    return Card(
      elevation: 0,
      color: isOngoing
          ? (isDark ? const Color(0xFF1E2D42) : const Color(0xFFF0F9FF))
          : cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isOngoing ? primaryColor : borderColor,
          width: isOngoing ? 2 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Si la cita está activa (Caso C), la línea se integra en la cabecera interna de la tarjeta
            if (isOngoing)
              CurrentTimeIndicatorLine(
                timeText: currentTimeStr,
                isOngoing: true,
              ),

            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.access_time, size: 14, color: primaryColor),
                      const SizedBox(width: 4),
                      Text(
                        '$startDisplay - $endDisplay',
                        style: TextStyle(
                          color: primaryColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                // Regla Crítica: Ocultar etiquetas de estado si la cita ya finalizó (isPast)
                // Conservar etiquetas solo en citas activas o futuras.
                if (!isPast) _buildStatusBadge(app.displayStatusTag),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: isDark ? const Color(0xFF1E2D42) : const Color(0xFFE2E8F0),
                  child: Text(
                    app.patientName.isNotEmpty ? app.patientName[0].toUpperCase() : 'P',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.patientName,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      // Badge de Motivo Clínico (Figma O-018: Categoría A)
                      _buildClinicalTagBadge(app.displayClinicalTag, isDark),
                      const SizedBox(height: 6),
                      Text(
                        'Tipo: ${app.appointmentType} ${app.reason != null ? "• ${app.reason}" : ""}',
                        style: TextStyle(fontSize: 13, color: textMuted),
                      ),
                      if (app.cancellationReason != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Motivo cancelación: ${app.cancellationReason}',
                            style: const TextStyle(fontSize: 12, color: Colors.redAccent, fontStyle: FontStyle.italic),
                          ),
                        ),
                    ],
                  ),
                ),
                // Botón "Ver" para abrir el modal de detalles
                TextButton(
                  key: Key('o018_btn_ver_${app.id}'),
                  style: TextButton.styleFrom(
                    foregroundColor: primaryColor,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: () => _openDetailModal(app),
                  child: const Text('Ver', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Badge de Motivo Clínico (Categoría A de O-018)
  Widget _buildClinicalTagBadge(String clinicalTag, bool isDark) {
    final tag = clinicalTag.toUpperCase().trim();
    Color bg;
    Color text;

    if (tag.contains('PRIMERA CONSULTA')) {
      // Amarillo / ámbar suave
      bg = isDark ? const Color(0xFF78350F).withValues(alpha: 0.35) : const Color(0xFFFEF3C7);
      text = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
    } else if (tag.contains('REVISIÓN X-RAY') || tag.contains('REVISION X-RAY') || tag.contains('X-RAY') || tag.contains('RADIO')) {
      // Celeste
      bg = isDark ? const Color(0xFF075985).withValues(alpha: 0.35) : const Color(0xFFE0F2FE);
      text = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    } else if (tag.contains('DIAGNÓSTICO') || tag.contains('DIAGNOSTICO')) {
      // Azul
      bg = isDark ? const Color(0xFF1E3A8A).withValues(alpha: 0.35) : const Color(0xFFDBEAFE);
      text = isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
    } else if (tag.contains('ENDODONCIA')) {
      // Rojo suave
      bg = isDark ? const Color(0xFF7F1D1D).withValues(alpha: 0.35) : const Color(0xFFFEE2E2);
      text = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    } else if (tag.contains('LIMPIEZA') || tag.contains('PROFILAXIS')) {
      // Verde suave
      bg = isDark ? const Color(0xFF14532D).withValues(alpha: 0.35) : const Color(0xFFDCFCE7);
      text = isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);
    } else if (tag.contains('PROCEDIMIENTOS')) {
      // Violeta o color neutro coherente
      bg = isDark ? const Color(0xFF581C87).withValues(alpha: 0.35) : const Color(0xFFF3E8FF);
      text = isDark ? const Color(0xFFC084FC) : const Color(0xFF7E22CE);
    } else if (tag.contains('RESINA')) {
      // Teal / esmeralda
      bg = isDark ? const Color(0xFF134E4A).withValues(alpha: 0.35) : const Color(0xFFCCFBF1);
      text = isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E);
    } else if (tag.contains('EXTRACCI')) {
      // Ámbar rojizo / naranja
      bg = isDark ? const Color(0xFF7C2D12).withValues(alpha: 0.35) : const Color(0xFFFFEDD5);
      text = isDark ? const Color(0xFFFB923C) : const Color(0xFFC2410C);
    } else {
      // Neutro suave
      bg = isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9);
      text = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    }

    return Container(
      key: Key('o018_clinical_badge_${tag.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        clinicalTag,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: text,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  /// Badge de Estado de la Cita (Categoría B de O-018: PROGRAMADA en amarillo/ámbar, CONFIRMADA en verde, CANCELADA en rojo)
  Widget _buildStatusBadge(String status) {
    Color statusBg;
    Color statusText;
    final st = status.toUpperCase().trim();
    String displayText;

    switch (st) {
      case 'CONFIRMADA':
      case 'CONFIRMED':
        displayText = 'CONFIRMADA';
        statusBg = const Color(0xFFDCFCE7);
        statusText = const Color(0xFF15803D);
        break;
      case 'CANCELADA':
      case 'CANCELLED':
        displayText = 'CANCELADA';
        statusBg = const Color(0xFFFEE2E2);
        statusText = const Color(0xFFDC2626);
        break;
      case 'ATENDIDA':
      case 'COMPLETED':
        displayText = 'ATENDIDA';
        statusBg = const Color(0xFFF1F5F9);
        statusText = const Color(0xFF475569);
        break;
      case 'PROGRAMADA':
      case 'SCHEDULED':
      default:
        displayText = 'PROGRAMADA';
        // Amarillo / ámbar según requerimiento Figma O-018
        statusBg = const Color(0xFFFEF3C7);
        statusText = const Color(0xFFD97706);
        break;
    }

    return Container(
      key: Key('o018_status_badge_${displayText.toLowerCase()}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: statusBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        displayText,
        style: TextStyle(
          color: statusText,
          fontWeight: FontWeight.bold,
          fontSize: 11,
        ),
      ),
    );
  }
}

/// Indicador visual horizontal de hora actual en la Agenda (Figma O-018)
/// Muestra cápsula con la hora HH:mm en el margen izquierdo y una línea azul horizontal extendida.
class CurrentTimeIndicatorLine extends StatelessWidget {
  final String timeText;
  final bool isOngoing;

  const CurrentTimeIndicatorLine({
    super.key,
    required this.timeText,
    this.isOngoing = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final blueColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);

    return Padding(
      padding: EdgeInsets.symmetric(vertical: isOngoing ? 4 : 8),
      child: Row(
        key: const Key('o018_current_time_indicator_line'),
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: blueColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: blueColor.withValues(alpha: 0.4), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: blueColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  timeText,
                  style: TextStyle(
                    color: blueColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 2,
              decoration: BoxDecoration(
                color: blueColor,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
