import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/patients/data/models/patient_filter_model.dart';

/// Pantalla Completa y Modal de Filtros de Pacientes (Figma O-017 · 1984:52709 y O-017 variante · 1984:52844)
class O017PatientFiltersModal extends StatefulWidget {
  final PatientFilterCriteria initialCriteria;
  final Function(PatientFilterCriteria) onApply;

  const O017PatientFiltersModal({
    super.key,
    required this.initialCriteria,
    required this.onApply,
  });

  static Future<void> show(
    BuildContext context, {
    PatientFilterCriteria? criteria,
    String? currentFilter,
    Function(PatientFilterCriteria)? onApplyCriteria,
    Function(String)? onApply,
  }) {
    final effectiveCriteria = criteria ??
        (currentFilter != null ? PatientFilterCriteria(treatmentStatus: currentFilter) : PatientFilterCriteria.empty);

    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (ctx) => O017PatientFiltersModal(
          initialCriteria: effectiveCriteria,
          onApply: (c) {
            if (onApplyCriteria != null) {
              onApplyCriteria(c);
            } else if (onApply != null) {
              onApply(c.treatmentStatus);
            }
          },
        ),
      ),
    );
  }

  @override
  State<O017PatientFiltersModal> createState() => _O017PatientFiltersModalState();
}

class _O017PatientFiltersModalState extends State<O017PatientFiltersModal> {
  late String _treatmentStatus;
  late String _priority;
  late String _severity;
  late String _lastVisit;
  late String _paymentStatus;

  @override
  void initState() {
    super.initState();
    _treatmentStatus = widget.initialCriteria.treatmentStatus;
    _priority = widget.initialCriteria.priority;
    _severity = widget.initialCriteria.severity;
    _lastVisit = widget.initialCriteria.lastVisit;
    _paymentStatus = widget.initialCriteria.paymentStatus;
  }

  PatientFilterCriteria get _currentCriteria => PatientFilterCriteria(
        treatmentStatus: _treatmentStatus,
        priority: _priority,
        severity: _severity,
        lastVisit: _lastVisit,
        paymentStatus: _paymentStatus,
      );

  /// Regla Figma O-017 / O-017 variante:
  /// Los filtros de prioridad y gravedad se habilitan en la condición de Tratamiento en Curso
  bool get _areUrgencyFiltersApplicable => _treatmentStatus == 'EN_TRATAMIENTO';

