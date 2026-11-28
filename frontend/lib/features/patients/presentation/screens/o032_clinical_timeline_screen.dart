import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';
import '../../data/patient_record_repository.dart';

/// O-032 · Línea de Tiempo Clínica y Agrupación por Episodios (Figma Node ID: 1984:75028)
///
/// Presenta la historia cronológica del paciente agrupando acontecimientos en
/// episodios clínicos consolidados (Evaluaciones IA, Órdenes Clínicas, Radiografías,
/// Planes de Tratamiento, Presupuestos y Pagos), con trazabilidad de versiones
/// y navegación a las pantallas especializadas (O-033, O-034, O-035, O-027, O-012)
/// sin volcado de JSON en bruto.
class O032ClinicalTimelineScreen extends StatefulWidget {
  final String patientId;
  final PatientRecordRepository? repository;

  const O032ClinicalTimelineScreen({
    super.key,
    required this.patientId,
    this.repository,
  });

  @override
  State<O032ClinicalTimelineScreen> createState() =>
      _O032ClinicalTimelineScreenState();
}

class _ClinicalEpisode {
  final String episodeKey;
  final String eventType;
  final String title;
  final String description;
  final String? createdAt;
  final Map<String, dynamic> mainEvent;
  final List<Map<String, dynamic>> versions;
  final Map<String, dynamic> parsedDetails;

  _ClinicalEpisode({
    required this.episodeKey,
    required this.eventType,
    required this.title,
    required this.description,
    this.createdAt,
    required this.mainEvent,
    required this.versions,
    required this.parsedDetails,
  });
}

