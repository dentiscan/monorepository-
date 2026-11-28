import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/appointments/data/appointment_repository.dart';
import 'package:frontend/features/appointments/presentation/o015_clinic_schedules_screen.dart';
import 'package:frontend/features/registration/presentation/screens/o029_clinic_map_screen.dart';

/// Estructura de datos para el resumen de atención de la clínica.
class ClinicAttentionSummary {
  /// Línea principal: p.ej. 'Lunes a sábado · Horario variable' o 'Lunes a viernes · 08:00–18:00'
  final String primaryText;

  /// Línea secundaria opcional: p.ej. 'Promedio aprox.: 08:20–17:20'
  final String? secondaryText;

  /// Etiqueta de días calculada: p.ej. 'Lunes a sábado', 'Lunes a viernes', 'Lunes, miércoles, viernes y domingo'
  final String daysLabel;

  /// Indica si los horarios difieren entre días habilitados
  final bool isVariable;

  /// Rango de promedio calculado (p.ej. '08:20–17:20') si es variable
  final String? averageRange;

  const ClinicAttentionSummary({
    required this.primaryText,
    this.secondaryText,
    required this.daysLabel,
    this.isVariable = false,
    this.averageRange,
  });

  String get fullText => secondaryText != null ? '$primaryText ($secondaryText)' : primaryText;
}

/// Pantalla unificada de Configuración de Clínica (O-103) con dos secciones superiores:
/// 1. UBICACIÓN: Nombre real, dirección editable, resumen de atención y botón 'Seleccionar ubicación' (mapa OSM).
/// 2. HORARIOS: Pantalla oficial de Horarios de Atención (Lunes a Viernes, Fines de semana, Feriados y Excepciones).
/// Se eliminan estrictamente: 'Editar horario', 'Guardar configuración general' y 'Cancelar'.
class O103ClinicConfigScreen extends ConsumerStatefulWidget {
  final int initialTabIndex;
  final AppointmentRepository? repository;

  const O103ClinicConfigScreen({
    super.key,
    this.initialTabIndex = 0,
    this.repository,
  });

  /// Calcula dinámicamente el resumen de atención regular de la semana considerando todos los días habilitados.
  static ClinicAttentionSummary buildAttentionSummaryDetails(List<ClinicScheduleItem> schedules) {
    if (schedules.isEmpty) {
      return const ClinicAttentionSummary(
        primaryText: 'Sin horario de atención configurado',
        daysLabel: 'Sin horario',
      );
    }

    // Filtrar estrictamente solo los días habilitados (no cerrados)
    final openSchedules = schedules.where((s) => !s.isClosed).toList();

    if (openSchedules.isEmpty) {
      // Caso E: Todos los días deshabilitados
      return const ClinicAttentionSummary(
        primaryText: 'Sin horario de atención configurado',
        daysLabel: 'Sin horario',
      );
    }

    // Ordenar de lunes (1) a domingo (7)
    openSchedules.sort((a, b) => a.dayOfWeek.compareTo(b.dayOfWeek));

    // Obtener la lista ordenada de números de días habilitados únicos
    final List<int> days = [];
    for (final s in openSchedules) {
      if (!days.contains(s.dayOfWeek)) {
        days.add(s.dayOfWeek);
      }
    }

    // Formatear los nombres de los días según los Casos A, B, C, D o día único
    final daysLabel = _formatDaysLabel(days);

    // Comparar si todos los días habilitados tienen idéntico horario de apertura y cierre
    final firstOp = _normalizeTime(openSchedules.first.openingTime);
    final firstCl = _normalizeTime(openSchedules.first.closingTime);

    bool allSameHours = true;
    for (final s in openSchedules) {
      if (_normalizeTime(s.openingTime) != firstOp || _normalizeTime(s.closingTime) != firstCl) {
        allSameHours = false;
        break;
      }
    }

    if (allSameHours) {
      // Horarios homogéneos: [Días] · HH:mm–HH:mm (sin línea secundaria)
      final op = firstOp ?? '08:00';
      final cl = firstCl ?? '18:00';
      return ClinicAttentionSummary(
        primaryText: '$daysLabel · $op–$cl',
        secondaryText: null,
        daysLabel: daysLabel,
        isVariable: false,
      );
    } else {
      // Horarios variables: calcular promedios de apertura y cierre
      int totalOpenMinutes = 0;
      int totalCloseMinutes = 0;

      for (final s in openSchedules) {
        totalOpenMinutes += _timeToMinutes(s.openingTime, defaultHour: 8, defaultMinute: 0);
        totalCloseMinutes += _timeToMinutes(s.closingTime, defaultHour: 18, defaultMinute: 0);
      }

      final count = openSchedules.length;
      final avgOpenMin = (totalOpenMinutes / count).round();
      final avgCloseMin = (totalCloseMinutes / count).round();

      final avgOpenStr = _minutesToTime(avgOpenMin);
      final avgCloseStr = _minutesToTime(avgCloseMin);
      final avgRange = '$avgOpenStr–$avgCloseStr';

      return ClinicAttentionSummary(
        primaryText: '$daysLabel · Horario variable',
        secondaryText: 'Promedio aprox.: $avgRange',
        daysLabel: daysLabel,
        isVariable: true,
        averageRange: avgRange,
      );
    }
  }

