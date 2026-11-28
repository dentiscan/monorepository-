import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/constants/app_colors.dart';

class PaymentFilterOptions {
  final String? dateRange; // 'hoy', '7_dias', 'este_mes', 'personalizado'
  final DateTime? fromDate;
  final DateTime? toDate;
  final String? status; // 'TODOS', 'PAGADO', 'EN_PROCESO', 'SOLICITADO', 'CANCELADO'
  final String? paymentMethod; // 'TODOS', 'CUOTAS', 'TARJETA', 'YAPE'

  PaymentFilterOptions({
    this.dateRange,
    this.fromDate,
    this.toDate,
    this.status,
    this.paymentMethod,
  });

  bool get hasActiveFilters =>
      (dateRange != null && dateRange != 'todos') ||
      fromDate != null ||
      toDate != null ||
      (status != null && status != 'TODOS') ||
      (paymentMethod != null && paymentMethod != 'TODOS');

  PaymentFilterOptions copyWith({
    String? dateRange,
    DateTime? fromDate,
    DateTime? toDate,
    String? status,
    String? paymentMethod,
    bool clearDateRange = false,
    bool clearFromDate = false,
    bool clearToDate = false,
    bool clearStatus = false,
    bool clearPaymentMethod = false,
  }) {
    return PaymentFilterOptions(
      dateRange: clearDateRange ? null : (dateRange ?? this.dateRange),
      fromDate: clearFromDate ? null : (fromDate ?? this.fromDate),
      toDate: clearToDate ? null : (toDate ?? this.toDate),
      status: clearStatus ? null : (status ?? this.status),
      paymentMethod: clearPaymentMethod ? null : (paymentMethod ?? this.paymentMethod),
    );
  }
}

class O045PaymentFiltersModal extends StatefulWidget {
  final PaymentFilterOptions initialFilters;

  const O045PaymentFiltersModal({
    super.key,
    required this.initialFilters,
  });

  @override
  State<O045PaymentFiltersModal> createState() => _O045PaymentFiltersModalState();
}

class _O045PaymentFiltersModalState extends State<O045PaymentFiltersModal> {
  String? _selectedDateRange;
  DateTime? _fromDate;
  DateTime? _toDate;
  String? _selectedStatus;
  String? _selectedPaymentMethod;

  @override
  void initState() {
    super.initState();
    _selectedDateRange = widget.initialFilters.dateRange;
    _fromDate = widget.initialFilters.fromDate;
    _toDate = widget.initialFilters.toDate;
    _selectedStatus = widget.initialFilters.status;
    _selectedPaymentMethod = widget.initialFilters.paymentMethod;
  }