  void _resetFilters() {
    setState(() {
      _treatmentStatus = 'ALL';
      _priority = 'ALL';
      _severity = 'ALL';
      _lastVisit = 'ALL';
      _paymentStatus = 'ALL';
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final sheetBg = isDark ? AppColors.figmaDarkBg : Colors.white;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final count = _currentCriteria.activeFilterCount;

    return Scaffold(
      backgroundColor: sheetBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          key: const Key('filters_close_button'),
          icon: Icon(Icons.close, color: textPrimary, size: 22),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Filtros de Pacientes',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
        ),
        actions: [
          TextButton(
            key: const Key('filters_reset_button'),
            onPressed: _resetFilters,
            child: Text(
              'Limpiar',
              style: TextStyle(
                color: count > 0 ? AppColors.primaryBlue : textSecondary,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: surfaceBorder),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // 1. ESTADO DEL PACIENTE
            _buildSectionHeader('ESTADO DEL PACIENTE', textSecondary),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('Todos los pacientes', 'ALL', _treatmentStatus, (v) {
                  setState(() {
                    _treatmentStatus = v;
                    if (v != 'EN_TRATAMIENTO') {
                      _priority = 'ALL';
                      _severity = 'ALL';
                    }
                  });
                }, isDark),
                _buildFilterChip('Tratamiento en curso', 'EN_TRATAMIENTO', _treatmentStatus, (v) {
                  setState(() => _treatmentStatus = v);
                }, isDark),
                _buildFilterChip('Requiere radiografía', 'REQUIERE_RADIOGRAFIA', _treatmentStatus, (v) {
                  setState(() {
                    _treatmentStatus = v;
                    _priority = 'ALL';
                    _severity = 'ALL';
                  });
                }, isDark),
                _buildFilterChip('Tratamiento completado', 'COMPLETADO', _treatmentStatus, (v) {
                  setState(() {
                    _treatmentStatus = v;
                    _priority = 'ALL';
                    _severity = 'ALL';
                  });
                }, isDark),
                _buildFilterChip('Inactivos', 'INACTIVO', _treatmentStatus, (v) {
                  setState(() {
                    _treatmentStatus = v;
                    _priority = 'ALL';
                    _severity = 'ALL';
                  });
                }, isDark),
              ],
            ),
            const SizedBox(height: 24),

            // 2. PRIORIDAD (Condicional Figma O-017 / 1984:52844)
            _buildSectionHeader(
              'PRIORIDAD',
              textSecondary,
              caption: !_areUrgencyFiltersApplicable
                  ? 'Habilitado únicamente para pacientes en Tratamiento en curso'
                  : null,
            ),
            Opacity(
              opacity: _areUrgencyFiltersApplicable ? 1.0 : 0.45,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildFilterChip('Todas', 'ALL', _priority, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _priority = v);
                  }, isDark),
                  _buildFilterChip('Alta', 'ALTA', _priority, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _priority = v);
                  }, isDark, activeColor: const Color(0xFFEF4444), activeBg: const Color(0xFFFEE2E2)),
                  _buildFilterChip('Media', 'MEDIA', _priority, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _priority = v);
                  }, isDark, activeColor: const Color(0xFFD97706), activeBg: const Color(0xFFFEF3C7)),
                  _buildFilterChip('Normal', 'NORMAL', _priority, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _priority = v);
                  }, isDark, activeColor: const Color(0xFF2563EB), activeBg: const Color(0xFFEFF6FF)),
                  _buildFilterChip('Baja', 'BAJA', _priority, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _priority = v);
                  }, isDark, activeColor: const Color(0xFF2563EB), activeBg: const Color(0xFFEFF6FF)),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 3. SEVERIDAD DIAGNÓSTICA (Condicional Figma O-017 / 1984:52844)
            _buildSectionHeader(
              'SEVERIDAD DIAGNÓSTICA',
              textSecondary,
              caption: !_areUrgencyFiltersApplicable
                  ? 'Habilitado únicamente para pacientes en Tratamiento en curso'
                  : null,
            ),
            Opacity(
              opacity: _areUrgencyFiltersApplicable ? 1.0 : 0.45,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildFilterChip('Todas', 'ALL', _severity, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _severity = v);
                  }, isDark),
                  _buildFilterChip('D1 Inicial', 'D1', _severity, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _severity = v);
                  }, isDark, activeColor: const Color(0xFF059669), activeBg: const Color(0xFFD1FAE5)),
                  _buildFilterChip('D2 Moderada', 'D2', _severity, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _severity = v);
                  }, isDark, activeColor: const Color(0xFFD97706), activeBg: const Color(0xFFFEF3C7)),
                  _buildFilterChip('D3 Avanzada', 'D3', _severity, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _severity = v);
                  }, isDark, activeColor: const Color(0xFFDC2626), activeBg: const Color(0xFFFEE2E2)),
                  _buildFilterChip('D4', 'D4', _severity, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _severity = v);
                  }, isDark, activeColor: const Color(0xFF991B1B), activeBg: const Color(0xFFFEE2E2)),
                  _buildFilterChip('No clasificada', 'NO_CLASIFICADA', _severity, (v) {
                    if (_areUrgencyFiltersApplicable) setState(() => _severity = v);
                  }, isDark),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // 4. ÚLTIMA VISITA (Figma O-017 estricto)
            _buildSectionHeader('ÚLTIMA VISITA', textSecondary),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('Cualquiera', 'ALL', _lastVisit, (v) {
                  setState(() => _lastVisit = v);
                }, isDark),
                _buildFilterChip('Último mes', 'LAST_MONTH', _lastVisit, (v) {
                  setState(() => _lastVisit = v);
                }, isDark),
                _buildFilterChip('Últimos 3 meses', 'LAST_3_MONTHS', _lastVisit, (v) {
                  setState(() => _lastVisit = v);
                }, isDark),
                _buildFilterChip('Últimos 6 meses', 'LAST_6_MONTHS', _lastVisit, (v) {
                  setState(() => _lastVisit = v);
                }, isDark),
                _buildFilterChip('Más de 1 año', 'MORE_THAN_YEAR', _lastVisit, (v) {
                  setState(() => _lastVisit = v);
                }, isDark),
              ],
            ),
            const SizedBox(height: 24),

            // 5. ESTADO DE CUENTA
            _buildSectionHeader('ESTADO DE CUENTA', textSecondary),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildFilterChip('Todos', 'ALL', _paymentStatus, (v) {
                  setState(() => _paymentStatus = v);
                }, isDark),
                _buildFilterChip('Deuda pendiente', 'DEUDA', _paymentStatus, (v) {
                  setState(() => _paymentStatus = v);
                }, isDark, activeColor: const Color(0xFFDC2626), activeBg: const Color(0xFFFEE2E2)),
                _buildFilterChip('Pagos al día', 'AL_DIA', _paymentStatus, (v) {
                  setState(() => _paymentStatus = v);
                }, isDark, activeColor: const Color(0xFF059669), activeBg: const Color(0xFFD1FAE5)),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: BoxDecoration(
          color: cardBg,
          border: Border(top: BorderSide(color: surfaceBorder)),
        ),
        child: SafeArea(
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('filters_cancel_button'),
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textSecondary,
                    side: BorderSide(color: surfaceBorder),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text(
                    'Regresar',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  key: const Key('filters_apply_button'),
                  onPressed: () {
                    widget.onApply(_currentCriteria);
                    Navigator.pop(context);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    elevation: 0,
                  ),
                  child: Text(
                    count > 0 ? 'Aplicar Filtros ($count)' : 'Aplicar Filtros',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color color, {String? caption}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.6,
            ),
          ),
          if (caption != null) ...[
            const SizedBox(height: 2),
            Text(
              caption,
              style: const TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: Color(0xFF94A3B8),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterChip(
    String label,
    String value,
    String currentValue,
    Function(String) onSelected,
    bool isDark, {
    Color? activeColor,
    Color? activeBg,
  }) {
    final isSelected = currentValue == value;
    final defaultActiveColor = activeColor ?? AppColors.primaryBlue;
    final defaultActiveBg = activeBg ?? (isDark ? const Color(0xFF1E3A8A) : const Color(0xFFEFF6FF));

    return InkWell(
      key: Key('filter_chip_$value'),
      onTap: () => onSelected(value),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? defaultActiveBg
              : (isDark ? AppColors.figmaDarkCardElevated : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected
                ? defaultActiveColor
                : (isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected
                ? defaultActiveColor
                : (isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }
}
