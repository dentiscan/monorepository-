import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';
import 'package:frontend/features/registration/domain/registration_state.dart';

class O015SchedulesScreen extends ConsumerStatefulWidget {
  const O015SchedulesScreen({super.key});

  @override
  ConsumerState<O015SchedulesScreen> createState() => _O015SchedulesScreenState();
}

class _O015SchedulesScreenState extends ConsumerState<O015SchedulesScreen> {
  final List<String> _timeOptions = [
    '07:00', '07:30', '08:00', '08:30', '09:00', '09:30', '10:00',
    '11:00', '12:00', '13:00', '14:00', '15:00', '16:00', '17:00',
    '18:00', '19:00', '20:00', '21:00', '22:00',
  ];

  void _handleSave() {
    final state = ref.read(registrationControllerProvider);

    // Validate that for any active day, opening is strictly before closing
    for (final s in state.schedules) {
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

    ref.read(registrationControllerProvider.notifier).markSchedulesConfigured();
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final state = ref.watch(registrationControllerProvider);
    final weekdays = state.schedules.where((s) => s.dayOfWeek <= 5).toList();
    final saturday = state.schedules.firstWhere((s) => s.dayOfWeek == 6, orElse: () => const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', openingTime: '09:00', closingTime: '13:00'));
    final sunday = state.schedules.firstWhere((s) => s.dayOfWeek == 7, orElse: () => const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true));

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
      appBar: AppBar(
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
              icon: Icon(Icons.arrow_back_ios_new, size: 16, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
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
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Weekdays (Lunes a Viernes)
              ...weekdays.map((s) => _buildDayCard(s, isDark: isDark)),

              const SizedBox(height: 20),

              // Section: Fines de Semana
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
                          child: Icon(Icons.wb_sunny_outlined, size: 20, color: isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706)),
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

              // Section: Feriados y Excepciones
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
                          onPressed: () => _showAddSpecialDateDialog(context),
                          icon: Icon(Icons.add, size: 14, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue),
                          label: Text('Agregar Fecha', style: TextStyle(fontSize: 11, color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue)),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (state.specialSchedules.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Text(
                          'No hay fechas especiales configuradas.',
                          style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : AppColors.lightTextMuted, fontSize: 12),
                        ),
                      )
                    else
                      for (int i = 0; i < state.specialSchedules.length; i++) ...[
                        if (i > 0) Divider(height: 16, color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                        _buildExceptionRow(
                          date: state.specialSchedules[i].dateStr,
                          title: state.specialSchedules[i].label,
                          badge: state.specialSchedules[i].badgeText,
                          subtitle: state.specialSchedules[i].hours,
                          isClosed: state.specialSchedules[i].isClosed,
                          isDark: isDark,
                          onDelete: () {
                            ref.read(registrationControllerProvider.notifier).removeSpecialSchedule(i);
                          },
                        ),
                      ],
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Bottom Notice Row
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

              // "Guardar Horarios" Button matching Figma
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _handleSave,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                  ),
                  child: const Text(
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
                value: !s.isClosed,
                activeThumbColor: const Color(0xFF0D9488),
                onChanged: (val) {
                  ref.read(registrationControllerProvider.notifier).updateDaySchedule(
                        dayOfWeek: s.dayOfWeek,
                        isClosed: !val,
                        openTime: s.openingTime ?? '08:00',
                        closeTime: s.closingTime ?? '18:00',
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
                style: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B), fontSize: 12),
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
                      ref.read(registrationControllerProvider.notifier).updateDaySchedule(
                            dayOfWeek: s.dayOfWeek,
                            isClosed: false,
                            openTime: v,
                          );
                    },
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _buildTimeDropdown(
                    label: 'CIERRE',
                    currentValue: s.closingTime ?? '18:00',
                    isDark: isDark,
                    onChanged: (v) {
                      ref.read(registrationControllerProvider.notifier).updateDaySchedule(
                            dayOfWeek: s.dayOfWeek,
                            isClosed: false,
                            closeTime: v,
                          );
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
              value: _timeOptions.contains(currentValue) ? currentValue : _timeOptions[2],
              isExpanded: true,
              dropdownColor: isDark ? AppColors.figmaDarkElevated : Colors.white,
              icon: Icon(Icons.keyboard_arrow_down, size: 18, color: isDark ? AppColors.figmaDarkMutedText : null),
              style: TextStyle(color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary, fontSize: 13, fontWeight: FontWeight.w500),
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
    required String date,
    required String title,
    required String badge,
    String? subtitle,
    required bool isClosed,
    bool isDark = false,
    required VoidCallback onDelete,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                date,
                style: TextStyle(
                  color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                title,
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
                    Text(subtitle, style: TextStyle(color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary, fontSize: 11)),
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
            badge,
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
          icon: const Icon(Icons.delete_outline, size: 20, color: Color(0xFFEF4444)),
          padding: const EdgeInsets.all(6),
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          tooltip: 'Eliminar excepción',
          onPressed: onDelete,
        ),
      ],
    );
  }

  Future<void> _showAddSpecialDateDialog(BuildContext context) async {
    final isDark = AppColors.isDark(context);
    DateTime selectedDate = DateTime(2026, 8, 15);
    final reasonController = TextEditingController(text: 'Aniversario de Huánuco');
    bool isClosed = false;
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
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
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
                          firstDate: DateTime(2026, 1, 1),
                          lastDate: DateTime(2027, 12, 31),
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
                  onPressed: () {
                    final dateStr = '${selectedDate.day} ${_monthName(selectedDate.month)} ${selectedDate.year}';
                    final isoDate = '${selectedDate.year.toString().padLeft(4, '0')}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
                    ref.read(registrationControllerProvider.notifier).addSpecialSchedule(
                          dateStr: dateStr,
                          isoDate: isoDate,
                          label: reasonController.text.trim().isEmpty ? 'Fecha Especial' : reasonController.text.trim(),
                          badgeText: isClosed ? 'CERRADO' : 'ESPECIAL',
                          isClosed: isClosed,
                          hours: isClosed ? null : '$openTime hrs - $closeTime hrs',
                          openingTime: isClosed ? null : openTime,
                          closingTime: isClosed ? null : closeTime,
                        );
                    Navigator.of(ctx).pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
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

  String _monthName(int month) {
    const months = [
      'ene', 'feb', 'mar', 'abr', 'may', 'jun',
      'jul', 'ago', 'set', 'oct', 'nov', 'dic'
    ];
    if (month >= 1 && month <= 12) return months[month - 1];
    return '';
  }
}
