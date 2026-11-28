import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';

/// Resultado estructurado de filtros aplicados en O-014
class DashboardFilterResult {
  final String priority;
  final Set<String> planStates;
  final String timeRange;

  const DashboardFilterResult({
    required this.priority,
    required this.planStates,
    required this.timeRange,
  });
}

/// Pantalla Completa de Filtros de Búsqueda para el Dashboard Clínico (O-014 · Figma EXPORTACIONES)
class O014SearchFiltersScreen extends StatefulWidget {
  final String initialPriority;
  final Set<String> initialPlanStates;
  final String initialTimeRange;

  const O014SearchFiltersScreen({
    super.key,
    this.initialPriority = 'ALL',
    this.initialPlanStates = const {},
    this.initialTimeRange = 'ALL',
  });

  @override
  State<O014SearchFiltersScreen> createState() => _O014SearchFiltersScreenState();
}

class _O014SearchFiltersScreenState extends State<O014SearchFiltersScreen> {
  late String _priority;
  late Set<String> _planStates;
  late String _timeRange;

  @override
  void initState() {
    super.initState();
    _priority = widget.initialPriority;
    _planStates = Set<String>.from(widget.initialPlanStates);
    _timeRange = widget.initialTimeRange;
  }

  void _resetFilters() {
    setState(() {
      _priority = 'ALL';
      _planStates.clear();
      _timeRange = 'ALL';
    });
  }

  int get _activeFiltersCount {
    int count = 0;
    if (_priority != 'ALL') count++;
    count += _planStates.length;
    if (_timeRange != 'ALL') count++;
    return count;
  }