  /// Método retrocompatible que devuelve la representación en texto del resumen.
  static String buildAttentionSummary(List<ClinicScheduleItem> schedules) {
    return buildAttentionSummaryDetails(schedules).primaryText;
  }

  static String _formatDaysLabel(List<int> days) {
    const Map<int, String> dayNames = {
      1: 'Lunes',
      2: 'Martes',
      3: 'Miércoles',
      4: 'Jueves',
      5: 'Viernes',
      6: 'Sábado',
      7: 'Domingo',
    };

    if (days.isEmpty) return 'Sin horario';
    if (days.length == 1) return dayNames[days[0]] ?? '';

    // Comprobar si los días forman una secuencia contigua
    bool isContiguous = true;
    for (int i = 0; i < days.length - 1; i++) {
      if (days[i + 1] != days[i] + 1) {
        isContiguous = false;
        break;
      }
    }

    if (isContiguous) {
      final startName = dayNames[days.first] ?? '';
      final endName = (dayNames[days.last] ?? '').toLowerCase();
      return '$startName a $endName';
    } else {
      // Días discontinuos
      if (days.length == 2) {
        final first = dayNames[days[0]] ?? '';
        final second = (dayNames[days[1]] ?? '').toLowerCase();
        return '$first y $second';
      } else {
        final buffer = StringBuffer();
        for (int i = 0; i < days.length; i++) {
          final name = (i == 0) ? (dayNames[days[i]] ?? '') : (dayNames[days[i]] ?? '').toLowerCase();
          if (i == 0) {
            buffer.write(name);
          } else if (i == days.length - 1) {
            buffer.write(' y $name');
          } else {
            buffer.write(', $name');
          }
        }
        return buffer.toString();
      }
    }
  }

  static String? _normalizeTime(String? time) {
    if (time == null || time.trim().isEmpty) return null;
    final parts = time.trim().split(':');
    if (parts.length >= 2) {
      final h = int.tryParse(parts[0]) ?? 0;
      final m = int.tryParse(parts[1]) ?? 0;
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
    }
    return time.trim();
  }

  static int _timeToMinutes(String? time, {required int defaultHour, required int defaultMinute}) {
    if (time == null || time.trim().isEmpty) {
      return defaultHour * 60 + defaultMinute;
    }
    final parts = time.trim().split(':');
    if (parts.length >= 2) {
      final h = int.tryParse(parts[0]) ?? defaultHour;
      final m = int.tryParse(parts[1]) ?? defaultMinute;
      return h * 60 + m;
    }
    return defaultHour * 60 + defaultMinute;
  }

  static String _minutesToTime(int minutes) {
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  @override
  ConsumerState<O103ClinicConfigScreen> createState() => _O103ClinicConfigScreenState();
}

class _O103ClinicConfigScreenState extends ConsumerState<O103ClinicConfigScreen> {
  late final AppointmentRepository _repository;

