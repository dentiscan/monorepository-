import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/errors/app_error_handler.dart';
import '../../../core/guards/membership_guard.dart';
import '../data/appointment_repository.dart';
import 'o021_schedule_calendar_screen.dart';
import 'o077_schedule_conflict_screen.dart';
import 'o116_appointment_success_screen.dart';
import 'widgets/patient_search_bottom_sheet.dart';

/// O-020: Agendar Nueva Cita (Figma EXPORTACIONES 1984:50675)
/// Formulario inteligente para registrar o reprogramar citas en la clínica.
/// - Nombre del paciente con búsqueda directa.
/// - Motivo de la cita con autocompletado y catálogo dinámico persistido.
/// - Duración clínica en lista desplegable (15 a 360 min).
/// - Carrusel horizontal de fechas con límite inferior en la fecha de hoy.
/// - Botón Mes · Año sincronizado con el calendario completo O-021.
/// - Horarios disponibles calculados en tiempo real (máximo 24 intervalos).
/// - Notas clínicas opcionales.
class O020ScheduleAppointmentScreen extends StatefulWidget {
  final String? initialPatientId;
  final String? initialPatientName;
  final DateTime? initialDate;
  final String? initialReason;
  final String? initialNotes;
  final String? initialAppointmentType;
  final int? initialDurationMinutes;
  final String? initialStartTime;
  final String? initialEndTime;
  final bool isRescheduling;
  final String? existingAppointmentId;
  final AppointmentRepository? repository;

  const O020ScheduleAppointmentScreen({
    super.key,
    this.initialPatientId,
    this.initialPatientName,
    this.initialDate,
    this.initialReason,
    this.initialNotes,
    this.initialAppointmentType,
    this.initialDurationMinutes,
    this.initialStartTime,
    this.initialEndTime,
    this.isRescheduling = false,
    this.existingAppointmentId,
    this.repository,
  });

  @override
  State<O020ScheduleAppointmentScreen> createState() => _O020ScheduleAppointmentScreenState();
}

class _O020ScheduleAppointmentScreenState extends State<O020ScheduleAppointmentScreen> {
  late final AppointmentRepository _repository;

  String? _patientId;
  String? _patientName;

  // Motivo de consulta y autocompletado
  final TextEditingController _reasonCtrl = TextEditingController();
  final FocusNode _reasonFocusNode = FocusNode();
  List<String> _allReasons = [];
  List<String> _filteredReasons = [];
  bool _showSuggestions = false;

  // Duración clínica en minutos
  int _durationMinutes = 30;
  List<int> _durationOptions = [
    15, 20, 30, 45, 60, 75, 90, 120, 150, 180, 240, 300, 360
  ];

  // Fecha y carrusel
  late DateTime _selectedDate;
  late final DateTime _today;
  final ScrollController _dateScrollCtrl = ScrollController();
  ClinicDetailModel? _clinic;

  // Horarios disponibles
  List<Map<String, dynamic>> _availableSlots = [];
  bool _isLoadingSlots = false;
  String? _selectedSlotStartTime;
  String? _selectedSlotEndTime;

  // Notas clínicas
  final TextEditingController _notesCtrl = TextEditingController();

  // Estados de interfaz
  bool _isSubmitting = false;
  String? _generalError;
  String? _pastAppointmentNotice;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppointmentRepository();

    final now = DateTime.now();
    _today = DateTime(now.year, now.month, now.day);

    bool initialIsInPast = false;
    if (widget.initialDate != null) {
      final initialD = DateTime(widget.initialDate!.year, widget.initialDate!.month, widget.initialDate!.day);
      if (initialD.isBefore(_today)) {
        initialIsInPast = true;
        _selectedDate = _today;
      } else {
        _selectedDate = initialD;
      }
    } else {
      _selectedDate = _today;
    }

    _patientId = widget.initialPatientId;
    _patientName = widget.initialPatientName;

