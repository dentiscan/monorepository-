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
    final isDark = AppColors.isDark(context);
    final sheetBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                    color: surfaceBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title and Reset Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Filtros de Casos Clínicos',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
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
              Text(
                'Prioridad Asignada (Manual)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip('ALL', 'Todas las prioridades', _priority, (v) => setState(() => _priority = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('ALTA', 'Prioridad Alta', _priority, (v) => setState(() => _priority = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('MEDIA', 'Prioridad Media', _priority, (v) => setState(() => _priority = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('NORMAL', 'Prioridad Normal', _priority, (v) => setState(() => _priority = v), isDark, textPrimary, surfaceBorder),
                ],
              ),
              const SizedBox(height: 20),

              // 2. Estado de Tratamiento
              Text(
                'Estado del Tratamiento',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip('ALL', 'Todos los estados', _treatment, (v) => setState(() => _treatment = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('EN_EVALUACION', 'En Evaluación', _treatment, (v) => setState(() => _treatment = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('EN_TRATAMIENTO', 'En Tratamiento', _treatment, (v) => setState(() => _treatment = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('FINALIZADO', 'Finalizado', _treatment, (v) => setState(() => _treatment = v), isDark, textPrimary, surfaceBorder),
                ],
              ),
              const SizedBox(height: 20),

              // 3. Estado de Cuenta
              Text(
                'Estado de Cuenta',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip('ALL', 'Todos los pagos', _payment, (v) => setState(() => _payment = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('AL_DIA', 'Al Día', _payment, (v) => setState(() => _payment = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('PENDIENTE_PAGO', 'Pago Pendiente', _payment, (v) => setState(() => _payment = v), isDark, textPrimary, surfaceBorder),
                ],
              ),
              const SizedBox(height: 20),

              // 4. Ordenamiento
              Text(
                'Criterio de Orden',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildChip('priority_desc', 'Mayor Prioridad primero', _order, (v) => setState(() => _order = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('name_asc', 'Alfabético (A - Z)', _order, (v) => setState(() => _order = v), isDark, textPrimary, surfaceBorder),
                  _buildChip('recent_desc', 'Más recientes', _order, (v) => setState(() => _order = v), isDark, textPrimary, surfaceBorder),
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

  Widget _buildChip(
    String value,
    String label,
    String currentSelected,
    Function(String) onSelect,
    bool isDark,
    Color textPrimary,
    Color surfaceBorder,
  ) {
    final isSelected = currentSelected == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onSelect(value),
      selectedColor: isDark ? const Color(0xFF1E3A5F) : AppColors.primaryBlueLight,
      backgroundColor: isDark ? AppColors.figmaDarkElevated : Colors.white,
      side: BorderSide(
        color: isSelected ? AppColors.primaryBlue : surfaceBorder,
      ),
      labelStyle: TextStyle(
        color: isSelected ? (isDark ? const Color(0xFF60A5FA) : AppColors.primaryBlue) : textPrimary,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        fontSize: 13,
      ),
      showCheckmark: false,
    );
  }
}
