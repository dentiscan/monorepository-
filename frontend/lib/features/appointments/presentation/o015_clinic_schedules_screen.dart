import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/registration/domain/registration_state.dart';

/// Pantalla oficial de Horarios de Atención del Odontólogo (Ajustes -> Horarios de Atención).
/// Conserva con fidelidad absoluta el diseño visual original de DentiScan:
/// - Fondo claro, tarjetas blancas redondeadas con borde sutil.
/// - Encabezado 'Horarios de Atención' con flecha circular de retorno.
/// - Interruptores activos en verde turquesa / azul.
/// - Horarios semanales por día con selectores de apertura y cierre.
/// - Tarjeta independiente de 'Fines de Semana' (Sábado y Domingo con ícono de sol).
/// - Tarjeta de 'Feriados y Excepciones' con botón '+ Agregar Fecha', insignias de estado (CERRADO/ESPECIAL),
///   edición al pulsar o mediante acción de lápiz, y eliminación selectiva.
/// - Texto inferior informativo y botón 'Guardar Horarios' verde turquesa a ancho completo.
/// - Integración funcional y bidireccional completa con AppointmentRepository, backend QA y PostgreSQL.
class O015ClinicSchedulesScreen extends StatefulWidget {
  final AppointmentRepository? repository;
  final bool isEmbeddedInTabs;
  final VoidCallback? onSchedulesSaved;

  const O015ClinicSchedulesScreen({
    super.key,
    this.repository,
    this.isEmbeddedInTabs = false,
    this.onSchedulesSaved,
  });

  @override
  State<O015ClinicSchedulesScreen> createState() => _O015ClinicSchedulesScreenState();
}

class _O015ClinicSchedulesScreenState extends State<O015ClinicSchedulesScreen> {
  late final AppointmentRepository _repository;

  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  List<ScheduleItem> _schedules = [];
  List<ClinicSpecialScheduleItem> _specialSchedules = [];

  final List<String> _timeOptions = [
    '07:00', '07:30', '08:00', '08:30', '09:00', '09:30', '10:00',
    '10:30', '11:00', '11:30', '12:00', '12:30', '13:00', '13:30',
    '14:00', '14:30', '15:00', '15:30', '16:00', '16:30', '17:00',
    '17:30', '18:00', '18:30', '19:00', '19:30', '20:00', '21:00', '22:00',
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AppointmentRepository();
    _loadClinicData();
  }

  Future<void> _loadClinicData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final clinic = await _repository.getMyClinic();
      if (!mounted) return;

      if (clinic.schedules.isNotEmpty) {
        final Map<int, List<ClinicScheduleItem>> grouped = {};
        for (final s in clinic.schedules) {
          grouped.putIfAbsent(s.dayOfWeek, () => []).add(s);
        }

        final List<ScheduleItem> unified = [];
        for (int d = 1; d <= 7; d++) {
          final items = grouped[d];
          if (items != null && items.isNotEmpty) {
            final openItems = items.where((it) => !it.isClosed).toList();
            if (openItems.isEmpty) {
              unified.add(ScheduleItem(
                dayOfWeek: d,
                dayName: _dayName(d),
                isClosed: true,
                openingTime: '08:00',
                closingTime: d == 6 ? '13:00' : '18:00',
              ));
            } else {
              openItems.sort((a, b) => (a.openingTime ?? '').compareTo(b.openingTime ?? ''));
              final earliestOpen = openItems.first.openingTime != null
                  ? (openItems.first.openingTime!.length >= 5 ? openItems.first.openingTime!.substring(0, 5) : openItems.first.openingTime!)
                  : '08:00';
              openItems.sort((a, b) => (b.closingTime ?? '').compareTo(a.closingTime ?? ''));
              final latestClose = openItems.first.closingTime != null
                  ? (openItems.first.closingTime!.length >= 5 ? openItems.first.closingTime!.substring(0, 5) : openItems.first.closingTime!)
                  : (d == 6 ? '13:00' : '18:00');

              unified.add(ScheduleItem(
                dayOfWeek: d,
                dayName: _dayName(d),
                isClosed: false,
                openingTime: earliestOpen,
                closingTime: latestClose,
              ));
            }
          } else {
            unified.add(ScheduleItem(
              dayOfWeek: d,
              dayName: _dayName(d),
              isClosed: d == 7,
              openingTime: d == 6 ? '09:00' : '08:00',
              closingTime: d == 6 ? '13:00' : '18:00',
            ));
          }
        }
        _schedules = unified;
      } else {
        _schedules = _defaultSchedules();
      }

