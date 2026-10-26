import 'package:flutter/material.dart';

class AgendaFilters {
  final String? timeBlock; // null, "MANANA", "TARDE", "NOCHE"
  final String? status; // null, "PROGRAMADA", "CONFIRMADA", "ATENDIDA", "CANCELADA"
  final String? appointmentType; // null, "EVALUACION", "TRATAMIENTO", "CONTROL", "URGENCIA"

  AgendaFilters({
    this.timeBlock,
    this.status,
    this.appointmentType,
  });

  bool get hasActiveFilters =>
      timeBlock != null || status != null || appointmentType != null;

  AgendaFilters copyWith({
    String? timeBlock,
    String? status,
    String? appointmentType,
    bool clearTimeBlock = false,
    bool clearStatus = false,
    bool clearAppointmentType = false,
  }) {
    return AgendaFilters(
      timeBlock: clearTimeBlock ? null : (timeBlock ?? this.timeBlock),
      status: clearStatus ? null : (status ?? this.status),
      appointmentType: clearAppointmentType ? null : (appointmentType ?? this.appointmentType),
    );
  }
}

class O061AgendaFiltersModal extends StatefulWidget {
  final AgendaFilters initialFilters;

  const O061AgendaFiltersModal({
    super.key,
    required this.initialFilters,
  });

  @override
  State<O061AgendaFiltersModal> createState() => _O061AgendaFiltersModalState();
}

class _O061AgendaFiltersModalState extends State<O061AgendaFiltersModal> {
  String? _selectedTimeBlock;
  String? _selectedStatus;
  String? _selectedType;

  @override
  void initState() {
    super.initState();
    _selectedTimeBlock = widget.initialFilters.timeBlock;
    _selectedStatus = widget.initialFilters.status;
    _selectedType = widget.initialFilters.appointmentType;
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF0D9488);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 20,
        left: 24,
        right: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Filtros de Agenda',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      _selectedTimeBlock = null;
                      _selectedStatus = null;
                      _selectedType = null;
                    });
                  },
                  child: const Text('Limpiar Todo', style: TextStyle(color: Colors.redAccent)),
                ),
              ],
            ),
            const Divider(height: 24),

            // 1. Bloque Horario (HU0056 CA3)
            const Text(
              'Bloque Horario',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('Todos', null, _selectedTimeBlock, (val) => setState(() => _selectedTimeBlock = val)),
                _buildFilterChip('Mañana (< 13:00)', 'MANANA', _selectedTimeBlock, (val) => setState(() => _selectedTimeBlock = val)),
                _buildFilterChip('Tarde (13:00 - 19:00)', 'TARDE', _selectedTimeBlock, (val) => setState(() => _selectedTimeBlock = val)),
                _buildFilterChip('Noche (>= 19:00)', 'NOCHE', _selectedTimeBlock, (val) => setState(() => _selectedTimeBlock = val)),
              ],
            ),
            const SizedBox(height: 20),

            // 2. Estado de Cita (HU0056 CA1, CA4)
            const Text(
              'Estado de Cita',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('Todos', null, _selectedStatus, (val) => setState(() => _selectedStatus = val)),
                _buildFilterChip('Programada', 'PROGRAMADA', _selectedStatus, (val) => setState(() => _selectedStatus = val)),
                _buildFilterChip('Confirmada', 'CONFIRMADA', _selectedStatus, (val) => setState(() => _selectedStatus = val)),
                _buildFilterChip('Atendida', 'ATENDIDA', _selectedStatus, (val) => setState(() => _selectedStatus = val)),
                _buildFilterChip('Cancelada', 'CANCELADA', _selectedStatus, (val) => setState(() => _selectedStatus = val)),
              ],
            ),
            const SizedBox(height: 20),

            // 3. Tipo de Cita (HU0056 CA2)
            const Text(
              'Tipo de Atención',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('Todos', null, _selectedType, (val) => setState(() => _selectedType = val)),
                _buildFilterChip('Evaluación', 'EVALUACION', _selectedType, (val) => setState(() => _selectedType = val)),
                _buildFilterChip('Tratamiento', 'TRATAMIENTO', _selectedType, (val) => setState(() => _selectedType = val)),
                _buildFilterChip('Control', 'CONTROL', _selectedType, (val) => setState(() => _selectedType = val)),
                _buildFilterChip('Urgencia', 'URGENCIA', _selectedType, (val) => setState(() => _selectedType = val)),
              ],
            ),
            const SizedBox(height: 28),

            // Botón Aplicar
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                onPressed: () {
                  Navigator.of(context).pop(AgendaFilters(
                    timeBlock: _selectedTimeBlock,
                    status: _selectedStatus,
                    appointmentType: _selectedType,
                  ));
                },
                child: const Text(
                  'Aplicar Filtros',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(
    String label,
    String? value,
    String? currentValue,
    ValueChanged<String?> onSelected,
  ) {
    final isSelected = value == currentValue;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onSelected(value),
      selectedColor: const Color(0xFFCCFBF1),
      labelStyle: TextStyle(
        color: isSelected ? const Color(0xFF0F766E) : const Color(0xFF475569),
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
        fontSize: 13,
      ),
      backgroundColor: const Color(0xFFF1F5F9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? const Color(0xFF0D9488) : Colors.transparent,
        ),
      ),
    );
  }
}