  void _resetFilters() {
    setState(() {
      _selectedDateRange = null;
      _fromDate = null;
      _toDate = null;
      _selectedStatus = null;
      _selectedPaymentMethod = null;
    });
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initialDate = isFrom ? (_fromDate ?? now) : (_toDate ?? now);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      builder: (context, child) {
        final isDark = AppColors.isDark(context);
        return Theme(
          data: isDark
              ? ThemeData.dark().copyWith(
                  colorScheme: const ColorScheme.dark(
                    primary: Color(0xFF0D9488),
                    onPrimary: Colors.white,
                    surface: Color(0xFF1E293B),
                    onSurface: Colors.white,
                  ),
                )
              : ThemeData.light().copyWith(
                  colorScheme: const ColorScheme.light(
                    primary: Color(0xFF0D9488),
                    onPrimary: Colors.white,
                  ),
                ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        if (isFrom) {
          _fromDate = picked;
        } else {
          _toDate = picked;
        }
        _selectedDateRange = 'personalizado';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final sheetBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF334155);
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    const primaryColor = Color(0xFF0D9488);
    final dateFormat = DateFormat('dd/MM/yyyy');

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                  color: surfaceBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Filtros de Pagos',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _resetFilters,
                  child: const Text(
                    'Restablecer',
                    style: TextStyle(color: Color(0xFF0D9488), fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            Divider(height: 24, color: surfaceBorder),

            // 1. Rango de Fechas
            Text(
              'Rango de Fechas',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: textSecondary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('Todos', null, _selectedDateRange, (val) => setState(() => _selectedDateRange = val), isDark, textSecondary),
                _buildFilterChip('Hoy', 'hoy', _selectedDateRange, (val) => setState(() => _selectedDateRange = val), isDark, textSecondary),
                _buildFilterChip('7 días', '7_dias', _selectedDateRange, (val) => setState(() => _selectedDateRange = val), isDark, textSecondary),
                _buildFilterChip('Este mes', 'este_mes', _selectedDateRange, (val) => setState(() => _selectedDateRange = val), isDark, textSecondary),
                _buildFilterChip('Personalizado', 'personalizado', _selectedDateRange, (val) => setState(() => _selectedDateRange = val), isDark, textSecondary),
              ],
            ),
            if (_selectedDateRange == 'personalizado') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _pickDate(isFrom: true),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          border: Border.all(color: surfaceBorder),
                          borderRadius: BorderRadius.circular(8),
                          color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_today, size: 16, color: primaryColor),
                            const SizedBox(width: 8),
                            Text(
                              _fromDate != null ? dateFormat.format(_fromDate!) : 'Desde',
                              style: TextStyle(fontSize: 13, color: textPrimary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () => _pickDate(isFrom: false),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          border: Border.all(color: surfaceBorder),
                          borderRadius: BorderRadius.circular(8),
                          color: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF8FAFC),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_today, size: 16, color: primaryColor),
                            const SizedBox(width: 8),
                            Text(
                              _toDate != null ? dateFormat.format(_toDate!) : 'Hasta',
                              style: TextStyle(fontSize: 13, color: textPrimary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),

            // 2. Estado de Pago
            Text(
              'Estado de Pago',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: textSecondary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('Todos los estados', null, _selectedStatus, (val) => setState(() => _selectedStatus = val), isDark, textSecondary),
                _buildFilterChip('Pagado', 'PAGADO', _selectedStatus, (val) => setState(() => _selectedStatus = val), isDark, textSecondary),
                _buildFilterChip('En proceso', 'EN_PROCESO', _selectedStatus, (val) => setState(() => _selectedStatus = val), isDark, textSecondary),
                _buildFilterChip('Solicitado', 'SOLICITADO', _selectedStatus, (val) => setState(() => _selectedStatus = val), isDark, textSecondary),
                _buildFilterChip('Cancelado', 'CANCELADO', _selectedStatus, (val) => setState(() => _selectedStatus = val), isDark, textSecondary),
              ],
            ),
            const SizedBox(height: 20),

            // 3. Método de Pago
            Text(
              'Método de Pago',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: textSecondary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('Todos', null, _selectedPaymentMethod, (val) => setState(() => _selectedPaymentMethod = val), isDark, textSecondary),
                _buildFilterChip('Cuotas (Tarjeta)', 'CUOTAS', _selectedPaymentMethod, (val) => setState(() => _selectedPaymentMethod = val), isDark, textSecondary),
                _buildFilterChip('Tarjeta', 'TARJETA', _selectedPaymentMethod, (val) => setState(() => _selectedPaymentMethod = val), isDark, textSecondary),
                _buildFilterChip('Yape', 'YAPE', _selectedPaymentMethod, (val) => setState(() => _selectedPaymentMethod = val), isDark, textSecondary),
              ],
            ),
            const SizedBox(height: 28),

            // Botones de Acción
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textSecondary,
                        side: BorderSide(color: surfaceBorder),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _resetFilters,
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Restablecer',
                          maxLines: 1,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () {
                        Navigator.of(context).pop(PaymentFilterOptions(
                          dateRange: _selectedDateRange,
                          fromDate: _fromDate,
                          toDate: _toDate,
                          status: _selectedStatus,
                          paymentMethod: _selectedPaymentMethod,
                        ));
                      },
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Aplicar Filtros',
                          maxLines: 1,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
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
    bool isDark,
    Color textSecondary,
  ) {
    final isSelected = value == currentValue;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onSelected(value),
      selectedColor: isDark ? const Color(0xFF134E48) : const Color(0xFFCCFBF1),
      labelStyle: TextStyle(
        color: isSelected
            ? (isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E))
            : textSecondary,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
        fontSize: 13,
      ),
      backgroundColor: isDark ? AppColors.figmaDarkElevated : const Color(0xFFF1F5F9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? const Color(0xFF0D9488) : Colors.transparent,
        ),
      ),
    );
  }
}