  void _applyAndPop() {
    Navigator.of(context).pop(
      DashboardFilterResult(
        priority: _priority,
        planStates: _planStates,
        timeRange: _timeRange,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;

    final activeCount = _activeFiltersCount;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          key: const Key('o014_back_button'),
          icon: Icon(
            Icons.arrow_back_ios_new,
            size: 20,
            color: textPrimary,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Filtros de Búsqueda',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
        ),
        centerTitle: false,
        actions: [
          TextButton(
            key: const Key('o014_reset_button'),
            onPressed: _resetFilters,
            child: const Text(
              'Restablecer',
              style: TextStyle(
                color: AppColors.primaryBlue,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(
            color: surfaceBorder,
            height: 1.0,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ==========================================================
                    // SECCIÓN 1: PRIORIDAD (Tarjetas horizontales ancho completo)
                    // ==========================================================
                    _buildSectionHeader('PRIORIDAD', textSecondary),
                    const SizedBox(height: 10),
                    _buildPriorityCard(
                      keyName: 'ALL',
                      title: 'Todos',
                      subtitle: 'Mostrar todos los pacientes',
                      badgeColor: Colors.grey,
                      cardBg: cardBg,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      surfaceBorder: surfaceBorder,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 10),
                    _buildPriorityCard(
                      keyName: 'HIGH',
                      title: 'Alta Prioridad (Crítico)',
                      subtitle: 'Confirmación de Diagnóstico',
                      badgeColor: const Color(0xFFEF4444),
                      cardBg: cardBg,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      surfaceBorder: surfaceBorder,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 10),
                    _buildPriorityCard(
                      keyName: 'MEDIUM',
                      title: 'Prioridad Media',
                      subtitle: 'Radiografía Pendiente, Pre-evaluado',
                      badgeColor: const Color(0xFFF59E0B),
                      cardBg: cardBg,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      surfaceBorder: surfaceBorder,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 10),
                    _buildPriorityCard(
                      keyName: 'LOW_STABLE',
                      title: 'Estable / Revisión',
                      subtitle: 'Tratamiento Aceptado, Procesos activos',
                      badgeColor: const Color(0xFF10B981),
                      cardBg: cardBg,
                      textPrimary: textPrimary,
                      textSecondary: textSecondary,
                      surfaceBorder: surfaceBorder,
                      isDark: isDark,
                    ),

                    const SizedBox(height: 28),

                    // ==========================================================
                    // SECCIÓN 2: ESTADO DEL PLAN (Cuadrícula 2 columnas, 4 opciones)
                    // ==========================================================
                    _buildSectionHeader('ESTADO DEL PLAN', textSecondary),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildPlanGridCard(
                            keyName: 'POR_REVISAR',
                            title: 'Por Revisar',
                            subtitle: 'Confirmación Dx, Rx Pendiente',
                            icon: Icons.assignment_late_outlined,
                            cardBg: cardBg,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            surfaceBorder: surfaceBorder,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildPlanGridCard(
                            keyName: 'PRE_EVALUADOS',
                            title: 'Pre-Evaluados',
                            subtitle: 'Pre-evaluado por IA',
                            icon: Icons.smart_toy_outlined,
                            cardBg: cardBg,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            surfaceBorder: surfaceBorder,
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildPlanGridCard(
                            keyName: 'PLANES_ENVIADOS',
                            title: 'Planes Enviados',
                            subtitle: 'Plan Enviado, Orden Enviada',
                            icon: Icons.send_outlined,
                            cardBg: cardBg,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            surfaceBorder: surfaceBorder,
                            isDark: isDark,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildPlanGridCard(
                            keyName: 'CONFIRMADOS',
                            title: 'Confirmados',
                            subtitle: 'Tratamiento Aceptado, Analizando Rx',
                            icon: Icons.check_circle_outline,
                            cardBg: cardBg,
                            textPrimary: textPrimary,
                            textSecondary: textSecondary,
                            surfaceBorder: surfaceBorder,
                            isDark: isDark,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 28),

                    // ==========================================================
                    // SECCIÓN 3: INGRESO DE PACIENTE (Chips compactos)
                    // ==========================================================
                    _buildSectionHeader('INGRESO DE PACIENTE', textSecondary),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 10,
                      children: [
                        _buildTimeChip('TODAY', 'Hoy', cardBg, textPrimary, textSecondary, surfaceBorder, isDark),
                        _buildTimeChip('LAST_WEEK', 'Última Semana', cardBg, textPrimary, textSecondary, surfaceBorder, isDark),
                        _buildTimeChip('LAST_MONTH', 'Último Mes', cardBg, textPrimary, textSecondary, surfaceBorder, isDark),
                        _buildTimeChip('LAST_3_MONTHS', 'Últimos 3 Meses', cardBg, textPrimary, textSecondary, surfaceBorder, isDark),
                        _buildTimeChip('ALL', 'Todo', cardBg, textPrimary, textSecondary, surfaceBorder, isDark),
                      ],
                    ),

                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),

            // ==========================================================
            // BOTÓN INFERIOR FIJO: Aplicar filtros
            // ==========================================================
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(
                  top: BorderSide(color: surfaceBorder, width: 1.0),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  key: const Key('o014_apply_filters_button'),
                  onPressed: _applyAndPop,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    activeCount > 0
                        ? 'Aplicar ($activeCount) filtros'
                        : 'Aplicar filtros',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, Color textSecondary) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        color: textSecondary,
      ),
    );
  }

  Widget _buildPriorityCard({
    required String keyName,
    required String title,
    required String subtitle,
    required Color badgeColor,
    required Color cardBg,
    required Color textPrimary,
    required Color textSecondary,
    required Color surfaceBorder,
    required bool isDark,
  }) {
    final isSelected = _priority == keyName;

    return InkWell(
      key: Key('o014_priority_$keyName'),
      onTap: () => setState(() => _priority = keyName),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF6FF))
              : cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.primaryBlue : surfaceBorder,
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primaryBlue.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  )
                ]
              : null,
        ),
        child: Row(
          children: [
            // Radio Indicator
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected ? AppColors.primaryBlue : Colors.transparent,
                border: Border.all(
                  color: isSelected ? AppColors.primaryBlue : surfaceBorder,
                  width: 2.0,
                ),
              ),
              child: isSelected
                  ? const Center(
                      child: Icon(Icons.check, size: 14, color: Colors.white),
                    )
                  : null,
            ),
            const SizedBox(width: 14),

            // Title and Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                      if (keyName != 'ALL') ...[
                        const SizedBox(width: 8),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: badgeColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: textSecondary,
                      fontWeight: FontWeight.normal,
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

  Widget _buildPlanGridCard({
    required String keyName,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color cardBg,
    required Color textPrimary,
    required Color textSecondary,
    required Color surfaceBorder,
    required bool isDark,
  }) {
    final isSelected = _planStates.contains(keyName);

    return InkWell(
      key: Key('o014_plan_$keyName'),
      onTap: () {
        setState(() {
          if (isSelected) {
            _planStates.remove(keyName);
          } else {
            _planStates.add(keyName);
          }
        });
      },
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFEFF6FF))
              : cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? AppColors.primaryBlue : surfaceBorder,
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppColors.primaryBlue.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  )
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primaryBlue.withValues(alpha: 0.15)
                        : (isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: isSelected ? AppColors.primaryBlue : textSecondary,
                  ),
                ),
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primaryBlue : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected ? AppColors.primaryBlue : surfaceBorder,
                      width: 1.5,
                    ),
                  ),
                  child: isSelected
                      ? const Center(
                          child: Icon(Icons.check, size: 14, color: Colors.white),
                        )
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 11,
                color: textSecondary,
                height: 1.25,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeChip(
    String keyName,
    String label,
    Color cardBg,
    Color textPrimary,
    Color textSecondary,
    Color surfaceBorder,
    bool isDark,
  ) {
    final isSelected = _timeRange == keyName;

    return InkWell(
      key: Key('o014_time_$keyName'),
      onTap: () => setState(() => _timeRange = keyName),
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF1E3A5F) : AppColors.primaryBlueLight)
              : cardBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? AppColors.primaryBlue : surfaceBorder,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected
                ? (isDark ? const Color(0xFF60A5FA) : AppColors.primaryBlue)
                : textPrimary,
          ),
        ),
      ),
    );
  }
}