  int _selectedTabIndex = 0;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();

  String? _clinicId;
  String _clinicName = '';
  double _latitude = -9.9306;
  double _longitude = -76.2422;
  List<ClinicScheduleItem> _schedules = [];

  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedTabIndex = widget.initialTabIndex;
    _repository = widget.repository ?? AppointmentRepository();
    _loadClinicData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _loadClinicData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final clinic = await _repository.getMyClinic();
      if (!mounted) return;

      _clinicId = clinic.id;
      _clinicName = clinic.name;
      if (!silent) {
        _nameController.text = clinic.name;
        _addressController.text = clinic.address;
      }
      _latitude = clinic.latitude;
      _longitude = clinic.longitude;
      _schedules = clinic.schedules;

      setState(() {
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (!silent) {
          _errorMessage = 'No se pudo cargar la configuración de la clínica: $e';
        }
      });
    }
  }

  Future<void> _openSelectLocation() async {
    final currentAddress = _addressController.text.trim();

    // Abre el mapa reutilizado pasando el contexto de edición
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (ctx) => O029ClinicMapScreen(
          isEditMode: true,
          clinicId: _clinicId,
          clinicName: _clinicName.isNotEmpty ? _clinicName : _nameController.text.trim(),
          initialAddress: currentAddress,
          initialLatitude: _latitude,
          initialLongitude: _longitude,
          repository: _repository,
          onConfirmLocation: (lat, lng, addr) async {
            await _repository.updateMyClinicSettings(
              latitude: lat,
              longitude: lng,
              address: addr.isNotEmpty ? addr : currentAddress,
            );
          },
        ),
      ),
    );

    if (result != null && result['confirmed'] == true) {
      final double newLat = (result['latitude'] as num).toDouble();
      final double newLng = (result['longitude'] as num).toDouble();
      final String? newAddr = result['address'] as String?;

      if (!mounted) return;
      setState(() {
        _latitude = newLat;
        _longitude = newLng;
        if (newAddr != null && newAddr.trim().isNotEmpty) {
          _addressController.text = newAddr.trim();
        }
      });
      // Sincroniza desde el backend
      _loadClinicData();
    }
  }

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardColor = isDark ? AppColors.figmaDarkCard : Colors.white;
    const primaryBlue = Color(0xFF0284C7);
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final inputBg = isDark ? AppColors.figmaDarkInput : const Color(0xFFF8FAFC);
    final gpsBg = isDark ? const Color(0xFF0F2E22) : const Color(0xFFF0FDF4);
    final gpsBorder = isDark ? const Color(0xFF166534) : const Color(0xFFBBF7D0);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: cardColor,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12.0),
          child: Center(
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isDark ? AppColors.figmaDarkCard : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: IconButton(
                key: const Key('clinic_config_back_btn'),
                padding: EdgeInsets.zero,
                icon: Icon(Icons.arrow_back_ios_new, size: 15, color: textDark),
                onPressed: _handleBack,
              ),
            ),
          ),
        ),
        title: const Text(
          'Configurar clínica',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryBlue))
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, size: 48, color: Colors.red),
                        const SizedBox(height: 12),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: textDark, fontSize: 14),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadClinicData,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryBlue,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Reintentar'),
                        ),
                      ],
                    ),
                  ),
                )
              : SafeArea(
                  child: Column(
                    children: [
                      // Subtítulo y Selector Segmentado Superior
                      Container(
                        color: cardColor,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Ubicación y horario',
                              style: TextStyle(
                                fontSize: 14,
                                color: textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 12),
                            // Selector segmentado [Ubicación] [Horarios]
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: borderColor),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _buildSegmentButton(
                                      key: const Key('clinic_tab_location'),
                                      index: 0,
                                      icon: Icons.location_on_outlined,
                                      label: 'Ubicación',
                                      isSelected: _selectedTabIndex == 0,
                                      isDark: isDark,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: _buildSegmentButton(
                                      key: const Key('clinic_tab_schedules'),
                                      index: 1,
                                      icon: Icons.access_time_rounded,
                                      label: 'Horarios',
                                      isSelected: _selectedTabIndex == 1,
                                      isDark: isDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Contenido según el apartado seleccionado
                      Expanded(
                        child: _selectedTabIndex == 0
                            ? _buildLocationTab(
                                isDark: isDark,
                                cardColor: cardColor,
                                textDark: textDark,
                                textMuted: textMuted,
                                borderColor: borderColor,
                                inputBg: inputBg,
                                gpsBg: gpsBg,
                                gpsBorder: gpsBorder,
                                primaryBlue: primaryBlue,
                              )
                            : O015ClinicSchedulesScreen(
                                isEmbeddedInTabs: true,
                                repository: _repository,
                                onSchedulesSaved: () {
                                  _loadClinicData(silent: true);
                                },
                              ),
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildSegmentButton({
    required Key key,
    required int index,
    required IconData icon,
    required String label,
    required bool isSelected,
    required bool isDark,
  }) {
    return InkWell(
      key: key,
      onTap: () {
        setState(() {
          _selectedTabIndex = index;
        });
        if (index == 0) {
          _loadClinicData(silent: true);
        }
      },
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? AppColors.figmaDarkCard : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected
                  ? const Color(0xFF0284C7)
                  : (isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B)),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected
                    ? (isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A))
                    : (isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLocationTab({
    required bool isDark,
    required Color cardColor,
    required Color textDark,
    required Color textMuted,
    required Color borderColor,
    required Color inputBg,
    required Color gpsBg,
    required Color gpsBorder,
    required Color primaryBlue,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Main Card: Info
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: isDark ? Colors.black.withValues(alpha: 0.3) : const Color(0x06000000),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Nombre Field (Real clinic name from backend)
                Text(
                  'NOMBRE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: textMuted,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  key: const Key('clinic_name_container'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: inputBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.storefront_outlined, color: primaryBlue, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _clinicName.isNotEmpty ? _clinicName : 'Clínica Dental',
                          key: const Key('clinic_name_field'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: textDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Dirección Field (Editable to search on map)
                Text(
                  'DIRECCIÓN',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: textMuted,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const Key('clinic_address_field'),
                  controller: _addressController,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: textDark,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Ej. Jr. Dos de Mayo 123, Huánuco',
                    hintStyle: TextStyle(color: textMuted, fontSize: 14),
                    prefixIcon: Icon(Icons.location_on_outlined, color: primaryBlue, size: 20),
                    filled: true,
                    fillColor: inputBg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: borderColor),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: const BorderRadius.all(Radius.circular(12)),
                      borderSide: BorderSide(color: primaryBlue, width: 1.5),
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                // Atención Summary Box (Calculated dynamically)
                Text(
                  'ATENCIÓN',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: textMuted,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                Builder(
                  builder: (context) {
                    final attentionSummary = O103ClinicConfigScreen.buildAttentionSummaryDetails(_schedules);
                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: inputBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.access_time_rounded, color: primaryBlue, size: 20),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  attentionSummary.primaryText,
                                  key: const Key('clinic_schedule_summary_text'),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: textDark,
                                    height: 1.3,
                                  ),
                                ),
                                if (attentionSummary.secondaryText != null) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    attentionSummary.secondaryText!,
                                    key: const Key('clinic_schedule_average_text'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: textMuted,
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

                const SizedBox(height: 14),

                // GPS Preview Badge
                Container(
                  key: const Key('clinic_gps_badge'),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: gpsBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: gpsBorder),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.my_location_rounded, color: Color(0xFF16A34A), size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Coordenadas GPS: ${_latitude.toStringAsFixed(6)}, ${_longitude.toStringAsFixed(6)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF166534),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Primary Action: Seleccionar ubicación (Opens registration map)
          ElevatedButton.icon(
            key: const Key('select_location_button'),
            onPressed: _openSelectLocation,
            icon: const Icon(Icons.map_outlined, size: 20),
            label: const Text(
              'Seleccionar ubicación',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryBlue,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
