import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import 'widgets/o061_agenda_filters_modal.dart';
export 'widgets/o061_agenda_filters_modal.dart' show AgendaFilters;

/// O-019: Filtros de Agenda (Figma EXPORTACIONES 1984:50588 y variante ampliada 1984:50496)
/// Organizado en 3 secciones estrictas:
/// 1. Tipo de Cita
/// 2. Estado de la Cita
/// 3. Bloque Horario
class O019AgendaFiltersScreen extends StatefulWidget {
  final AgendaFilters initialFilters;
  final ValueChanged<AgendaFilters>? onApply;

  const O019AgendaFiltersScreen({
    super.key,
    required this.initialFilters,
    this.onApply,
  });

  @override
  State<O019AgendaFiltersScreen> createState() => _O019AgendaFiltersScreenState();
}

class _O019AgendaFiltersScreenState extends State<O019AgendaFiltersScreen> {
  String? _selectedType;
  String? _selectedStatus;
  String? _selectedTimeBlock;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialFilters.appointmentType;
    _selectedStatus = widget.initialFilters.status;
    _selectedTimeBlock = widget.initialFilters.timeBlock;
  }

  void _clearFilters() {
    setState(() {
      _selectedType = null;
      _selectedStatus = null;
      _selectedTimeBlock = null;
    });
  }

  void _applyFilters() {
    final result = AgendaFilters(
      appointmentType: _selectedType,
      status: _selectedStatus,
      timeBlock: _selectedTimeBlock,
    );
    if (widget.onApply != null) {
      widget.onApply!(result);
    }
    Navigator.of(context).pop(result);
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
          'Filtros de Agenda',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: textDark,
          ),
        ),
        backgroundColor: cardBg,
        foregroundColor: textDark,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          TextButton(
            key: const Key('o019_clear_all_btn'),
            onPressed: _clearFilters,
            child: const Text(
              'Limpiar',
              style: TextStyle(
                color: Color(0xFFEF4444),
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ==========================================
                    // SECCIÓN 1: TIPO DE ATENCIÓN (FIGMA O-019)
                    // ==========================================
                    _buildSectionHeader(
                      'Tipo de Atención',
                      Icons.medical_services_outlined,
                      primaryColor,
                      textDark,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          _buildRadioOption(
                            title: 'Todas las Citas',
                            subtitle: 'Ver cualquier categoría clínica',
                            value: null,
                            groupValue: _selectedType,
                            onChanged: (val) => setState(() => _selectedType = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Primera Consulta',
                            subtitle: 'Evaluación inicial y diagnóstico general',
                            value: 'EVALUACION',
                            groupValue: _selectedType,
                            onChanged: (val) => setState(() => _selectedType = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Revisión X-Ray / Diagnóstico',
                            subtitle: 'Análisis radiográfico e interconsultas',
                            value: 'DIAGNOSTICO',
                            groupValue: _selectedType,
                            onChanged: (val) => setState(() => _selectedType = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Procedimientos (Endodoncia, Resina)',
                            subtitle: 'Intervenciones clínicas y tratamientos activos',
                            value: 'TRATAMIENTO',
                            groupValue: _selectedType,
                            onChanged: (val) => setState(() => _selectedType = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Mantenimiento / Limpieza',
                            subtitle: 'Profilaxis y controles periódicos',
                            value: 'CONTROL',
                            groupValue: _selectedType,
                            onChanged: (val) => setState(() => _selectedType = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ==========================================
                    // SECCIÓN 2: ESTADO DE LA CITA (FIGMA O-019)
                    // ==========================================
                    _buildSectionHeader(
                      'Estado de Cita',
                      Icons.flag_outlined,
                      primaryColor,
                      textDark,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          _buildRadioOption(
                            title: 'Todos los estados',
                            subtitle: 'Mostrar citas activas y canceladas',
                            value: null,
                            groupValue: _selectedStatus,
                            onChanged: (val) => setState(() => _selectedStatus = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Confirmada',
                            subtitle: 'Asistencia validada por el paciente',
                            value: 'CONFIRMADA',
                            groupValue: _selectedStatus,
                            badgeColor: const Color(0xFFDCFCE7),
                            badgeTextColor: const Color(0xFF15803D),
                            onChanged: (val) => setState(() => _selectedStatus = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Programada',
                            subtitle: 'Cita en calendario pendiente de confirmación',
                            value: 'PROGRAMADA',
                            groupValue: _selectedStatus,
                            badgeColor: const Color(0xFFDBEAFE),
                            badgeTextColor: const Color(0xFF1D4ED8),
                            onChanged: (val) => setState(() => _selectedStatus = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Cancelada',
                            subtitle: 'Horarios cancelados o postergados',
                            value: 'CANCELADA',
                            groupValue: _selectedStatus,
                            badgeColor: const Color(0xFFFEE2E2),
                            badgeTextColor: const Color(0xFFDC2626),
                            onChanged: (val) => setState(() => _selectedStatus = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ==========================================
                    // SECCIÓN 3: BLOQUE HORARIO (FIGMA O-019)
                    // ==========================================
                    _buildSectionHeader(
                      'Bloque Horario',
                      Icons.schedule_outlined,
                      primaryColor,
                      textDark,
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        children: [
                          _buildRadioOption(
                            title: 'Todos los horarios',
                            subtitle: 'Jornada continua completa',
                            value: null,
                            groupValue: _selectedTimeBlock,
                            onChanged: (val) => setState(() => _selectedTimeBlock = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Mañana (08:00 – 12:00)',
                            subtitle: 'Turno matutino de atención',
                            value: 'MANANA',
                            groupValue: _selectedTimeBlock,
                            onChanged: (val) => setState(() => _selectedTimeBlock = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Tarde (12:00 – 17:00)',
                            subtitle: 'Turno vespertino central',
                            value: 'TARDE',
                            groupValue: _selectedTimeBlock,
                            onChanged: (val) => setState(() => _selectedTimeBlock = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                          _buildDivider(borderColor),
                          _buildRadioOption(
                            title: 'Noche (17:00 – 20:00)',
                            subtitle: 'Turno extendido nocturno',
                            value: 'NOCHE',
                            groupValue: _selectedTimeBlock,
                            onChanged: (val) => setState(() => _selectedTimeBlock = val),
                            primaryColor: primaryColor,
                            textDark: textDark,
                            textMuted: textMuted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),

            // ==========================================
            // BOTONES DE ACCIÓN (FIGMA O-019)
            // ==========================================
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: OutlinedButton(
                      key: const Key('o019_reset_button'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textDark,
                        side: BorderSide(color: borderColor),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _clearFilters,
                      child: const Text(
                        'Limpiar',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      key: const Key('o019_apply_filters_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _applyFilters,
                      child: const Text(
                        'Aplicar Filtros',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon, Color primary, Color textDark) {
    return Row(
      children: [
        Icon(icon, size: 18, color: primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
            color: primary,
          ),
        ),
      ],
    );
  }

  Widget _buildDivider(Color borderColor) {
    return Divider(height: 1, color: borderColor);
  }

  Widget _buildRadioOption({
    required String title,
    required String subtitle,
    required String? value,
    required String? groupValue,
    required ValueChanged<String?> onChanged,
    required Color primaryColor,
    required Color textDark,
    required Color textMuted,
    Color? badgeColor,
    Color? badgeTextColor,
  }) {
    final isSelected = value == groupValue;

    return InkWell(
      onTap: () => onChanged(value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? primaryColor : textMuted.withValues(alpha: 0.5),
                  width: 2,
                ),
              ),
              child: isSelected
                  ? Center(
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: primaryColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          color: textDark,
                        ),
                      ),
                      if (badgeColor != null && badgeTextColor != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: badgeColor,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: badgeTextColor,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