    if (widget.initialDurationMinutes != null && widget.initialDurationMinutes! > 0) {
      _durationMinutes = widget.initialDurationMinutes!;
      if (!_durationOptions.contains(_durationMinutes)) {
        _durationOptions = [..._durationOptions, _durationMinutes]..sort();
      }
    }

    if (widget.initialReason != null && widget.initialReason!.isNotEmpty) {
      _reasonCtrl.text = widget.initialReason!;
    }

    if (widget.initialNotes != null && widget.initialNotes!.isNotEmpty) {
      _notesCtrl.text = widget.initialNotes!;
    }

    if (!initialIsInPast && widget.initialStartTime != null) {
      if (_selectedDate.isAtSameMomentAs(_today)) {
        final parts = widget.initialStartTime!.split(':');
        final slotMins = int.parse(parts[0]) * 60 + int.parse(parts[1]);
        final nowMins = now.hour * 60 + now.minute;
        if (slotMins > nowMins) {
          _selectedSlotStartTime = widget.initialStartTime;
          _selectedSlotEndTime = widget.initialEndTime;
        } else {
          _selectedSlotStartTime = null;
          _selectedSlotEndTime = null;
          if (widget.isRescheduling) {
            _pastAppointmentNotice = 'El horario original de hoy (${widget.initialStartTime}) ya transcurrió. Por favor elija un horario futuro disponible.';
          }
        }
      } else {
        _selectedSlotStartTime = widget.initialStartTime;
        _selectedSlotEndTime = widget.initialEndTime;
      }
    } else if (initialIsInPast && widget.isRescheduling) {
      _pastAppointmentNotice = 'La cita original tenía fecha pasada (${DateFormat('dd/MM/yyyy').format(widget.initialDate!)}). Por favor seleccione un nuevo día y horario disponible.';
    }

    _reasonCtrl.addListener(_onReasonChanged);
    _reasonFocusNode.addListener(() {
      if (!_reasonFocusNode.hasFocus) {
        setState(() => _showSuggestions = false);
      }
    });

