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
    final state = ref.watch(registrationControllerProvider);
    final weekdays = state.schedules.where((s) => s.dayOfWeek <= 5).toList();
    final saturday = state.schedules.firstWhere((s) => s.dayOfWeek == 6, orElse: () => const ScheduleItem(dayOfWeek: 6, dayName: 'Sábado', openingTime: '09:00', closingTime: '13:00'));
    final sunday = state.schedules.firstWhere((s) => s.dayOfWeek == 7, orElse: () => const ScheduleItem(dayOfWeek: 7, dayName: 'Domingo', isClosed: true));

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: AppColors.lightBg,
        elevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.lightBorder),
            ),
            child: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new, size: 16, color: AppColors.lightTextPrimary),
              onPressed: () => context.pop(),
            ),
          ),
        ),
        title: const Text(
          'Horarios de Atención',
          style: TextStyle(
            color: AppColors.lightTextPrimary,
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
              ...weekdays.map((s) => _buildDayCard(s)),

              const SizedBox(height: 20),

              // Section: Fines de Semana
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.lightBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.wb_sunny_outlined, size: 20, color: Color(0xFFD97706)),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Fines de Semana',
                                style: TextStyle(
                                  color: AppColors.lightTextPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Horarios especiales o cierre para Sábados y Domingos',
                                style: TextStyle(
                                  color: AppColors.lightTextSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildDayCard(saturday, isInsideCard: true),
                    const Divider(height: 24, color: AppColors.lightBorder),
                    _buildDayCard(sunday, isInsideCard: true),
                  ],
                ),
              ),

              const SizedBox(height: 20),

              // Section: Feriados y Excepciones
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.lightBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Feriados y Excepciones',
                              style: TextStyle(
                                color: AppColors.lightTextPrimary,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              'Fechas específicas con horario distinto',
                              style: TextStyle(
                                color: AppColors.lightTextSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _showAddSpecialDateDialog(context),
                          icon: const Icon(Icons.add, size: 14, color: AppColors.primaryBlue),
                          label: const Text('Agregar Fecha', style: TextStyle(fontSize: 11, color: AppColors.primaryBlue)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppColors.primaryBlue),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    if (state.specialSchedules.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8.0),
                        child: Text(
                          'No hay fechas especiales configuradas.',
                          style: TextStyle(color: AppColors.lightTextMuted, fontSize: 12),
                        ),
                      )
                    else
                      for (int i = 0; i < state.specialSchedules.length; i++) ...[
                        if (i > 0) const Divider(height: 16, color: AppColors.lightBorder),
                        _buildExceptionRow(
                          date: state.specialSchedules[i].dateStr,
                          title: state.specialSchedules[i].label,
                          badge: state.specialSchedules[i].badgeText,
                          subtitle: state.specialSchedules[i].hours,
                          isClosed: state.specialSchedules[i].isClosed,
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
                  const Icon(Icons.info_outline, size: 16, color: Color(0xFF0D9488)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Se actualizará la disponibilidad para tus pacientes',
                      style: TextStyle(
                        color: Color(0xFF0D9488),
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

  Widget _buildDayCard(ScheduleItem s, {bool isInsideCard = false}) {
    return Container(
      margin: EdgeInsets.only(bottom: isInsideCard ? 0 : 12),
      padding: EdgeInsets.all(isInsideCard ? 0 : 14),
      decoration: isInsideCard
          ? null
          : BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.lightBorder),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.dayName,
                style: const TextStyle(
                  color: AppColors.lightTextPrimary,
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
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text(
                'Cerrado todo el día',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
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
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.lightTextSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.lightBorder),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _timeOptions.contains(currentValue) ? currentValue : _timeOptions[2],
              isExpanded: true,
              icon: const Icon(Icons.keyboard_arrow_down, size: 18),
              style: const TextStyle(color: AppColors.lightTextPrimary, fontSize: 13, fontWeight: FontWeight.w500),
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
                style: const TextStyle(
                  color: AppColors.lightTextPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                title,
                style: const TextStyle(
                  color: AppColors.lightTextSecondary,
                  fontSize: 11,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(Icons.access_time, size: 12, color: AppColors.lightTextMuted),
                    const SizedBox(width: 4),
                    Text(subtitle, style: const TextStyle(color: AppColors.lightTextSecondary, fontSize: 11)),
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
            color: isClosed ? AppColors.tagClosedBg : AppColors.tagSpecialBg,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            badge,
            style: TextStyle(
              color: isClosed ? AppColors.tagClosedText : AppColors.tagSpecialText,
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
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Row(
                children: [
                  Icon(Icons.calendar_today_outlined, color: AppColors.primaryBlue, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Añadir Fecha Especial',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.lightTextPrimary),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Fecha', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.lightTextSecondary)),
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
                          border: Border.all(color: AppColors.lightBorder),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${selectedDate.day} ${_monthName(selectedDate.month)} ${selectedDate.year}',
                              style: const TextStyle(fontSize: 14, color: AppColors.lightTextPrimary),
                            ),
                            const Icon(Icons.date_range, size: 18, color: AppColors.lightTextSecondary),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('Motivo / Nombre', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.lightTextSecondary)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: reasonController,
                      decoration: InputDecoration(
                        hintText: 'Ej. Feriado local o capacitación',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.lightBorder)),
                      ),
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Cerrado todo el día', style: TextStyle(fontSize: 13, color: AppColors.lightTextPrimary)),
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
                              onChanged: (v) => setDialogState(() => openTime = v ?? '08:00'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTimeDropdown(
                              label: 'CIERRE',
                              currentValue: closeTime,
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
                  child: const Text('Cancelar', style: TextStyle(color: AppColors.lightTextSecondary)),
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
                    backgroundColor: AppColors.primaryBlue,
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