class _O032ClinicalTimelineScreenState
    extends State<O032ClinicalTimelineScreen> {
  late final PatientRecordRepository _repository;
  bool _isLoading = true;
  String? _errorMessage;
  List<dynamic> _allLoadedEvents = [];
  List<_ClinicalEpisode> _episodes = [];
  String _selectedFilter = 'ALL';

  final List<Map<String, String>> _filterOptions = [
    {'label': 'Todos', 'value': 'ALL'},
    {'label': 'Evaluación', 'value': 'EVALUATION'},
    {'label': 'Orden Clínica', 'value': 'CLINICAL_ORDER'},
    {'label': 'Radiografía', 'value': 'XRAY'},
    {'label': 'Plan', 'value': 'TREATMENT_PLAN'},
    {'label': 'Presupuesto', 'value': 'BUDGET_ACCEPTED'},
    {'label': 'Auditoría', 'value': 'AUDIT_TRAIL'},
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PatientRecordRepository();
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final list = await _repository.getPatientTimeline(widget.patientId);
      if (mounted) {
        setState(() {
          _allLoadedEvents = list;
          _episodes = _groupEventsIntoEpisodes(_allLoadedEvents, _selectedFilter);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  static Map<String, dynamic> _parseDetails(dynamic details) {
    if (details == null) return {};
    if (details is Map) return Map<String, dynamic>.from(details);
    if (details is String) {
      try {
        final decoded = jsonDecode(details);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return {};
  }

  List<_ClinicalEpisode> _groupEventsIntoEpisodes(List<dynamic> list, String filter) {
    if (filter == 'AUDIT_TRAIL') {
      final List<_ClinicalEpisode> auditList = [];
      for (final item in list) {
        if (item is! Map) continue;
        final ev = Map<String, dynamic>.from(item);
        final eventType = (ev['event_type'] ?? 'AUDIT').toString().toUpperCase();
        final details = _parseDetails(ev['details_json']);
        auditList.add(
          _ClinicalEpisode(
            episodeKey: 'AUDIT_${ev['id'] ?? DateTime.now().microsecondsSinceEpoch}',
            eventType: eventType,
            title: ev['title'] ?? 'Registro de Auditoría',
            description: ev['description'] ?? 'Detalle registrado en el sistema.',
            createdAt: ev['created_at']?.toString(),
            mainEvent: ev,
            versions: [ev],
            parsedDetails: details,
          ),
        );
      }
      auditList.sort((a, b) {
        final da = DateTime.tryParse(a.createdAt ?? '') ?? DateTime(2000);
        final db = DateTime.tryParse(b.createdAt ?? '') ?? DateTime(2000);
        return db.compareTo(da);
      });
      return auditList;
    }

    final List<Map<String, dynamic>> evalEvents = [];
    final List<Map<String, dynamic>> orderEvents = [];
    final List<Map<String, dynamic>> xrayEvents = [];
    final List<Map<String, dynamic>> planEvents = [];
    final List<Map<String, dynamic>> budgetEvents = [];

    for (final item in list) {
      if (item is! Map) continue;
      final ev = Map<String, dynamic>.from(item);
      final rawType = (ev['event_type'] ?? 'OTHER').toString().toUpperCase();
      final title = (ev['title'] ?? '').toString().toLowerCase();

      if (rawType == 'EVALUATION' || rawType.contains('INTRAORAL') || title.contains('triaje') || title.contains('intraoral') || title.contains('evaluación preliminar')) {
        evalEvents.add(ev);
      } else if (rawType == 'CLINICAL_ORDER' || rawType == 'ORDER' || title.contains('orden clínica') || title.contains('orden de radiografía')) {
        orderEvents.add(ev);
      } else if (rawType == 'XRAY' || rawType == 'RADIOGRAPH' || title.contains('radiografía') || title.contains('panorámica')) {
        xrayEvents.add(ev);
      } else if (rawType == 'TREATMENT_PLAN' || rawType == 'BUDGET_SENT' || title.contains('plan de tratamiento') || title.contains('plan clínico')) {
        planEvents.add(ev);
      } else if (rawType == 'BUDGET_APPROVED' || rawType == 'BUDGET' || title.contains('presupuesto') || title.contains('aprobado') || title.contains('aceptado')) {
        budgetEvents.add(ev);
      }
    }

    void sortDesc(List<Map<String, dynamic>> items) {
      items.sort((a, b) {
        final da =
            DateTime.tryParse(a['created_at']?.toString() ?? '') ??
            DateTime(2000);
        final db =
            DateTime.tryParse(b['created_at']?.toString() ?? '') ??
            DateTime(2000);
        return db.compareTo(da);
      });
    }

    sortDesc(evalEvents);
    sortDesc(orderEvents);
    sortDesc(xrayEvents);
    sortDesc(planEvents);
    sortDesc(budgetEvents);

    final List<_ClinicalEpisode> episodes = [];

    // Categoría E: Presupuesto Final Aceptado -> O-037
    if (budgetEvents.isNotEmpty && (filter == 'ALL' || filter == 'BUDGET_ACCEPTED')) {
      final main = budgetEvents.first;
      final parsed = _parseDetails(main['details_json']);
      episodes.add(
        _ClinicalEpisode(
          episodeKey: 'EPISODE_BUDGET_ACCEPTED',
          eventType: 'BUDGET_ACCEPTED',
          title: main['title'] ?? 'Presupuesto Final Aceptado',
          description: main['description'] ?? 'Presupuesto formal aprobado por el paciente con modalidad de pago y cuotas.',
          createdAt: main['created_at']?.toString(),
          mainEvent: main,
          versions: budgetEvents,
          parsedDetails: parsed,
        ),
      );
    }

    // Categoría D: Plan de Tratamiento Generado -> O-036
    if (planEvents.isNotEmpty && (filter == 'ALL' || filter == 'TREATMENT_PLAN')) {
      final main = planEvents.first;
      final parsed = _parseDetails(main['details_json']);
      episodes.add(
        _ClinicalEpisode(
          episodeKey: 'EPISODE_TREATMENT_PLAN',
          eventType: 'TREATMENT_PLAN',
          title: main['title'] ?? 'Plan de Tratamiento Generado',
          description: main['description'] ?? 'Plan de tratamiento integral validado clínicamente con matriz FDI.',
          createdAt: main['created_at']?.toString(),
          mainEvent: main,
          versions: planEvents,
          parsedDetails: parsed,
        ),
      );
    }

    // Categoría C: Recepción de Radiografías -> O-035 / O-163
    if (xrayEvents.isNotEmpty && (filter == 'ALL' || filter == 'XRAY')) {
      final main = xrayEvents.first;
      final parsed = _parseDetails(main['details_json']);
      episodes.add(
        _ClinicalEpisode(
          episodeKey: 'EPISODE_XRAY',
          eventType: 'XRAY',
          title: main['title'] ?? 'Recepción de Radiografías',
          description: main['description'] ?? 'Estudio radiográfico panorámico digital procesado con análisis de IA.',
          createdAt: main['created_at']?.toString(),
          mainEvent: main,
          versions: xrayEvents,
          parsedDetails: parsed,
        ),
      );
    }

    // Categoría B: Emisión de Orden Clínica -> O-034
    if (orderEvents.isNotEmpty && (filter == 'ALL' || filter == 'CLINICAL_ORDER')) {
      final main = orderEvents.first;
      final parsed = _parseDetails(main['details_json']);
      episodes.add(
        _ClinicalEpisode(
          episodeKey: 'EPISODE_CLINICAL_ORDER',
          eventType: 'CLINICAL_ORDER',
          title: main['title'] ?? 'Emisión de Orden Clínica',
          description: main['description'] ?? 'Orden formal para estudio radiográfico emitida por el odontólogo.',
          createdAt: main['created_at']?.toString(),
          mainEvent: main,
          versions: orderEvents,
          parsedDetails: parsed,
        ),
      );
    }

    // Categoría A: Evaluación Preliminar IA (Triaje) -> O-033
    if (evalEvents.isNotEmpty && (filter == 'ALL' || filter == 'EVALUATION')) {
      final main = evalEvents.first;
      final parsed = _parseDetails(main['details_json']);
      episodes.add(
        _ClinicalEpisode(
          episodeKey: 'EPISODE_EVALUATION',
          eventType: 'EVALUATION',
          title: main['title'] ?? 'Evaluación Preliminar IA (Triaje)',
          description: main['description'] ?? 'Triaje fotográfico intraoral analizado por visión artificial para cribado preventivo.',
          createdAt: main['created_at']?.toString(),
          mainEvent: main,
          versions: evalEvents,
          parsedDetails: parsed,
        ),
      );
    }

    episodes.sort((a, b) {
      final da = DateTime.tryParse(a.createdAt ?? '') ?? DateTime(2000);
      final db = DateTime.tryParse(b.createdAt ?? '') ?? DateTime(2000);
      return db.compareTo(da);
    });

    return episodes;
  }

  void _onFilterChanged(String val) {
    setState(() {
      _selectedFilter = val;
      _episodes = _groupEventsIntoEpisodes(_allLoadedEvents, val);
    });
  }

  Future<void> _showAddEventDialog() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String selectedType = 'EVALUATION';
    final isDark = AppColors.isDark(context);
    final dialogBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark
        ? AppColors.figmaDarkTextPrimary
        : const Color(0xFF0F172A);
    final textSecondary = isDark
        ? AppColors.figmaDarkTextSecondary
        : const Color(0xFF64748B);
    final borderCol = isDark ? Colors.white24 : Colors.black12;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: dialogBg,
              title: Text(
                'Nuevo Evento Clínico',
                style: TextStyle(color: textPrimary, fontSize: 16),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      dropdownColor: dialogBg,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Tipo de Evento',
                        labelStyle: TextStyle(color: textSecondary),
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: borderCol),
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'EVALUATION',
                          child: Text('Evaluación Preliminar'),
                        ),
                        DropdownMenuItem(
                          value: 'CLINICAL_ORDER',
                          child: Text('Orden Clínica'),
                        ),
                        DropdownMenuItem(
                          value: 'XRAY',
                          child: Text('Radiografía'),
                        ),
                        DropdownMenuItem(
                          value: 'TREATMENT_PLAN',
                          child: Text('Plan de Tratamiento'),
                        ),
                        DropdownMenuItem(
                          value: 'BUDGET',
                          child: Text('Presupuesto'),
                        ),
                        DropdownMenuItem(
                          value: 'PAYMENT',
                          child: Text('Pago Registrado'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null)
                          setDialogState(() => selectedType = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Título del Evento',
                        labelStyle: TextStyle(color: textSecondary),
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: borderCol),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descCtrl,
                      maxLines: 3,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Descripción / Hallazgo',
                        labelStyle: TextStyle(color: textSecondary),
                        enabledBorder: UnderlineInputBorder(
                          borderSide: BorderSide(color: borderCol),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(
                    'Cancelar',
                    style: TextStyle(color: textSecondary),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF007A8C),
                  ),
                  onPressed: () {
                    if (titleCtrl.text.trim().isNotEmpty &&
                        descCtrl.text.trim().isNotEmpty) {
                      Navigator.of(ctx).pop(true);
                    }
                  },
                  child: const Text(
                    'Guardar',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == true) {
      try {
        await _repository.createTimelineEvent(
          widget.patientId,
          eventType: selectedType,
          title: titleCtrl.text.trim(),
          description: descCtrl.text.trim(),
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Evento incorporado a la línea de tiempo.'),
            ),
          );
          _loadEvents();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error: $e'),
              backgroundColor: Colors.redAccent,
            ),
          );
        }
      }
    }
  }

  void _navigateToSpecializedScreen(
    String eventType,
    Map<String, dynamic> details,
    String? title,
  ) {
    final type = eventType.toUpperCase();
    final isIntraoral =
        title?.toLowerCase().contains('intraoral') == true ||
        title?.toLowerCase().contains('fotográfica') == true ||
        title?.toLowerCase().contains('triaje') == true;

    if (type == 'EVALUATION' || isIntraoral) {
      final evalId = details['evaluation_id'] ?? details['analysis_id'] ?? details['id'] ?? 'EVAL-001';
      context.push('/patients/${widget.patientId}/evaluations/$evalId');
    } else if (type == 'CLINICAL_ORDER') {
      final orderId =
          details['order_id'] ??
          details['order_number'] ??
          details['id'] ??
          'ORD-001';
      context.push('/patients/${widget.patientId}/orders/$orderId');
    } else if (type == 'XRAY' || type == 'RADIOGRAPH') {
      final radId =
          details['radiograph_id'] ??
          details['analysis_id'] ??
          details['id'] ??
          'RAD-001';
      context.push(
        '/patients/${widget.patientId}/radiographs-reception?radiograph_id=$radId',
      );
    } else if (type == 'TREATMENT_PLAN' || type == 'BUDGET_SENT' || title?.toLowerCase().contains('plan') == true) {
      final planId = details['plan_id'] ?? details['id'] ?? 'PLAN-2026-001';
      context.push('/patients/${widget.patientId}/plans/$planId');
    } else if (type == 'BUDGET' || type == 'BUDGET_ACCEPTED' || type == 'BUDGET_APPROVED' || title?.toLowerCase().contains('presupuesto') == true) {
      final budgetId = details['budget_id'] ?? details['budget_number'] ?? details['id'] ?? 'BUDGET-APPROVED-001';
      context.push('/patients/${widget.patientId}/accepted-budgets/$budgetId');
    } else if (type.contains('APPOINTMENT')) {
      context.push('/appointments?patient_id=${widget.patientId}');
    } else {
      context.push('/patients/${widget.patientId}');
    }
  }

  void _showEventDetail(
    Map<String, dynamic> ev, {
    List<Map<String, dynamic>>? versions,
    String? episodeType,
  }) {
    final isDark = AppColors.isDark(context);
    final sheetBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark
        ? AppColors.figmaDarkTextPrimary
        : const Color(0xFF0F172A);
    final textSecondary = isDark
        ? AppColors.figmaDarkTextSecondary
        : const Color(0xFF64748B);
    final dividerCol = isDark
        ? AppColors.figmaDarkBorder
        : const Color(0xFFE2E8F0);
    const primaryColor = Color(0xFF007A8C);

    final eventType = (episodeType ?? ev['event_type'] ?? 'OTHER').toString().toUpperCase();
    final details = _parseDetails(ev['details_json']);
    final dateStr = ev['created_at'] != null
        ? ev['created_at']
              .toString()
              .replaceAll('T', ' ')
              .substring(
                0,
                ev['created_at'].toString().length >= 16
                    ? 16
                    : ev['created_at'].toString().length,
              )
        : 'N/A';
    final title = ev['title'] ?? 'Detalle del Evento';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: sheetBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: ListView(
                controller: scrollController,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: textSecondary.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        _getEventIcon(eventType),
                        color: primaryColor,
                        size: 24,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Fecha: $dateStr',
                    style: TextStyle(color: textSecondary, fontSize: 13),
                  ),
                  Divider(color: dividerCol, height: 24),

                  // Descripción Clínica
                  Text(
                    'Descripción Clínica:',
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ev['description'] ?? 'Sin descripción.',
                    style: TextStyle(color: textPrimary, fontSize: 14),
                  ),

                  // Campos estructurados (Elimina JSON en bruto)
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Información Clínica Registrada:',
                      style: TextStyle(
                        color: textSecondary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E293B)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: dividerCol),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (details['status'] != null)
                            _buildStructuredField(
                              'Estado del Proceso',
                              details['status'].toString(),
                              textPrimary,
                              textSecondary,
                            ),
                          if (details['cost'] != null ||
                              details['amount'] != null)
                            _buildStructuredField(
                              'Arancel / Costo',
                              'S/. ${(details['cost'] ?? details['amount'] as num?)?.toStringAsFixed(2) ?? details['cost'] ?? details['amount']}',
                              textPrimary,
                              textSecondary,
                            ),
                          if (details['order_number'] != null)
                            _buildStructuredField(
                              'Número de Orden',
                              details['order_number'].toString(),
                              textPrimary,
                              textSecondary,
                            ),
                          if (details['receipt_number'] != null)
                            _buildStructuredField(
                              'Comprobante / Recibo',
                              details['receipt_number'].toString(),
                              textPrimary,
                              textSecondary,
                            ),
                          if (details['teeth'] != null)
                            _buildStructuredField(
                              'Piezas Dentales',
                              details['teeth'].toString(),
                              textPrimary,
                              textSecondary,
                            ),
                          if (details['procedure'] != null)
                            _buildStructuredField(
                              'Procedimiento',
                              details['procedure'].toString(),
                              textPrimary,
                              textSecondary,
                            ),
                        ],
                      ),
                    ),
                  ],

                  // Botón de navegación a pantalla especializada (Inmediatamente visible y accesible)
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      icon: const Icon(Icons.open_in_new, color: Colors.white, size: 18),
                      label: Text(
                        _getDestinationButtonLabel(eventType),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _navigateToSpecializedScreen(eventType, details, title);
                      },
                    ),
                  ),

                  // Historial de versiones del episodio si existen múltiples actualizaciones
                  if (versions != null && versions.length > 1) ...[
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Trazabilidad Histórica (${versions.length} registros):',
                          style: TextStyle(color: textSecondary, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        if (versions.length > 5)
                          Text(
                            'Últimas 5',
                            style: TextStyle(color: primaryColor, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...versions.take(5).map((ver) {
                      final vDate = ver['created_at'] != null
                          ? ver['created_at']
                                .toString()
                                .replaceAll('T', ' ')
                                .substring(0, 16)
                          : '';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                ver['description'] ??
                                    ver['title'] ??
                                    'Actualización',
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            Text(
                              vDate,
                              style: TextStyle(
                                color: textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],

                  const SizedBox(height: 14),

                  // Botón Cerrar
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: dividerCol),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(
                        'Cerrar',
                        style: TextStyle(color: textSecondary),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStructuredField(
    String label,
    String value,
    Color textPrimary,
    Color textSecondary,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: textSecondary, fontSize: 12)),
          Text(
            value,
            style: TextStyle(
              color: textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  String _getDestinationButtonLabel(String eventType) {
    switch (eventType.toUpperCase()) {
      case 'EVALUATION':
        return 'Abrir Evaluación Intraoral (O-033)';
      case 'CLINICAL_ORDER':
        return 'Abrir Orden Clínica (O-034)';
      case 'XRAY':
      case 'RADIOGRAPH':
        return 'Abrir Recepción de Radiografías (O-035)';
      case 'TREATMENT_PLAN':
      case 'BUDGET_SENT':
        return 'Abrir Plan de Tratamiento (O-036)';
      case 'BUDGET':
      case 'BUDGET_ACCEPTED':
      case 'BUDGET_APPROVED':
        return 'Abrir Presupuesto Final Aceptado (O-037)';
      case 'APPOINTMENT':
      case 'APPOINTMENT_CONFIRMED':
      case 'APPOINTMENT_CANCELLED':
        return 'Ver Agenda de Citas';
      case 'PAYMENT':
        return 'Consultar Comprobante de Pago';
      default:
        return 'Ver Detalle en Expediente';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    const primaryColor = Color(0xFF007A8C);
    final bg = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark
        ? AppColors.figmaDarkBorder
        : const Color(0xFFE2E8F0);
    final textPrimary = isDark
        ? AppColors.figmaDarkTextPrimary
        : const Color(0xFF0F172A);
    final textSecondary = isDark
        ? AppColors.figmaDarkTextSecondary
        : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          key: const Key('o032_back_button'),
          icon: Icon(Icons.arrow_back, color: textPrimary),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patients/${widget.patientId}');
            }
          },
        ),
        title: Text(
          'Línea de Tiempo Clínica',
          style: TextStyle(
            color: textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: textSecondary),
            onPressed: _loadEvents,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddEventDialog,
        backgroundColor: primaryColor,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text(
          'Nuevo Evento',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
      ),
      body: Column(
        children: [
          // Barra horizontal de Filtros
          Container(
            height: 52,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: cardBg,
              border: Border(bottom: BorderSide(color: surfaceBorder)),
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _filterOptions.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final opt = _filterOptions[index];
                final isSelected = opt['value'] == _selectedFilter;
                return ChoiceChip(
                  label: Text(
                    opt['label']!,
                    style: TextStyle(
                      color: isSelected ? Colors.white : textSecondary,
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                  selected: isSelected,
                  selectedColor: primaryColor,
                  backgroundColor: bg,
                  side: BorderSide(
                    color: isSelected ? primaryColor : surfaceBorder,
                  ),
                  onSelected: (selected) {
                    if (selected) _onFilterChanged(opt['value']!);
                  },
                );
              },
            ),
          ),

          // Lista de Episodios Clínicos Consolidados
          Expanded(
            child: _buildTimelineContent(
              primaryColor,
              bg,
              cardBg,
              surfaceBorder,
              textPrimary,
              textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineContent(
    Color primaryColor,
    Color bg,
    Color cardBg,
    Color surfaceBorder,
    Color textPrimary,
    Color textSecondary,
  ) {
    if (_isLoading) {
      return Center(child: CircularProgressIndicator(color: primaryColor));
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.amber),
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: textSecondary),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                onPressed: _loadEvents,
                child: const Text(
                  'Reintentar',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_episodes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.history_toggle_off,
                size: 54,
                color: textSecondary.withValues(alpha: 0.3),
              ),
              const SizedBox(height: 14),
              Text(
                'Sin eventos en esta categoría',
                style: TextStyle(
                  color: textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Usa el botón "+ Nuevo Evento" para registrar una acción en el expediente.',
                textAlign: TextAlign.center,
                style: TextStyle(color: textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadEvents,
      color: primaryColor,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        itemCount: _episodes.length,
        itemBuilder: (context, index) {
          final episode = _episodes[index];
          final dateStr = episode.createdAt != null
              ? episode.createdAt!
                    .replaceAll('T', ' ')
                    .substring(
                      0,
                      episode.createdAt!.length >= 16
                          ? 16
                          : episode.createdAt!.length,
                    )
              : '';

          return InkWell(
            onTap: () =>
                _showEventDetail(episode.mainEvent, versions: episode.versions, episodeType: episode.eventType),
            borderRadius: BorderRadius.circular(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Línea e Icono de Nodo del Timeline
                Column(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                        border: Border.all(color: primaryColor, width: 2),
                      ),
                      child: Icon(
                        _getEventIcon(episode.eventType),
                        color: primaryColor,
                        size: 18,
                      ),
                    ),
                    if (index < _episodes.length - 1)
                      Container(width: 2, height: 70, color: surfaceBorder),
                  ],
                ),
                const SizedBox(width: 14),
                // Tarjeta del Episodio Clínico
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: surfaceBorder),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                episode.title,
                                style: TextStyle(
                                  color: textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Text(
                              dateStr,
                              style: TextStyle(
                                color: textSecondary.withValues(alpha: 0.7),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                        if (episode.versions.length > 1) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: primaryColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${episode.versions.length} actualizaciones en este episodio',
                              style: TextStyle(
                                color: primaryColor,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          episode.description,
                          style: TextStyle(color: textSecondary, fontSize: 13),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _getCategoryLabel(episode.eventType),
                              style: TextStyle(
                                color: textSecondary.withValues(alpha: 0.8),
                                fontSize: 11,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                            Row(
                              children: [
                                Text(
                                  'Ver detalle →',
                                  style: TextStyle(
                                    color: primaryColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _getCategoryLabel(String type) {
    switch (type.toUpperCase()) {
      case 'EVALUATION':
        return 'A · Evaluación Preliminar IA (Triaje)';
      case 'CLINICAL_ORDER':
        return 'B · Emisión de Orden Clínica';
      case 'XRAY':
      case 'RADIOGRAPH':
        return 'C · Recepción de Radiografías';
      case 'TREATMENT_PLAN':
        return 'D · Plan de Tratamiento Generado';
      case 'BUDGET':
      case 'BUDGET_ACCEPTED':
      case 'BUDGET_APPROVED':
        return 'E · Presupuesto Final Aceptado';
      case 'APPOINTMENT':
      case 'APPOINTMENT_CONFIRMED':
      case 'APPOINTMENT_CANCELLED':
        return 'Registro de Cita';
      case 'PAYMENT':
        return 'Transacción de Pago';
      default:
        return 'Registro de Auditoría';
    }
  }

  IconData _getEventIcon(String? type) {
    switch (type?.toUpperCase()) {
      case 'EVALUATION':
        return Icons.search;
      case 'CLINICAL_ORDER':
        return Icons.description_outlined;
      case 'XRAY':
      case 'RADIOGRAPH':
        return Icons.photo_size_select_actual_outlined;
      case 'TREATMENT_PLAN':
        return Icons.medical_services_outlined;
      case 'BUDGET':
        return Icons.request_quote_outlined;
      case 'PAYMENT':
        return Icons.payments_outlined;
      default:
        return Icons.event_note_outlined;
    }
  }
}