    _initializeData();
  }

  @override
  void dispose() {
    _reasonCtrl.removeListener(_onReasonChanged);
    _reasonCtrl.dispose();
    _reasonFocusNode.dispose();
    _notesCtrl.dispose();
    _dateScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _initializeData() async {
    // 1. Cargar motivos
    try {
      final reasons = await _repository.getAppointmentReasons();
      if (mounted) {
        setState(() {
          _allReasons = reasons;
          _filteredReasons = reasons;
        });
      }
    } catch (_) {}

    // 2. Cargar datos de la clínica para horarios reales
    await _loadClinicData();

    // 3. Cargar slots para la fecha inicial
    await _loadAvailableSlots();
  }

  Future<void> _loadClinicData() async {
    try {
      final clinic = await _repository.getMyClinic();
      if (mounted) {
        setState(() => _clinic = clinic);
      }
    } catch (_) {}
  }

  void _onReasonChanged() {
    final text = _reasonCtrl.text.trim();
    if (text.isEmpty) {
      setState(() {
        _filteredReasons = _allReasons.take(8).toList();
        _showSuggestions = false;
      });
      return;
    }

    final queryNorm = _normalizeText(text);
    final exact = _allReasons.where((r) => _normalizeText(r) == queryNorm).toList();
    final prefix = _allReasons.where((r) => _normalizeText(r).startsWith(queryNorm) && !exact.contains(r)).toList();
    final contain = _allReasons.where((r) => _normalizeText(r).contains(queryNorm) && !exact.contains(r) && !prefix.contains(r)).toList();

    setState(() {
      _filteredReasons = [...exact, ...prefix, ...contain].take(8).toList();
      _showSuggestions = _filteredReasons.isNotEmpty;
    });
  }

  String _normalizeText(String text) {
    var s = text.trim().toLowerCase();
    s = s
        .replaceAll(RegExp(r'[áàäâ]'), 'a')
        .replaceAll(RegExp(r'[éèëê]'), 'e')
        .replaceAll(RegExp(r'[íìïî]'), 'i')
        .replaceAll(RegExp(r'[óòöô]'), 'o')
        .replaceAll(RegExp(r'[úùüû]'), 'u')
        .replaceAll(RegExp(r'[ñ]'), 'n');
    return s.replaceAll(RegExp(r'\s+'), ' ');
  }

  void _selectReason(String reason) {
    _reasonCtrl.text = reason;
    setState(() {
      _showSuggestions = false;
    });
    _reasonFocusNode.unfocus();
  }

  Future<void> _loadAvailableSlots() async {
    setState(() {
      _isLoadingSlots = true;
      _generalError = null;
    });

    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);

    try {
      final slots = await _repository.getAvailableSlots(
        appointmentDate: dateStr,
        durationMinutes: _durationMinutes,
        excludeAppointmentId: widget.existingAppointmentId,
        clinic: _clinic,
      );

      if (mounted) {
        setState(() {
          _availableSlots = slots;
          _isLoadingSlots = false;

          // Si el horario seleccionado previamente ya no está disponible con la nueva duración/fecha, sincronizar hora fin si existe
          if (_selectedSlotStartTime != null) {
            final matching = _availableSlots.where((s) => s['start_time'] == _selectedSlotStartTime).toList();
            if (matching.isNotEmpty) {
              _selectedSlotEndTime = matching.first['end_time'];
            }
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingSlots = false;
          _availableSlots = [];
        });
      }
    }
  }

  bool _isClinicClosedOnDate(DateTime date) {
    if (_clinic == null) return false;
    final dateStr = DateFormat('yyyy-MM-dd').format(date);

    for (final spec in _clinic!.specialSchedules) {
      if (spec.specificDate == dateStr) {
        return spec.isClosed;
      }
    }

    final dow = date.weekday;
    final dayScheds = _clinic!.schedules.where((s) => s.dayOfWeek == dow && !s.isClosed).toList();
    if (dayScheds.isEmpty) {
      if (_clinic!.schedules.isNotEmpty) return true;
      if (dow == 7) return true; // Domingo cerrado por defecto
    }
    return false;
  }

  ClinicSpecialScheduleItem? _getSpecialScheduleForDate(DateTime date) {
    if (_clinic == null) return null;
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    for (final spec in _clinic!.specialSchedules) {
      if (spec.specificDate == dateStr) {
        return spec;
      }
    }
    return null;
  }

  String _getClinicClosedReason(DateTime date) {
    final spec = _getSpecialScheduleForDate(date);
    if (spec != null && spec.isClosed) {
      return (spec.reason != null && spec.reason!.isNotEmpty)
          ? spec.reason!
          : 'Feriado / Excepción programada';
    }
    final dow = date.weekday;
    if (dow == 7) {
      return 'Día no laborable (Domingo cerrado)';
    }
    return 'Día fuera del horario regular de la clínica';
  }

  Widget? _buildSpecialScheduleBanner() {
    final spec = _getSpecialScheduleForDate(_selectedDate);
    if (spec == null || spec.isClosed) return null;

    final op = spec.openingTime != null && spec.openingTime!.length >= 5
        ? spec.openingTime!.substring(0, 5)
        : '08:00';
    final cl = spec.closingTime != null && spec.closingTime!.length >= 5
        ? spec.closingTime!.substring(0, 5)
        : '13:00';
    final reason = (spec.reason != null && spec.reason!.isNotEmpty)
        ? spec.reason!
        : 'Horario especial programado';

    return Container(
      key: const Key('o020_special_schedule_banner'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDFA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF99F6E4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.alarm_on_rounded, size: 20, color: Color(0xFF0D9488)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$reason: Horario de atención especial de $op a $cl',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F766E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onDateSelected(DateTime date) {
    if (date.isBefore(_today)) return;
    setState(() {
      _selectedDate = DateTime(date.year, date.month, date.day);
      _selectedSlotStartTime = null;
      _selectedSlotEndTime = null;
    });
    _loadAvailableSlots();
  }

  void _shiftDate(int days) {
    final target = _selectedDate.add(Duration(days: days));
    if (target.isBefore(_today)) return;
    _onDateSelected(target);

    // Ajustar scroll del carrusel suavemente
    final diffDays = target.difference(_today).inDays;
    if (diffDays >= 0 && _dateScrollCtrl.hasClients) {
      _dateScrollCtrl.animateTo(
        diffDays * 72.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _openPatientSearch() async {
    final patient = await PatientSearchBottomSheet.show(context);
    if (patient != null && mounted) {
      setState(() {
        _patientId = patient['id']?.toString();
        _patientName = patient['name']?.toString();
        _generalError = null;
      });
    }
  }

  Future<void> _openScheduleCalendar() async {
    final result = await Navigator.of(context).push<SlotSelectionResult>(
      MaterialPageRoute(
        builder: (_) => O021ScheduleCalendarScreen(
          initialDate: _selectedDate,
          initialStartTime: _selectedSlotStartTime,
          initialEndTime: _selectedSlotEndTime,
          durationMinutes: _durationMinutes,
          isRescheduling: widget.isRescheduling,
          existingAppointmentId: widget.existingAppointmentId,
          repository: _repository,
        ),
      ),
    );

    if (result != null && mounted) {
      setState(() {
        _selectedDate = result.date;
        _selectedSlotStartTime = result.startTime;
        _selectedSlotEndTime = result.endTime;
        _generalError = null;
        _pastAppointmentNotice = null;
      });
      await _loadClinicData();
      _loadAvailableSlots();
    }
  }

  String _getSlotsCounterText(int totalSlots, int visibleSlotsCount) {
    if (totalSlots == 0) {
      return '0 horarios mostrados de 0 disponibles';
    } else if (totalSlots == 1 && visibleSlotsCount == 1) {
      return '1 horario mostrado de 1 disponible';
    } else {
      return '$visibleSlotsCount horarios mostrados de $totalSlots disponibles';
    }
  }

  String _inferAppointmentType(String reason) {
    final r = reason.toLowerCase();
    if (r.contains('control') || r.contains('seguimiento')) return 'CONTROL';
    if (r.contains('urgenc') || r.contains('dolor agudo') || r.contains('trauma') || r.contains('absceso') || r.contains('fractura')) return 'URGENCIA';
    if (r.contains('curac') || r.contains('resina') || r.contains('endodoncia') || r.contains('cirug') || r.contains('extracc') || r.contains('implante') || r.contains('ortodoncia') || r.contains('blanqueamiento') || r.contains('profilaxis') || r.contains('limpieza') || r.contains('tratamiento') || r.contains('obturacion')) return 'TRATAMIENTO';
    if (r.contains('diagnostico') || r.contains('radiograf') || r.contains('panoramica') || r.contains('caries')) return 'DIAGNOSTICO';
    return 'EVALUACION';
  }

  Future<void> _submitAppointment() async {
    if (_patientId == null || _patientName == null || _patientId!.isEmpty) {
      setState(() => _generalError = 'Por favor seleccione un paciente del consultorio');
      return;
    }

    if (_selectedSlotStartTime == null || _selectedSlotEndTime == null) {
      setState(() => _generalError = 'Por favor seleccione un horario disponible de la lista');
      return;
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_selectedDate.isBefore(today)) {
      setState(() => _generalError = 'Por favor seleccione una fecha futura para la cita');
      return;
    }

    if (_selectedDate.isAtSameMomentAs(today)) {
      final parts = _selectedSlotStartTime!.split(':');
      final slotMins = int.parse(parts[0]) * 60 + int.parse(parts[1]);
      final nowMins = now.hour * 60 + now.minute;
      if (slotMins <= nowMins) {
        setState(() => _generalError = 'El horario seleccionado ya transcurrió el día de hoy. Por favor seleccione un horario disponible futuro.');
        return;
      }
    }

    if (_isClinicClosedOnDate(_selectedDate)) {
      final reason = _getClinicClosedReason(_selectedDate);
      setState(() => _generalError = 'No se puede agendar citas en una fecha cerrada ($reason)');
      return;
    }

    final reasonText = _reasonCtrl.text.trim();
    if (reasonText.isEmpty) {
      setState(() => _generalError = 'Por favor ingrese el motivo de la cita');
      return;
    }

    if (!MembershipGuard.canPerform(
      context,
      operationName: widget.isRescheduling ? 'Reprogramar cita' : 'Agendar nueva cita',
    )) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _generalError = null;
    });

    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final inferredType = _inferAppointmentType(reasonText);

    try {
      if (widget.isRescheduling && widget.existingAppointmentId != null) {
        final updatedApp = await _repository.rescheduleAppointment(
          appointmentId: widget.existingAppointmentId!,
          appointmentDate: dateStr,
          startTime: _selectedSlotStartTime!,
          endTime: _selectedSlotEndTime!,
          notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        );

        if (mounted) {
          setState(() => _isSubmitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Cita reprogramada exitosamente'),
              backgroundColor: Color(0xFF10B981),
            ),
          );
          Navigator.of(context).pop(updatedApp);
        }
        return;
      }

      final newApp = await _repository.createAppointment(
        patientId: _patientId!,
        patientName: _patientName!,
        appointmentDate: dateStr,
        startTime: _selectedSlotStartTime!,
        endTime: _selectedSlotEndTime!,
        appointmentType: inferredType,
        reason: reasonText,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );

      if (mounted) {
        setState(() => _isSubmitting = false);
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => O116AppointmentSuccessScreen(
              appointment: newApp,
              repository: _repository,
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);

      if (AppErrorHandler.isMembershipExpired(e)) {
        AppErrorHandler.handleError(
          context,
          e,
          operationName: widget.isRescheduling ? 'Reprogramar cita' : 'Agendar cita',
        );
        return;
      }

      final errorMsg = e.toString();
      final isConflict = errorMsg.contains('Conflicto') ||
          errorMsg.contains('409') ||
          errorMsg.contains('ocupado') ||
          errorMsg.contains('solapamiento');

      if (isConflict) {
        final newSlot = await Navigator.of(context).push<SlotSelectionResult>(
          MaterialPageRoute(
            builder: (_) => O077ScheduleConflictScreen(
              patientId: _patientId!,
              patientName: _patientName!,
              requestedDate: _selectedDate,
              requestedStartTime: _selectedSlotStartTime!,
              requestedEndTime: _selectedSlotEndTime!,
              appointmentType: inferredType,
              reason: reasonText,
              conflictMessage: errorMsg,
            ),
          ),
        );

        if (newSlot != null && mounted) {
          setState(() {
            _selectedDate = newSlot.date;
            _selectedSlotStartTime = newSlot.startTime;
            _selectedSlotEndTime = newSlot.endTime;
          });
          _loadAvailableSlots();
          _submitAppointment();
        }
      } else {
        setState(() {
          _generalError = AppErrorHandler.getUserFriendlyMessage(
            e,
            fallback: 'Error al agendar la cita. Verifique los datos.',
          );
        });
      }
    }
  }

  String _formatDurationLabel(int minutes) {
    if (minutes == 60) return '60 minutos (1 hora)';
    if (minutes == 90) return '90 minutos (1h 30m)';
    if (minutes == 120) return '120 minutos (2 horas)';
    if (minutes == 150) return '150 minutos (2h 30m)';
    if (minutes == 180) return '180 minutos (3 horas)';
    if (minutes == 240) return '240 minutos (4 horas)';
    if (minutes == 300) return '300 minutos (5 horas)';
    if (minutes == 360) return '360 minutos (6 horas)';
    return '$minutes minutos';
  }

  String _getMonthYearHeader(DateTime date) {
    const monthNames = [
      'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
      'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
    ];
    return '${monthNames[date.month - 1]} ${date.year}';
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

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        title: Text(
          widget.isRescheduling ? 'Reprogramar Cita' : 'Agendar Nueva Cita',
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Error general
              if (_generalError != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline_rounded, color: Color(0xFFDC2626), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _generalError!,
                          style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),

              // Aviso de cita pasada o reprogramación
              if (_pastAppointmentNotice != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF93C5FD)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, color: Color(0xFF2563EB), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _pastAppointmentNotice!,
                          style: const TextStyle(color: Color(0xFF1E40AF), fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),

              // ==========================================
              // 1. NOMBRE DEL PACIENTE
              // ==========================================
              Text(
                'Nombre del Paciente',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textDark),
              ),
              const SizedBox(height: 8),
              InkWell(
                key: const Key('o020_patient_selector_card'),
                borderRadius: BorderRadius.circular(14),
                onTap: widget.isRescheduling ? null : _openPatientSearch,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _patientName != null ? primaryColor.withValues(alpha: 0.5) : borderColor,
                      width: _patientName != null ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: _patientName != null
                            ? primaryColor.withValues(alpha: 0.15)
                            : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                        child: Icon(
                          _patientName != null ? Icons.person : Icons.person_search_outlined,
                          color: _patientName != null ? primaryColor : textMuted,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _patientName != null
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _patientName!,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'ID: $_patientId',
                                    style: TextStyle(fontSize: 12, color: textMuted),
                                  ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Seleccionar Paciente',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Buscar por nombre o DNI en la clínica',
                                    style: TextStyle(fontSize: 12, color: textMuted),
                                  ),
                                ],
                              ),
                      ),
                      if (!widget.isRescheduling)
                        TextButton(
                          onPressed: _openPatientSearch,
                          child: Text(
                            _patientName != null ? 'Cambiar' : 'Buscar',
                            style: TextStyle(
                              color: primaryColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_outline, size: 13, color: textMuted),
                              const SizedBox(width: 4),
                              Text(
                                'Fijo',
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ==========================================
              // 2. MOTIVO DE LA CITA (CON AUTOCOMPLETADO)
              // ==========================================
              Text(
                'Motivo de la Cita',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textDark),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('o020_reason_input'),
                controller: _reasonCtrl,
                focusNode: _reasonFocusNode,
                style: TextStyle(color: textDark, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Escribe o busca el motivo de consulta...',
                  hintStyle: TextStyle(color: textMuted, fontSize: 13),
                  filled: true,
                  fillColor: cardBg,
                  prefixIcon: Icon(Icons.search_rounded, color: primaryColor, size: 20),
                  suffixIcon: _reasonCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: Icon(Icons.close_rounded, size: 18, color: textMuted),
                          onPressed: () {
                            _reasonCtrl.clear();
                            setState(() => _showSuggestions = false);
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: primaryColor, width: 1.5),
                  ),
                ),
              ),

              // Lista de sugerencias de autocompletado en tiempo real
              if (_showSuggestions && _filteredReasons.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: _filteredReasons.map((sug) {
                      return InkWell(
                        onTap: () => _selectReason(sug),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: sug == _filteredReasons.last ? Colors.transparent : borderColor.withValues(alpha: 0.5),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.history_rounded, size: 16, color: primaryColor),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  sug,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: textDark,
                                  ),
                                ),
                              ),
                              Icon(Icons.north_west_rounded, size: 14, color: textMuted),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              const SizedBox(height: 20),

              // ==========================================
              // 3. DURACIÓN DE LA CITA CLÍNICA (DESPLEGABLE)
              // ==========================================
              Text(
                'Duración de la Cita Clínica',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textDark),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    key: const Key('o020_duration_dropdown'),
                    value: _durationMinutes,
                    isExpanded: true,
                    icon: Icon(Icons.keyboard_arrow_down_rounded, color: primaryColor),
                    dropdownColor: cardBg,
                    items: _durationOptions.map((mins) {
                      return DropdownMenuItem<int>(
                        value: mins,
                        child: Row(
                          children: [
                            Icon(Icons.timer_outlined, size: 18, color: primaryColor),
                            const SizedBox(width: 10),
                            Text(
                              _formatDurationLabel(mins),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: textDark,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (newVal) {
                      if (newVal != null && newVal != _durationMinutes) {
                        setState(() {
                          _durationMinutes = newVal;
                          _selectedSlotStartTime = null;
                          _selectedSlotEndTime = null;
                        });
                        _loadAvailableSlots();
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ==========================================
              // 4. FECHA (CARRUSEL + MES/AÑO O-021)
              // ==========================================
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Fecha',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textDark),
                  ),
                  InkWell(
                    key: const Key('o020_open_calendar_month_btn'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: _openScheduleCalendar,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: primaryColor.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.calendar_month_rounded, size: 16, color: primaryColor),
                          const SizedBox(width: 6),
                          Text(
                            _getMonthYearHeader(_selectedDate),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Carrusel de Días con Flechas
              Row(
                children: [
                  // Flecha Anterior (deshabilitada si está en hoy)
                  IconButton(
                    key: const Key('o020_prev_day_btn'),
                    icon: Icon(
                      Icons.chevron_left_rounded,
                      color: _selectedDate.isAfter(_today) ? textDark : textMuted.withValues(alpha: 0.3),
                    ),
                    onPressed: _selectedDate.isAfter(_today) ? () => _shiftDate(-1) : null,
                  ),

                  // Carrusel horizontal
                  Expanded(
                    child: SizedBox(
                      height: 76,
                      child: ListView.builder(
                        controller: _dateScrollCtrl,
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        itemCount: 60, // 60 días hacia adelante desde hoy
                        itemBuilder: (context, index) {
                          final day = _today.add(Duration(days: index));
                          final isSelected = day.year == _selectedDate.year &&
                              day.month == _selectedDate.month &&
                              day.day == _selectedDate.day;

                          final isClosed = _isClinicClosedOnDate(day);
                          const weekNames = ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'];
                          final dayName = weekNames[day.weekday - 1];

                          return GestureDetector(
                            key: Key('o020_day_chip_${DateFormat('yyyy-MM-dd').format(day)}'),
                            onTap: () => _onDateSelected(day),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              width: 58,
                              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? primaryColor
                                    : (isClosed
                                        ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9))
                                        : cardBg),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? primaryColor
                                      : (isClosed
                                          ? borderColor.withValues(alpha: 0.4)
                                          : borderColor),
                                  width: isSelected ? 2 : 1,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: primaryColor.withValues(alpha: 0.3),
                                          blurRadius: 6,
                                          offset: const Offset(0, 3),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    dayName,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected
                                          ? Colors.white
                                          : (isClosed ? textMuted.withValues(alpha: 0.6) : textMuted),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${day.day}',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected
                                          ? Colors.white
                                          : (isClosed ? textMuted.withValues(alpha: 0.6) : textDark),
                                    ),
                                  ),
                                  if (isClosed)
                                    Text(
                                      'Cerrado',
                                      style: TextStyle(
                                        fontSize: 8,
                                        fontWeight: FontWeight.w600,
                                        color: isSelected ? Colors.white70 : const Color(0xFFDC2626),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                  // Flecha Siguiente
                  IconButton(
                    key: const Key('o020_next_day_btn'),
                    icon: Icon(Icons.chevron_right_rounded, color: textDark),
                    onPressed: () => _shiftDate(1),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ==========================================
              // 5. HORARIOS DISPONIBLES (MÁXIMO 8 EN O-020)
              // ==========================================
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Horarios Disponibles',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textDark),
                  ),
                  if (!_isLoadingSlots)
                    Text(
                      _getSlotsCounterText(_availableSlots.length, _availableSlots.take(8).length),
                      key: const Key('o020_slots_counter_text'),
                      style: TextStyle(fontSize: 12, color: textMuted),
                    ),
                ],
              ),
              const SizedBox(height: 10),

              if (_buildSpecialScheduleBanner() != null) ...[
                _buildSpecialScheduleBanner()!,
              ],

              if (_isLoadingSlots)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Center(child: CircularProgressIndicator(color: primaryColor)),
                )
              else if (_isClinicClosedOnDate(_selectedDate))
                Builder(
                  builder: (context) {
                    final spec = _getSpecialScheduleForDate(_selectedDate);
                    final isSpecial = spec != null && spec.isClosed;
                    final title = isSpecial
                        ? 'Clínica cerrada por feriado o excepción'
                        : 'Clínica Cerrada';
                    final description = isSpecial && (spec.reason?.isNotEmpty ?? false)
                        ? 'Motivo: ${spec.reason}. La clínica no atenderá citas en esta fecha.'
                        : 'La clínica no atiende en la fecha seleccionada según sus horarios configurados.';

                    return Container(
                      key: const Key('o020_closed_clinic_card'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.event_busy_rounded, color: Color(0xFFDC2626), size: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: Color(0xFF991B1B),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  description,
                                  style: TextStyle(fontSize: 12, color: Colors.red.shade900),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                )
              else if (_availableSlots.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.schedule_rounded, size: 36, color: textMuted),
                      const SizedBox(height: 10),
                      Text(
                        'No hay horarios disponibles para la fecha y duración seleccionadas.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: textMuted, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          OutlinedButton(
                            onPressed: () => _shiftDate(1),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: primaryColor,
                              side: BorderSide(color: primaryColor),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('Ver siguiente día'),
                          ),
                          const SizedBox(width: 10),
                          ElevatedButton(
                            onPressed: _openScheduleCalendar,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                            child: const Text('Ver Calendario'),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else ...[
                // Tarjeta destacada si el horario seleccionado proviene de O-021 y está fuera de los 8 visibles
                if (_selectedSlotStartTime != null &&
                    !_availableSlots.take(8).any((s) => s['start_time'] == _selectedSlotStartTime)) ...[
                  Container(
                    key: const Key('o020_external_selected_slot_card'),
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: primaryColor, width: 2),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: primaryColor,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.check, color: Colors.white, size: 16),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Horario seleccionado desde el calendario completo',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: primaryColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$_selectedSlotStartTime – $_selectedSlotEndTime ($_durationMinutes min)',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: textDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          key: const Key('o020_change_external_slot_btn'),
                          onPressed: _openScheduleCalendar,
                          child: const Text('Cambiar'),
                        ),
                      ],
                    ),
                  ),
                ],

                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _availableSlots.take(8).map((slot) {
                    final startStr = slot['start_time'] as String;
                    final endStr = slot['end_time'] as String;
                    final isSelected = _selectedSlotStartTime == startStr;

                    return InkWell(
                      key: Key('slot_option_$startStr'),
                      onTap: () {
                        setState(() {
                          _selectedSlotStartTime = startStr;
                          _selectedSlotEndTime = endStr;
                          _generalError = null;
                        });
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: (MediaQuery.of(context).size.width - 60) / 2,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected ? primaryColor.withValues(alpha: 0.12) : cardBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isSelected ? primaryColor : borderColor,
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              isSelected ? Icons.check_circle_rounded : Icons.access_time_rounded,
                              size: 16,
                              color: isSelected ? primaryColor : textMuted,
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$startStr – $endStr',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                    color: isSelected ? primaryColor : textDark,
                                  ),
                                ),
                                Text(
                                  '${slot['duration_minutes']} min',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isSelected ? primaryColor : textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 24),

              // ==========================================
              // 6. NOTAS CLÍNICAS (OPCIONAL)
              // ==========================================
              Text(
                'Notas Clínicas (Opcional)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textDark),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('o020_notes_input'),
                controller: _notesCtrl,
                maxLines: 3,
                style: TextStyle(color: textDark, fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Añadir observaciones sobre el procedimiento, antecedentes o requerimientos especiales...',
                  hintStyle: TextStyle(color: textMuted, fontSize: 12),
                  filled: true,
                  fillColor: cardBg,
                  contentPadding: const EdgeInsets.all(14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: primaryColor, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 28),

              // ==========================================
              // 7. BOTÓN CONFIRMAR CITA
              // ==========================================
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  key: const Key('o020_submit_appointment_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    elevation: 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _isSubmitting ? null : _submitAppointment,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        )
                      : Text(
                          widget.isRescheduling ? 'Guardar Reprogramación' : 'Confirmar Cita',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}