      _specialSchedules = List<ClinicSpecialScheduleItem>.from(clinic.specialSchedules);

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'No se pudo cargar la configuración de horarios: $e';
      });
    }
  }

  static String _dayName(int dayOfWeek) {
    switch (dayOfWeek) {
      case 1:
        return 'Lunes';
      case 2:
        return 'Martes';
      case 3:
        return 'Miércoles';
      case 4:
        return 'Jueves';
      case 5:
        return 'Viernes';
      case 6:
        return 'Sábado';
      case 7:
        return 'Domingo';
      default:
        return 'Día $dayOfWeek';
    }
  }

  List<ScheduleItem> _defaultSchedules() {
    return const [
      ScheduleItem(dayOfWeek: 1, dayName: 'Lunes', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 2, dayName: 'Martes', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 3, dayName: 'Miércoles', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 4, dayName: 'Jueves', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 5, dayName: 'Viernes', openingTime: '08:00', closingTime: '18:00'),
      ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', openingTime: '09:00', closingTime: '13:00'),
      ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true),
    ];
  }

  void _updateDaySchedule({
    required int dayOfWeek,
    required bool isClosed,
    String? openTime,
    String? closeTime,
  }) {
    setState(() {
      final index = _schedules.indexWhere((s) => s.dayOfWeek == dayOfWeek);
      if (index != -1) {
        final current = _schedules[index];
        _schedules[index] = ScheduleItem(
          dayOfWeek: dayOfWeek,
          dayName: current.dayName,
          isClosed: isClosed,
          openingTime: openTime ?? current.openingTime ?? '08:00',
          closingTime: closeTime ?? current.closingTime ?? (dayOfWeek == 6 ? '13:00' : '18:00'),
        );
      }
    });
  }

  Future<void> _handleSave() async {
    // Validar que en días abiertos apertura < cierre
    for (final s in _schedules) {
      if (!s.isClosed) {
        if (s.openingTime == null || s.closingTime == null || s.openingTime!.compareTo(s.closingTime!) >= 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${s.dayName}: La hora de apertura (${s.openingTime}) debe ser anterior a la de cierre (${s.closingTime}).'),
              backgroundColor: AppColors.errorRed,
            ),
          );
          return;
        }
      }
    }

    setState(() => _isSaving = true);

    try {
      final schedulesPayload = _schedules.map((s) {
        final op = s.isClosed ? null : (s.openingTime!.length == 5 ? '${s.openingTime!}:00' : s.openingTime!);
        final cl = s.isClosed ? null : (s.closingTime!.length == 5 ? '${s.closingTime!}:00' : s.closingTime!);
        return {
          'day_of_week': s.dayOfWeek,
          'interval_index': 1,
          'opening_time': op,
          'closing_time': cl,
          'is_closed': s.isClosed,
        };
      }).toList();

      final specialPayload = _specialSchedules.map((sp) {
        final op = sp.isClosed ? null : (sp.openingTime != null ? (sp.openingTime!.length == 5 ? '${sp.openingTime!}:00' : sp.openingTime!) : null);
        final cl = sp.isClosed ? null : (sp.closingTime != null ? (sp.closingTime!.length == 5 ? '${sp.closingTime!}:00' : sp.closingTime!) : null);
        return {
          'specific_date': sp.specificDate,
          'reason': sp.reason,
          'is_closed': sp.isClosed,
          'opening_time': op,
          'closing_time': cl,
        };
      }).toList();

      await _repository.updateMyClinicSchedules(
        schedules: schedulesPayload,
        specialSchedules: specialPayload,
      );

      if (!mounted) return;
      setState(() => _isSaving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Horarios de atención guardados exitosamente.'),
          backgroundColor: Color(0xFF16A34A),
        ),
      );

      widget.onSchedulesSaved?.call();

      if (!widget.isEmbeddedInTabs && context.canPop()) {
        context.pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error al guardar los horarios: $e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final weekdays = _schedules.where((s) => s.dayOfWeek <= 5).toList();
    final saturday = _schedules.firstWhere(
      (s) => s.dayOfWeek == 6,
      orElse: () => const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', openingTime: '09:00', closingTime: '13:00'),
    );
    final sunday = _schedules.firstWhere(
      (s) => s.dayOfWeek == 7,
      orElse: () => const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true),
    );

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
      appBar: widget.isEmbeddedInTabs
          ? null
          : AppBar(
              backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
              elevation: 0,
              centerTitle: true,
              leading: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.figmaDarkCard : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                  ),
                  child: IconButton(
                    key: const Key('clinic_schedules_back_btn'),
                    icon: Icon(
                      Icons.arrow_back_ios_new,
                      size: 16,
                      color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                    ),
                    onPressed: () => context.pop(),
                  ),
                ),
              ),
              title: Text(
                'Horarios de Atención',
                style: TextStyle(
                  color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0D9488)))
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_errorMessage!, textAlign: TextAlign.center, style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadClinicData,
                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D9488)),
                          child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
                )
              : SafeArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Horarios Semanales (Lunes a Viernes)
                        ...weekdays.map((s) => _buildDayCard(s, isDark: isDark)),

                        const SizedBox(height: 20),

                        // 2. Fines de Semana
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.figmaDarkCard : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      Icons.wb_sunny_outlined,
                                      size: 20,
                                      color: isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Fines de Semana',
                                          style: TextStyle(
                                            color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          'Horarios especiales o cierre para Sábados y Domingos',
                                          style: TextStyle(
                                            color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _buildDayCard(saturday, isInsideCard: true, isDark: isDark),
                              Divider(height: 24, color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                              _buildDayCard(sunday, isInsideCard: true, isDark: isDark),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        // 3. Feriados y Excepciones
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.figmaDarkCard : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Feriados y Excepciones',
                                        style: TextStyle(
                                          color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        'Fechas específicas con horario distinto',
                                        style: TextStyle(
                                          color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                  OutlinedButton.icon(
                                    key: const Key('add_special_date_btn'),
                                    onPressed: () => _showAddSpecialDateDialog(context),
                                    icon: Icon(Icons.add, size: 14, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue),
                                    label: Text(
                                      'Agregar Fecha',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: BorderSide(color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              if (_specialSchedules.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8.0),
                                  child: Text(
                                    'No hay fechas especiales configuradas.',
                                    style: TextStyle(
                                      color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextMuted,
                                      fontSize: 12,
                                    ),
                                  ),
                                )
                              else
                                for (int i = 0; i < _specialSchedules.length; i++) ...[
                                  if (i > 0)
                                    Divider(height: 16, color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                                  _buildExceptionRow(
                                    index: i,
                                    item: _specialSchedules[i],
                                    isDark: isDark,
                                    onTap: () => _showEditSpecialDateDialog(context, i),
                                    onDelete: () => _removeSpecialSchedule(i),
                                  ),
                                ],
                            ],
                          ),
                        ),

                        const SizedBox(height: 24),

                        // 4. Información Inferior
                        Row(
                          children: [
                            Icon(Icons.info_outline, size: 16, color: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Se actualizará la disponibilidad para tus pacientes',
                                style: TextStyle(
                                  color: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // 5. Botón Principal: Guardar Horarios
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            key: const Key('save_schedules_btn'),
                            onPressed: _isSaving ? null : _handleSave,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0D9488),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(26),
                              ),
                            ),
                            child: _isSaving
                                ? const SizedBox(
                                    height: 22,
                                    width: 22,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                                  )
                                : const Text(
                                    'Guardar Horarios',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildDayCard(ScheduleItem s, {bool isInsideCard = false, bool isDark = false}) {
    return Container(
      margin: EdgeInsets.only(bottom: isInsideCard ? 0 : 12),
      padding: EdgeInsets.all(isInsideCard ? 0 : 14),
      decoration: isInsideCard
          ? null
          : BoxDecoration(
              color: isDark ? AppColors.figmaDarkCard : Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.dayName,
                style: TextStyle(
                  color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Switch(
                key: Key('switch_day_${s.dayOfWeek}'),
                value: !s.isClosed,
                activeThumbColor: const Color(0xFF0D9488),
                onChanged: (val) {
                  _updateDaySchedule(
                    dayOfWeek: s.dayOfWeek,
                    isClosed: !val,
                  );
                },
              ),
            ],
          ),
          if (s.isClosed) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Cerrado todo el día',
                style: TextStyle(
                  color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B),
                  fontSize: 12,
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildTimeDropdown(
                    label: 'APERTURA',
                    currentValue: s.openingTime ?? '08:00',
                    isDark: isDark,
                    onChanged: (v) {
                      if (v != null) {
                        _updateDaySchedule(
                          dayOfWeek: s.dayOfWeek,
                          isClosed: false,
                          openTime: v,
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildTimeDropdown(
                    label: 'CIERRE',
                    currentValue: s.closingTime ?? (s.dayOfWeek == 6 ? '13:00' : '18:00'),
                    isDark: isDark,
                    onChanged: (v) {
                      if (v != null) {
                        _updateDaySchedule(
                          dayOfWeek: s.dayOfWeek,
                          isClosed: false,
                          closeTime: v,
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimeDropdown({
    required String label,
    required String currentValue,
    required ValueChanged<String?> onChanged,
    bool isDark = false,
  }) {
    final cleanValue = currentValue.length >= 5 ? currentValue.substring(0, 5) : currentValue;
    final valueToUse = _timeOptions.contains(cleanValue) ? cleanValue : _timeOptions.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: valueToUse,
              isExpanded: true,
              dropdownColor: isDark ? AppColors.figmaDarkElevated : Colors.white,
              icon: Icon(Icons.keyboard_arrow_down, size: 18, color: isDark ? AppColors.figmaDarkMutedText : null),
              style: TextStyle(
                color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
              items: _timeOptions.map((t) {
                return DropdownMenuItem(value: t, child: Text(t));
              }).toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExceptionRow({
    required int index,
    required ClinicSpecialScheduleItem item,
    required VoidCallback onTap,
    required VoidCallback onDelete,
    bool isDark = false,
  }) {
    final formattedDate = _formatDateDisplay(item.specificDate);
    final isClosed = item.isClosed;
    final badgeText = isClosed ? 'CERRADO' : 'ESPECIAL';
    final openStr = item.openingTime != null ? (item.openingTime!.length >= 5 ? item.openingTime!.substring(0, 5) : item.openingTime!) : '08:00';
    final closeStr = item.closingTime != null ? (item.closingTime!.length >= 5 ? item.closingTime!.substring(0, 5) : item.closingTime!) : '13:00';
    final subtitle = isClosed ? null : '$openStr hrs - $closeStr hrs';

    return InkWell(
      key: Key('special_schedule_row_$index'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formattedDate,
                    style: TextStyle(
                      color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    item.reason ?? 'Fecha Especial',
                    style: TextStyle(
                      color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                      fontSize: 11,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.access_time, size: 12, color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextMuted),
                        const SizedBox(width: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isClosed
                    ? (isDark ? const Color(0xFF4C0519) : AppColors.tagClosedBg)
                    : (isDark ? const Color(0xFF064E3B) : AppColors.tagSpecialBg),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  color: isClosed
                      ? (isDark ? const Color(0xFFFDA4AF) : AppColors.tagClosedText)
                      : (isDark ? const Color(0xFFA7F3D0) : AppColors.tagSpecialText),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              key: Key('edit_special_date_$index'),
              icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF0D9488)),
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              tooltip: 'Editar excepción',
              onPressed: onTap,
            ),
            IconButton(
              key: Key('delete_special_date_$index'),
              icon: const Icon(Icons.delete_outline, size: 20, color: Color(0xFFEF4444)),
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              tooltip: 'Eliminar excepción',
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }

  void _removeSpecialSchedule(int index) {
    setState(() {
      _specialSchedules.removeAt(index);
    });
  }

  Future<void> _showAddSpecialDateDialog(BuildContext context) async {
    final isDark = AppColors.isDark(context);
    DateTime selectedDate = DateTime(2026, 11, 10);
    final reasonController = TextEditingController(text: 'Feriado Local');
    bool isClosed = true;
    String openTime = '08:00';
    String closeTime = '13:00';

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(Icons.calendar_today_outlined, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Añadir Fecha Especial',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Fecha', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary)),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2025, 1, 1),
                          lastDate: DateTime(2035, 12, 31),
                        );
                        if (picked != null) {
                          setDialogState(() {
                            selectedDate = picked;
                          });
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.figmaDarkElevated : null,
                          border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${selectedDate.day} ${_monthName(selectedDate.month)} ${selectedDate.year}',
                              style: TextStyle(fontSize: 14, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                            ),
                            Icon(Icons.date_range, size: 18, color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('Motivo / Nombre', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: reasonController,
                      decoration: InputDecoration(
                        hintText: 'Ej. Feriado local o capacitación',
                        hintStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF94A3B8)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder)),
                      ),
                      style: TextStyle(fontSize: 13, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Cerrado todo el día', style: TextStyle(fontSize: 13, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary)),
                        Switch(
                          value: isClosed,
                          activeThumbColor: AppColors.errorRed,
                          onChanged: (v) {
                            setDialogState(() {
                              isClosed = v;
                            });
                          },
                        ),
                      ],
                    ),
                    if (!isClosed) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTimeDropdown(
                              label: 'APERTURA',
                              currentValue: openTime,
                              isDark: isDark,
                              onChanged: (v) => setDialogState(() => openTime = v ?? '08:00'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTimeDropdown(
                              label: 'CIERRE',
                              currentValue: closeTime,
                              isDark: isDark,
                              onChanged: (v) => setDialogState(() => closeTime = v ?? '13:00'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text('Cancelar', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextSecondary)),
                ),
                ElevatedButton(
                  key: const Key('submit_add_special_date_dialog_btn'),
                  onPressed: () {
                    final isoDate = '${selectedDate.year.toString().padLeft(4, '0')}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
                    setState(() {
                      _specialSchedules.add(ClinicSpecialScheduleItem(
                        specificDate: isoDate,
                        reason: reasonController.text.trim().isEmpty ? 'Fecha Especial' : reasonController.text.trim(),
                        isClosed: isClosed,
                        openingTime: isClosed ? null : (openTime.length == 5 ? '$openTime:00' : openTime),
                        closingTime: isClosed ? null : (closeTime.length == 5 ? '$closeTime:00' : closeTime),
                      ));
                    });
                    Navigator.of(ctx).pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Añadir Excepción'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showEditSpecialDateDialog(BuildContext context, int index) async {
    final isDark = AppColors.isDark(context);
    final current = _specialSchedules[index];
    DateTime selectedDate = DateTime.tryParse(current.specificDate) ?? DateTime(2026, 11, 10);
    final reasonController = TextEditingController(text: current.reason ?? '');
    bool isClosed = current.isClosed;
    String openTime = current.openingTime != null
        ? (current.openingTime!.length >= 5 ? current.openingTime!.substring(0, 5) : current.openingTime!)
        : '08:00';
    String closeTime = current.closingTime != null
        ? (current.closingTime!.length >= 5 ? current.closingTime!.substring(0, 5) : current.closingTime!)
        : '13:00';

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(Icons.edit_calendar_outlined, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Editar Fecha Especial',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Fecha', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary)),
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime(2025, 1, 1),
                          lastDate: DateTime(2035, 12, 31),
                        );
                        if (picked != null) {
                          setDialogState(() {
                            selectedDate = picked;
                          });
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark ? AppColors.figmaDarkElevated : null,
                          border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${selectedDate.day} ${_monthName(selectedDate.month)} ${selectedDate.year}',
                              style: TextStyle(fontSize: 14, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                            ),
                            Icon(Icons.date_range, size: 18, color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('Motivo / Nombre', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: reasonController,
                      decoration: InputDecoration(
                        hintText: 'Ej. Feriado local o capacitación',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder)),
                      ),
                      style: TextStyle(fontSize: 13, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Cerrado todo el día', style: TextStyle(fontSize: 13, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary)),
                        Switch(
                          value: isClosed,
                          activeThumbColor: AppColors.errorRed,
                          onChanged: (v) {
                            setDialogState(() {
                              isClosed = v;
                            });
                          },
                        ),
                      ],
                    ),
                    if (!isClosed) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTimeDropdown(
                              label: 'APERTURA',
                              currentValue: openTime,
                              isDark: isDark,
                              onChanged: (v) => setDialogState(() => openTime = v ?? '08:00'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTimeDropdown(
                              label: 'CIERRE',
                              currentValue: closeTime,
                              isDark: isDark,
                              onChanged: (v) => setDialogState(() => closeTime = v ?? '13:00'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text('Cancelar', style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextSecondary)),
                ),
                ElevatedButton(
                  key: const Key('save_edit_special_date_dialog_btn'),
                  onPressed: () {
                    final isoDate = '${selectedDate.year.toString().padLeft(4, '0')}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
                    setState(() {
                      _specialSchedules[index] = ClinicSpecialScheduleItem(
                        specificDate: isoDate,
                        reason: reasonController.text.trim().isEmpty ? 'Fecha Especial' : reasonController.text.trim(),
                        isClosed: isClosed,
                        openingTime: isClosed ? null : (openTime.length == 5 ? '$openTime:00' : openTime),
                        closingTime: isClosed ? null : (closeTime.length == 5 ? '$closeTime:00' : closeTime),
                      );
                    });
                    Navigator.of(ctx).pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Guardar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _formatDateDisplay(String isoDate) {
    try {
      final parts = isoDate.split('-');
      if (parts.length == 3) {
        final day = int.parse(parts[2]);
        final month = int.parse(parts[1]);
        final year = parts[0];
        return '$day ${_monthName(month)} $year';
      }
    } catch (_) {}
    return isoDate;
  }

  String _monthName(int month) {
    const months = [
      'ene', 'feb', 'mar', 'abr', 'may', 'jun',
      'jul', 'ago', 'set', 'oct', 'nov', 'dic'
    ];
    if (month >= 1 && month <= 12) return months[month - 1];
    return '';
  }
}
