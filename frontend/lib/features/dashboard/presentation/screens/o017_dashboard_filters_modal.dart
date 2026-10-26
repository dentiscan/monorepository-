import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';

/// Modal de Filtros Avanzados para el Dashboard Clínico (O-017 · 1984:64815)
class O017DashboardFiltersModal extends StatefulWidget {
  final String currentPriority;
  final String currentTreatmentStatus;
  final String currentPaymentStatus;
  final String currentOrderBy;
  final Function({
    required String priority,
    required String treatmentStatus,
    required String paymentStatus,
    required String orderBy,
  }) onApply;
  final VoidCallback onReset;

  const O017DashboardFiltersModal({
    super.key,
    required this.currentPriority,
    required this.currentTreatmentStatus,
    required this.currentPaymentStatus,
    required this.currentOrderBy,
    required this.onApply,
    required this.onReset,
  });

  static Future<void> show(
    BuildContext context, {
    required String currentPriority,
    required String currentTreatmentStatus,
    required String currentPaymentStatus,
    required String currentOrderBy,
    required Function({
      required String priority,
      required String treatmentStatus,
      required String paymentStatus,
      required String orderBy,
    }) onApply,
    required VoidCallback onReset,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => O017DashboardFiltersModal(
        currentPriority: currentPriority,
        currentTreatmentStatus: currentTreatmentStatus,
        currentPaymentStatus: currentPaymentStatus,
        currentOrderBy: currentOrderBy,
        onApply: onApply,
        onReset: onReset,
      ),
    );
  }

  @override
  State<O017DashboardFiltersModal> createState() => _O017DashboardFiltersModalState();
}

class _O017DashboardFiltersModalState extends State<O017DashboardFiltersModal> {
  late String _priority;
  late String _treatment;
  late String _payment;
  late String _order;

  @override
  void initState() {
    super.initState();
    _priority = widget.currentPriority;
    _treatment = widget.currentTreatmentStatus;
    _payment = widget.currentPaymentStatus;
    _order = widget.currentOrderBy;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.lightBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title and Reset Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Filtros de Casos Clínicos',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.lightTextPrimary,
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      widget.onReset();
                      Navigator.pop(context);
                    },
                    child: const Text(
                      'Limpiar filtros',
                      style: TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 1. Prioridad Clínica (Manual)
              const Text(
                'Prioridad Asignada (Manual)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip('ALL', 'Todas las prioridades', _priority, (v) => setState(() => _priority = v)),
                  _buildChip('ALTA', 'Prioridad Alta', _priority, (v) => setState(() => _priority = v)),
                  _buildChip('MEDIA', 'Prioridad Media', _priority, (v) => setState(() => _priority = v)),
                  _buildChip('NORMAL', 'Prioridad Normal', _priority, (v) => setState(() => _priority = v)),
                ],
              ),
              const SizedBox(height: 20),

              // 2. Estado de Tratamiento
              const Text(
                'Estado del Tratamiento',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip('ALL', 'Todos los estados', _treatment, (v) => setState(() => _treatment = v)),
                  _buildChip('EN_EVALUACION', 'En Evaluación', _treatment, (v) => setState(() => _treatment = v)),
                  _buildChip('EN_TRATAMIENTO', 'En Tratamiento', _treatment, (v) => setState(() => _treatment = v)),
                  _buildChip('FINALIZADO', 'Finalizado', _treatment, (v) => setState(() => _treatment = v)),
                ],
              ),
              const SizedBox(height: 20),

              // 3. Estado de Cuenta
              const Text(
                'Estado de Cuenta',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip('ALL', 'Todos los pagos', _payment, (v) => setState(() => _payment = v)),
                  _buildChip('AL_DIA', 'Al Día', _payment, (v) => setState(() => _payment = v)),
                  _buildChip('PENDIENTE_PAGO', 'Pago Pendiente', _payment, (v) => setState(() => _payment = v)),
                ],
              ),
              const SizedBox(height: 20),

              // 4. Ordenamiento
              const Text(
                'Criterio de Orden',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip('priority_desc', 'Mayor Prioridad primero', _order, (v) => setState(() => _order = v)),
                  _buildChip('name_asc', 'Alfabético (A - Z)', _order, (v) => setState(() => _order = v)),
                  _buildChip('recent_desc', 'Más recientes', _order, (v) => setState(() => _order = v)),
                ],
              ),
              const SizedBox(height: 28),

              // Action Buttons
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () {
                    widget.onApply(
                      priority: _priority,
                      treatmentStatus: _treatment,
                      paymentStatus: _payment,
                      orderBy: _order,
                    );
                    Navigator.pop(context);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Aplicar Filtros',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChip(String value, String label, String currentSelected, Function(String) onSelect) {
    final isSelected = currentSelected == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onSelect(value),
      selectedColor: AppColors.primaryBlueLight,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: isSelected ? AppColors.primaryBlue : AppColors.lightBorder,
      ),
      labelStyle: TextStyle(
        color: isSelected ? AppColors.primaryBlue : AppColors.lightTextPrimary,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 13,
      ),
      showCheckmark: false,
    );
  }
}
