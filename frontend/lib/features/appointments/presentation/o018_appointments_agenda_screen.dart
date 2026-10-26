import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../data/appointment_repository.dart';
import 'widgets/o061_agenda_filters_modal.dart';

class O018AppointmentsAgendaScreen extends StatefulWidget {
  final AppointmentRepository? repository;

  const O018AppointmentsAgendaScreen({
    super.key,
    this.repository,
  });

  @override
  State<O018AppointmentsAgendaScreen> createState() => _O018AppointmentsAgendaScreenState();
}

class _O018AppointmentsAgendaScreenState extends State<O018AppointmentsAgendaScreen> {
  late final AppointmentRepository _repository;
  DateTime _selectedDate = DateTime(2026, 10, 28);
  AgendaFilters _filters = AgendaFilters();

  bool _isLoading = false;
  String? _errorMessage;
  List<AppointmentModel> _appointments = [];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppointmentRepository();
    _loadAgenda();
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
              primary: Color(0xFF0D9488),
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

  Future<void> _openCreateAppointmentModal() async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController(text: 'Carlos Benítez');
    final idCtrl = TextEditingController(text: 'pat-001');
    final reasonCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String appType = 'EVALUACION';
    TimeOfDay startTime = const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay endTime = const TimeOfDay(hour: 10, minute: 0);
    String? modalError;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.calendar_month_outlined, color: Color(0xFF0D9488)),
                  SizedBox(width: 10),
                  Text('Agendar Nueva Cita', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                ],
              ),
              content: SizedBox(
                width: 440,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (modalError != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFEF4444)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    modalError!,
                                    style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        TextFormField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nombre del Paciente',
                            prefixIcon: Icon(Icons.person_outline),
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: appType,
                          decoration: const InputDecoration(
                            labelText: 'Tipo de Cita',
                            prefixIcon: Icon(Icons.medical_services_outlined),
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'EVALUACION', child: Text('Evaluación Inicial')),
                            DropdownMenuItem(value: 'TRATAMIENTO', child: Text('Tratamiento Dental')),
                            DropdownMenuItem(value: 'CONTROL', child: Text('Control / Evolución')),
                            DropdownMenuItem(value: 'URGENCIA', child: Text('Urgencia Dental')),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => appType = v);
                          },
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.access_time),
                                label: Text('Inicio: ${startTime.format(context)}'),
                                onPressed: () async {
                                  final t = await showTimePicker(context: context, initialTime: startTime);
                                  if (t != null) setModalState(() => startTime = t);
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.access_time_filled),
                                label: Text('Fin: ${endTime.format(context)}'),
                                onPressed: () async {
                                  final t = await showTimePicker(context: context, initialTime: endTime);
                                  if (t != null) setModalState(() => endTime = t);
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: reasonCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Motivo de Consulta (Opcional)',
                            prefixIcon: Icon(Icons.description_outlined),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;
                    setModalState(() => modalError = null);

                    final startStr = '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
                    final endStr = '${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}';
                    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);

                    try {
                      await _repository.createAppointment(
                        patientId: idCtrl.text.trim().isEmpty ? 'pat-001' : idCtrl.text.trim(),
                        patientName: nameCtrl.text.trim(),
                        appointmentDate: dateStr,
                        startTime: startStr,
                        endTime: endStr,
                        appointmentType: appType,
                        reason: reasonCtrl.text.trim().isEmpty ? null : reasonCtrl.text.trim(),
                        notes: notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      _loadAgenda();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Cita programada exitosamente')),
                        );
                      }
                    } catch (e) {
                      setModalState(() {
                        modalError = e.toString().contains('Conflicto')
                            ? 'Conflicto de horario: Ya existe una cita activa en este intervalo. Seleccione otro horario.'
                            : 'Error al agendar: ${e.toString()}';
                      });
                    }
                  },
                  child: const Text('Confirmar Cita'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _rescheduleAppointment(AppointmentModel appointment) async {
    TimeOfDay newStart = const TimeOfDay(hour: 11, minute: 0);
    TimeOfDay newEnd = const TimeOfDay(hour: 12, minute: 0);
    DateTime newDate = _selectedDate;
    String? reschedError;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Text('Reprogramar: ${appointment.patientName}'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (reschedError != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        reschedError!,
                        style: const TextStyle(color: Color(0xFF991B1B), fontSize: 13),
                      ),
                    ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Fecha: ${DateFormat('dd/MM/yyyy').format(newDate)}'),
                    trailing: const Icon(Icons.edit_calendar),
                    onTap: () async {
                      final p = await showDatePicker(
                        context: context,
                        initialDate: newDate,
                        firstDate: DateTime(2025),
                        lastDate: DateTime(2030),
                      );
                      if (p != null) setModalState(() => newDate = p);
                    },
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          child: Text('Inicio: ${newStart.format(context)}'),
                          onPressed: () async {
                            final t = await showTimePicker(context: context, initialTime: newStart);
                            if (t != null) setModalState(() => newStart = t);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          child: Text('Fin: ${newEnd.format(context)}'),
                          onPressed: () async {
                            final t = await showTimePicker(context: context, initialTime: newEnd);
                            if (t != null) setModalState(() => newEnd = t);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final startStr = '${newStart.hour.toString().padLeft(2, '0')}:${newStart.minute.toString().padLeft(2, '0')}';
                    final endStr = '${newEnd.hour.toString().padLeft(2, '0')}:${newEnd.minute.toString().padLeft(2, '0')}';
                    final dateStr = DateFormat('yyyy-MM-dd').format(newDate);

                    try {
                      await _repository.rescheduleAppointment(
                        appointmentId: appointment.id,
                        appointmentDate: dateStr,
                        startTime: startStr,
                        endTime: endStr,
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      _loadAgenda();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Cita reprogramada exitosamente')),
                        );
                      }
                    } catch (e) {
                      setModalState(() {
                        reschedError = 'Conflicto: Horario ocupado por otra cita activa.';
                      });
                    }
                  },
                  child: const Text('Guardar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _cancelAppointment(AppointmentModel appointment) async {
    final reasonCtrl = TextEditingController(text: 'Paciente solicitó postergación');
    await showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Cancelar Cita: ${appointment.patientName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Al cancelar la cita, el horario quedará liberado inmediatamente en la agenda.'),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(
                  labelText: 'Motivo de Cancelación',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Volver'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                if (reasonCtrl.text.trim().isEmpty) return;
                await _repository.cancelAppointment(
                  appointmentId: appointment.id,
                  cancellationReason: reasonCtrl.text.trim(),
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
                _loadAgenda();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Cita cancelada y horario liberado')),
                  );
                }
              },
              child: const Text('Confirmar Cancelación'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF0D9488);
    const dayNames = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
    const monthNames = ['Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
    final dayName = dayNames[_selectedDate.weekday - 1];
    final monthName = monthNames[_selectedDate.month - 1];
    final dateDisplay = '$dayName ${_selectedDate.day}, $monthName ${_selectedDate.year}';

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Agenda Odontológica',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        actions: [
          IconButton(
            tooltip: 'Configuración de Clínica y Horarios',
            icon: const Icon(Icons.settings_outlined, color: primaryColor),
            onPressed: () => context.push('/settings/clinic'),
          ),
          Stack(
            alignment: Alignment.center,
            children: [
              IconButton(
                tooltip: 'Filtros Avanzados (HU0056)',
                icon: const Icon(Icons.filter_list_rounded),
                onPressed: _openFiltersModal,
              ),
              if (_filters.hasActiveFilters)
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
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
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _changeDate(-1),
                ),
                GestureDetector(
                  onTap: _pickDate,
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_rounded, size: 18, color: primaryColor),
                      const SizedBox(width: 8),
                      Text(
                        dateDisplay[0].toUpperCase() + dateDisplay.substring(1),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _changeDate(1),
                ),
              ],
            ),
          ),

          // 2. Chips Rápidos de Bloque Horario (HU0056 CA3)
          Container(
            color: Colors.white,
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
          const Divider(height: 1, color: Color(0xFFE2E8F0)),

          // 3. Lista de Citas del Día
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
                            const SizedBox(height: 12),
                            Text('Error: $_errorMessage'),
                            const SizedBox(height: 12),
                            ElevatedButton(onPressed: _loadAgenda, child: const Text('Reintentar')),
                          ],
                        ),
                      )
                    : _appointments.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.event_available_outlined, size: 64, color: Colors.grey.shade400),
                                const SizedBox(height: 16),
                                const Text(
                                  'No hay citas programadas para esta fecha y filtros',
                                  style: TextStyle(fontSize: 15, color: Color(0xFF64748B)),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryColor,
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Agendar Cita'),
                                  onPressed: _openCreateAppointmentModal,
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _appointments.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final app = _appointments[index];
                              return _buildAppointmentCard(app);
                            },
                          ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nueva Cita'),
        onPressed: _openCreateAppointmentModal,
      ),
    );
  }

  Widget _buildQuickTimeChip(String label, String? block) {
    final isSelected = _filters.timeBlock == block;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) {
        setState(() {
          _filters = _filters.copyWith(timeBlock: block, clearTimeBlock: block == null);
        });
        _loadAgenda();
      },
      selectedColor: const Color(0xFFCCFBF1),
      labelStyle: TextStyle(
        color: isSelected ? const Color(0xFF0F766E) : const Color(0xFF64748B),
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 12,
      ),
      backgroundColor: const Color(0xFFF1F5F9),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
  }

  Widget _buildAppointmentCard(AppointmentModel app) {
    Color statusBg;
    Color statusText;
    switch (app.status.toUpperCase()) {
      case 'CONFIRMADA':
        statusBg = const Color(0xFFDCFCE7);
        statusText = const Color(0xFF15803D);
        break;
      case 'ATENDIDA':
        statusBg = const Color(0xFFF1F5F9);
        statusText = const Color(0xFF475569);
        break;
      case 'CANCELADA':
        statusBg = const Color(0xFFFEE2E2);
        statusText = const Color(0xFFDC2626);
        break;
      case 'PROGRAMADA':
      default:
        statusBg = const Color(0xFFDBEAFE);
        statusText = const Color(0xFF1D4ED8);
        break;
    }

    final startDisplay = app.startTime.length >= 5 ? app.startTime.substring(0, 5) : app.startTime;
    final endDisplay = app.endTime.length >= 5 ? app.endTime.substring(0, 5) : app.endTime;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D9488).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.access_time, size: 14, color: Color(0xFF0D9488)),
                      const SizedBox(width: 4),
                      Text(
                        '$startDisplay - $endDisplay',
                        style: const TextStyle(
                          color: Color(0xFF0D9488),
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    app.status,
                    style: TextStyle(
                      color: statusText,
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFFE2E8F0),
                  child: Text(
                    app.patientName.isNotEmpty ? app.patientName[0].toUpperCase() : 'P',
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.patientName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tipo: ${app.appointmentType} ${app.reason != null ? "• ${app.reason}" : ""}',
                        style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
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
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Color(0xFF94A3B8)),
                  onSelected: (action) async {
                    if (action == 'confirm') {
                      await _repository.updateAppointmentStatus(appointmentId: app.id, status: 'CONFIRMADA');
                      _loadAgenda();
                    } else if (action == 'complete') {
                      await _repository.updateAppointmentStatus(appointmentId: app.id, status: 'ATENDIDA');
                      _loadAgenda();
                    } else if (action == 'reschedule') {
                      _rescheduleAppointment(app);
                    } else if (action == 'cancel') {
                      _cancelAppointment(app);
                    }
                  },
                  itemBuilder: (ctx) => [
                    if (app.status != 'CONFIRMADA' && app.status != 'CANCELADA')
                      const PopupMenuItem(value: 'confirm', child: Text('Confirmar Asistencia')),
                    if (app.status != 'ATENDIDA' && app.status != 'CANCELADA')
                      const PopupMenuItem(value: 'complete', child: Text('Marcar como Atendida')),
                    if (app.status != 'CANCELADA')
                      const PopupMenuItem(value: 'reschedule', child: Text('Reprogramar Cita')),
                    if (app.status != 'CANCELADA')
                      const PopupMenuItem(value: 'cancel', child: Text('Cancelar Cita', style: TextStyle(color: Colors.redAccent))),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
