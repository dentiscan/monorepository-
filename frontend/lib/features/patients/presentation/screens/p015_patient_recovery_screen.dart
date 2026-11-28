import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../communications/presentation/p074_treatment_plan_document_screen.dart';
import '../../../dashboard_patient/data/patient_dashboard_repository.dart';
import '../../../radiographs/utils/dental_spanish_nomenclature.dart';
import '../../data/budget_repository.dart';

/// Niveles de severidad clínica validados por el odontólogo para DentiScan
enum ToothSeverity { none, d1, d2, d3, d4 }

/// Información clínica consolidada por pieza dental
class ToothClinicalData {
  final int fdi;
  final String anatomicalName;
  ToothSeverity severity;
  final List<Map<String, dynamic>> activeFindings;
  final List<Map<String, dynamic>> discardedFindings;
  final List<Map<String, dynamic>> treatments;

  ToothClinicalData({
    required this.fdi,
    required this.anatomicalName,
    this.severity = ToothSeverity.none,
    List<Map<String, dynamic>>? activeFindings,
    List<Map<String, dynamic>>? discardedFindings,
    List<Map<String, dynamic>>? treatments,
  })  : activeFindings = activeFindings ?? [],
        discardedFindings = discardedFindings ?? [],
        treatments = treatments ?? [];

  Color getSeverityColor(bool isDark) {
    switch (severity) {
      case ToothSeverity.d1:
        return const Color(0xFF16A34A); // D1 - Leve: Verde
      case ToothSeverity.d2:
        return const Color(0xFFEAB308); // D2 - Moderado: Amarillo
      case ToothSeverity.d3:
        return const Color(0xFFEA580C); // D3 - Severo: Naranja
      case ToothSeverity.d4:
        return const Color(0xFFDC2626); // D4 - Crítico: Rojo
      case ToothSeverity.none:
        return isDark ? const Color(0xFF1E293B) : Colors.white; // Sin hallazgo validado
    }
  }

  Color getBorderColor(bool isDark) {
    switch (severity) {
      case ToothSeverity.d1:
        return const Color(0xFF15803D);
      case ToothSeverity.d2:
        return const Color(0xFFCA8A04);
      case ToothSeverity.d3:
        return const Color(0xFFC2410C);
      case ToothSeverity.d4:
        return const Color(0xFFB91C1C);
      case ToothSeverity.none:
        return isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);
    }
  }

  String get severityLabel {
    switch (severity) {
      case ToothSeverity.d1:
        return 'D1 — Leve';
      case ToothSeverity.d2:
        return 'D2 — Moderado';
      case ToothSeverity.d3:
        return 'D3 — Severo';
      case ToothSeverity.d4:
        return 'D4 — Crítico';
      case ToothSeverity.none:
        return 'Sin hallazgo validado';
    }
  }

  String get severityShortTag {
    switch (severity) {
      case ToothSeverity.d1:
        return 'D1';
      case ToothSeverity.d2:
        return 'D2';
      case ToothSeverity.d3:
        return 'D3';
      case ToothSeverity.d4:
        return 'D4';
      case ToothSeverity.none:
        return '-';
    }
  }
}

/// Pintor anatómico vectorial para coronas y raíces dentales
class ToothVectorPainter extends CustomPainter {
  final Color fillColor;
  final Color strokeColor;
  final bool isMolar;
  final bool isSelected;

  ToothVectorPainter({
    required this.fillColor,
    required this.strokeColor,
    this.isMolar = false,
    this.isSelected = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 2.2 : 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path();

    if (isMolar) {
      // Corona ancha multi-cúspide y raíces bifurcadas
      path.moveTo(w * 0.22, h * 0.30);
      path.cubicTo(w * 0.16, h * 0.10, w * 0.42, h * 0.08, w * 0.50, h * 0.14);
      path.cubicTo(w * 0.58, h * 0.08, w * 0.84, h * 0.10, w * 0.78, h * 0.30);
      path.cubicTo(w * 0.82, h * 0.44, w * 0.74, h * 0.54, w * 0.70, h * 0.60);
      path.cubicTo(w * 0.76, h * 0.78, w * 0.70, h * 0.94, w * 0.60, h * 0.94);
      path.cubicTo(w * 0.54, h * 0.94, w * 0.52, h * 0.74, w * 0.50, h * 0.66);
      path.cubicTo(w * 0.48, h * 0.74, w * 0.46, h * 0.94, w * 0.40, h * 0.94);
      path.cubicTo(w * 0.30, h * 0.94, w * 0.24, h * 0.78, w * 0.30, h * 0.60);
      path.cubicTo(w * 0.26, h * 0.54, w * 0.18, h * 0.44, w * 0.22, h * 0.30);
      path.close();
    } else {
      // Premolares, caninos e incisivos
      path.moveTo(w * 0.26, h * 0.30);
      path.cubicTo(w * 0.22, h * 0.12, w * 0.78, h * 0.12, w * 0.74, h * 0.30);
      path.cubicTo(w * 0.78, h * 0.44, w * 0.68, h * 0.56, w * 0.62, h * 0.64);
      path.cubicTo(w * 0.58, h * 0.82, w * 0.54, h * 0.95, w * 0.50, h * 0.95);
      path.cubicTo(w * 0.46, h * 0.95, w * 0.42, h * 0.82, w * 0.38, h * 0.64);
      path.cubicTo(w * 0.32, h * 0.56, w * 0.22, h * 0.44, w * 0.26, h * 0.30);
      path.close();
    }

    canvas.drawPath(path, fillPaint);
    canvas.drawPath(path, strokePaint);

    // Línea de fisura anatómica sutil
    final fissurePaint = Paint()
      ..color = strokeColor.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    final fissure = Path();
    fissure.moveTo(w * 0.36, h * 0.26);
    fissure.quadraticBezierTo(w * 0.50, h * 0.32, w * 0.64, h * 0.26);
    canvas.drawPath(fissure, fissurePaint);
  }

  @override
  bool shouldRepaint(covariant ToothVectorPainter oldDelegate) {
    return oldDelegate.fillColor != fillColor ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.isSelected != isSelected;
  }
}

/// Pantalla Oficial Figma: P-015 · Mi Recuperación Dental (Progreso del tratamiento 10 - nodo 1984:48451)
/// Presenta:
/// 1. Encabezado «Mi Recuperación Dental» con nombre de clínica y navegación Atrás
/// 2. Tarjeta «Plan Interactivo» con carrusel horizontal automático y manual de piezas dentales
/// 3. Colores por severidad validada (D1 Leve, D2 Moderado, D3 Severo, D4 Crítico, Blanco sin hallazgo)
/// 4. Leyenda de severidades e interactividad al tocar cualquier pieza
/// 5. Tarjeta «Próxima Cita» con integración a la agenda real del paciente
/// 6. Tarjeta «Presupuesto Aprobado» con número de procedimientos y total exacto aceptado
class P015PatientRecoveryScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String planId;
  final int version;
  final double totalAmount;
  final List<Map<String, dynamic>> items;
  final String? clinicName;
  final Map<String, dynamic>? upcomingAppointment;
  final List<Map<String, dynamic>>? reviewedFindings;
  final List<Map<String, dynamic>>? treatments;
  final String? budgetId;
  final int? treatmentDurationValue;
  final String? treatmentDurationUnit;
  final String? treatmentDurationFormatted;
  final BudgetRepository? budgetRepository;
  final PatientDashboardRepository? patientDashboardRepository;
  final bool isDentistView;

  const P015PatientRecoveryScreen({
    super.key,
    required this.patientId,
    this.patientName = 'Paciente',
    required this.planId,
    this.budgetId,
    this.treatmentDurationValue,
    this.treatmentDurationUnit,
    this.treatmentDurationFormatted,
    required this.version,
    required this.totalAmount,
    this.items = const [],
    this.clinicName,
    this.upcomingAppointment,
    this.reviewedFindings,
    this.treatments,
    this.budgetRepository,
    this.patientDashboardRepository,
    this.isDentistView = false,
  });

  @override
  State<P015PatientRecoveryScreen> createState() => _P015PatientRecoveryScreenState();
}

class _P015PatientRecoveryScreenState extends State<P015PatientRecoveryScreen> {
  late final BudgetRepository? _budgetRepo;
  late final PatientDashboardRepository _dashboardRepo;
  final ScrollController _carouselController = ScrollController();

  Timer? _autoScrollTimer;
  Timer? _resumeTimer;
  bool _isUserInteracting = false;
  bool _reducedMotion = false;

  // Secuencia anatómica de los 32 dientes permanentes según norma FDI
  static const List<int> _permanentTeethSequence = [
    // Arcada Superior: Cuadrante 1 y 2
    18, 17, 16, 15, 14, 13, 12, 11,
    21, 22, 23, 24, 25, 26, 27, 28,
    // Arcada Inferior: Cuadrante 4 y 3
    48, 47, 46, 45, 44, 43, 42, 41,
    31, 32, 33, 34, 35, 36, 37, 38,
  ];

  Map<int, ToothClinicalData> _teethData = {};
  int _selectedFdi = 11;
  String _effectiveClinicName = '';
  Map<String, dynamic>? _appointment;
  bool _isLoadingAppointment = false;
  List<Map<String, dynamic>> _generalProcedures = [];
  TreatmentBudgetModel? _loadedBudget;

  @override
  void initState() {
    super.initState();
    _budgetRepo = widget.budgetRepository ??
        BudgetRepository(
          isTest: !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST'),
        );
    _dashboardRepo = widget.patientDashboardRepository ?? PatientDashboardRepository();

    _effectiveClinicName = (widget.clinicName != null && widget.clinicName!.trim().isNotEmpty)
        ? widget.clinicName!.trim()
        : 'Clínica Dental DentiScan';

    _appointment = widget.upcomingAppointment;
    _buildClinicalModel();

    if (widget.items.isEmpty) {
      _loadBudgetDetails();
    }

    if (_appointment == null && widget.patientId.isNotEmpty) {
      _loadUpcomingAppointment();
    }

    _startAutoScrollEngine();
  }

  Future<void> _loadBudgetDetails() async {
    final bId = widget.budgetId ?? widget.planId;
    if (bId.isEmpty) return;
    try {
      final budget = await _budgetRepo?.getBudgetById(bId);
      if (budget != null && mounted) {
        _loadedBudget = budget;
        final newItems = budget.items.map((it) => {
          'id': it.id,
          'procedure_name': it.procedureName,
          'tooth_fdi': it.toothNumber,
          'unit_price': it.unitPrice,
          'subtotal': it.subtotal,
          'notes': it.notes,
        }).toList();
        setState(() {
          _buildClinicalModelWithItems(newItems);
        });
      }
    } catch (_) {}
  }

  void _buildClinicalModelWithItems(List<Map<String, dynamic>> customItems) {
    // Re-evalua los procedimientos
    for (final item in customItems) {
      final fdi = _extractFdi(item);
      final rawSev = item['severity'] ?? item['detected_severity'];

      if (fdi != null && _teethData.containsKey(fdi)) {
        _teethData[fdi]!.treatments.add(item);
        if (rawSev != null) {
          final sev = _parseSeverity(rawSev);
          _teethData[fdi]!.severity = _maxSeverity(_teethData[fdi]!.severity, sev);
        } else if (_teethData[fdi]!.severity == ToothSeverity.none) {
          _teethData[fdi]!.severity = ToothSeverity.d1;
        }
      } else {
        _generalProcedures.add(item);
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.of(context).disableAnimations;
  }

  @override
  void didUpdateWidget(covariant P015PatientRecoveryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.upcomingAppointment != widget.upcomingAppointment) {
      setState(() {
        _appointment = widget.upcomingAppointment;
      });
    }
    if (oldWidget.items != widget.items ||
        oldWidget.reviewedFindings != widget.reviewedFindings ||
        oldWidget.treatments != widget.treatments) {
      _buildClinicalModel();
    }
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _resumeTimer?.cancel();
    _carouselController.dispose();
    super.dispose();
  }

  /// Construye el mapa clínico de los 32 dientes evaluando hallazgos validados,
  /// correcciones del odontólogo, exclusión de descartados y tratamientos sin pieza.
  void _buildClinicalModel() {
    final Map<int, ToothClinicalData> map = {};

    for (final fdi in _permanentTeethSequence) {
      map[fdi] = ToothClinicalData(
        fdi: fdi,
        anatomicalName: DentalSpanishNomenclature.getToothName(fdi),
      );
    }

    final List<Map<String, dynamic>> generals = [];

    // 1. Evaluar hallazgos radiográficos revisados/validados por el odontólogo
    if (widget.reviewedFindings != null) {
      for (final finding in widget.reviewedFindings!) {
        final fdi = _extractFdi(finding);
        final action = (finding['action'] as String? ?? 'CONFIRMED').toUpperCase();
        final rawSev = finding['severity'] ?? finding['validated_severity'];

        if (fdi != null && map.containsKey(fdi)) {
          if (action == 'DISCARDED') {
            map[fdi]!.discardedFindings.add(finding);
            // Hallazgo descartado: NO colorea el diente
          } else {
            // CONFIRMED, CORRECTED o MANUAL_ADDED
            map[fdi]!.activeFindings.add(finding);
            final sev = _parseSeverity(rawSev);
            map[fdi]!.severity = _maxSeverity(map[fdi]!.severity, sev);
          }
        }
      }
    }

    // 2. Evaluar procedimientos del presupuesto aceptado
    for (final item in widget.items) {
      final fdi = _extractFdi(item);
      final rawSev = item['severity'] ?? item['detected_severity'];

      if (fdi != null && map.containsKey(fdi)) {
        map[fdi]!.treatments.add(item);
        if (rawSev != null) {
          final sev = _parseSeverity(rawSev);
          map[fdi]!.severity = _maxSeverity(map[fdi]!.severity, sev);
        } else if (map[fdi]!.severity == ToothSeverity.none) {
          // Si tiene procedimiento asociado pero no se especificó severidad en el ítem,
          // verificar si hay notas o asignar D1/D2 según el procedimiento
          final procName = (item['procedure_name'] as String? ?? '').toLowerCase();
          if (procName.contains('corona') || procName.contains('endodoncia') || procName.contains('cirug')) {
            map[fdi]!.severity = ToothSeverity.d3;
          } else {
            map[fdi]!.severity = ToothSeverity.d1;
          }
        }
      } else {
        // Procedimiento general sin pieza (ej. Profilaxis general, fluorización)
        generals.add(item);
      }
    }

    // 3. Evaluar tratamientos clínicos existentes si están disponibles
    if (widget.treatments != null) {
      for (final tx in widget.treatments!) {
        final fdi = _extractFdi(tx);
        if (fdi != null && map.containsKey(fdi)) {
          if (!map[fdi]!.treatments.any((t) => t['id'] == tx['id'])) {
            map[fdi]!.treatments.add(tx);
          }
        }
      }
    }

    // Seleccionar por defecto la primera pieza que tenga hallazgo validado
    int defaultSelected = 11;
    for (final fdi in _permanentTeethSequence) {
      if (map[fdi]!.severity != ToothSeverity.none) {
        defaultSelected = fdi;
        break;
      }
    }

    setState(() {
      _teethData = map;
      _generalProcedures = generals;
      _selectedFdi = defaultSelected;
    });
  }

  ToothSeverity _parseSeverity(dynamic val) {
    if (val == null) return ToothSeverity.none;
    final s = val.toString().trim().toUpperCase();
    if (s == 'D4' || s == 'CRITICAL' || s == 'CRITICO' || s == 'CRÍTICO' || s == '4') {
      return ToothSeverity.d4;
    }
    if (s == 'D3' || s == 'DEEP' || s == 'SEVERO' || s == 'SEVERA' || s == 'GRAVE' || s == '3') {
      return ToothSeverity.d3;
    }
    if (s == 'D2' || s == 'MODERATE' || s == 'MODERADO' || s == 'MEDIA' || s == '2') {
      return ToothSeverity.d2;
    }
    if (s == 'D1' || s == 'SUPERFICIAL' || s == 'LEVE' || s == 'INICIAL' || s == '1') {
      return ToothSeverity.d1;
    }
    return ToothSeverity.none;
  }

  ToothSeverity _maxSeverity(ToothSeverity a, ToothSeverity b) {
    return a.index >= b.index ? a : b;
  }

  int? _extractFdi(Map<String, dynamic> data) {
    final val = data['tooth_fdi'] ?? data['tooth_number'] ?? data['fdi'] ?? data['tooth'];
    if (val is int) return val;
    if (val is String) return int.tryParse(val);
    return null;
  }

  Future<void> _loadUpcomingAppointment() async {
    setState(() => _isLoadingAppointment = true);
    try {
      final list = await _dashboardRepo.getAppointments();
      final now = DateTime.now();
      final valid = list.where((a) {
        final st = (a['status'] as String? ?? '').toUpperCase();
        final isValidStatus = st == 'PROGRAMADA' || st == 'CONFIRMADA' || st == 'SCHEDULED' || st == 'CONFIRMED';
        if (!isValidStatus) return false;
        if (widget.isDentistView && widget.patientId.isNotEmpty) {
          final pid = (a['patient_id'] as String? ?? '').toLowerCase();
          if (pid != widget.patientId.toLowerCase()) return false;
        }

        // Excluir citas ya vencidas en tiempo real
        try {
          final rawDate = (a['appointment_date'] as String? ?? '').split('T')[0].trim();
          final parts = rawDate.split('-');
          if (parts.length == 3) {
            final y = int.parse(parts[0]);
            final m = int.parse(parts[1]);
            final d = int.parse(parts[2]);
            final endTime = (a['end_time'] as String? ?? a['start_time'] as String? ?? '23:59').trim();
            final timeParts = endTime.split(':');
            final endH = int.parse(timeParts[0]);
            final endM = int.parse(timeParts.length > 1 ? timeParts[1] : '0');
            final apptEnd = DateTime(y, m, d, endH, endM);
            if (apptEnd.isBefore(now)) return false;
          }
        } catch (_) {}

        return true;
      }).toList();

      if (valid.isNotEmpty && mounted) {
        valid.sort((a, b) {
          final dateA = a['appointment_date'] as String? ?? '';
          final dateB = b['appointment_date'] as String? ?? '';
          final c = dateA.compareTo(dateB);
          if (c != 0) return c;
          final timeA = a['start_time'] as String? ?? '';
          final timeB = b['start_time'] as String? ?? '';
          return timeA.compareTo(timeB);
        });
        setState(() {
          _appointment = valid.first;
          _isLoadingAppointment = false;
        });
      } else if (mounted) {
        setState(() {
          _appointment = null;
          _isLoadingAppointment = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingAppointment = false);
    }
  }

  void _startAutoScrollEngine() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 3800), (_) {
      if (!mounted || _isUserInteracting || _reducedMotion) return;
      if (!_carouselController.hasClients) return;

      const itemExtent = 74.0;
      final maxScroll = _carouselController.position.maxScrollExtent;
      final currentScroll = _carouselController.offset;
      final nextOffset = currentScroll + itemExtent;

      if (nextOffset >= maxScroll - 5) {
        _carouselController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeInOutCubic,
        );
      } else {
        _carouselController.animateTo(
          nextOffset,
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  void _pauseAutoScrollTemporarily() {
    _resumeTimer?.cancel();
    _isUserInteracting = true;
    _resumeTimer = Timer(const Duration(seconds: 5), () {
      if (mounted) {
        setState(() => _isUserInteracting = false);
      }
    });
  }

  void _scrollCarousel(bool forward) {
    _pauseAutoScrollTemporarily();
    if (!_carouselController.hasClients) return;

    const itemExtent = 74.0 * 2;
    final maxScroll = _carouselController.position.maxScrollExtent;
    final currentScroll = _carouselController.offset;
    final target = forward
        ? (currentScroll + itemExtent).clamp(0.0, maxScroll)
        : (currentScroll - itemExtent).clamp(0.0, maxScroll);

    _carouselController.animateTo(
      target,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    // Cálculo del progreso real de tratamientos del plan aceptado
    final totalProceduresCount = widget.items.isNotEmpty
        ? widget.items.length
        : 1;

    int completedProceduresCount = 0;
    if (widget.treatments != null && widget.treatments!.isNotEmpty) {
      completedProceduresCount = widget.treatments!.where((t) {
        final st = (t['status'] as String? ?? '').toUpperCase();
        return st == 'COMPLETED' || st == 'REALIZADO' || st == 'FINALIZADO';
      }).length;
    } else {
      completedProceduresCount = widget.items.where((it) {
        final st = (it['status'] as String? ?? '').toUpperCase();
        return st == 'COMPLETED' || st == 'REALIZADO' || st == 'FINALIZADO';
      }).length;
    }

    final double progressRatio = (completedProceduresCount / totalProceduresCount).clamp(0.0, 1.0);
    final int progressPercent = (progressRatio * 100).round();

    final planStatusTag = (progressPercent == 100)
        ? 'COMPLETADO'
        : (progressPercent > 0 ? 'EN PROGRESO' : 'ACEPTADO · PENDIENTE DE INICIO');

    final cleanShortId = widget.planId.isNotEmpty
        ? (widget.planId.length > 8 ? widget.planId.substring(0, 8).toUpperCase() : widget.planId.toUpperCase())
        : 'TX-${widget.version}';

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0.5,
        leading: IconButton(
          key: widget.isDentistView ? const Key('o027_back_btn') : const Key('p015_back_btn'),
          icon: Icon(Icons.arrow_back_rounded, color: textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.isDentistView ? 'Tratamiento Dental' : 'Mi Recuperación Dental',
              key: widget.isDentistView ? const Key('o027_screen_title') : const Key('p015_screen_title'),
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.bold,
                color: textPrimary,
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              widget.isDentistView
                  ? (widget.patientName.isNotEmpty ? widget.patientName : _effectiveClinicName)
                  : _effectiveClinicName,
              key: widget.isDentistView ? const Key('o027_screen_subtitle') : null,
              style: TextStyle(
                fontSize: 11.5,
                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          if (widget.isDentistView)
            IconButton(
              key: const Key('o027_header_chat_button'),
              icon: const Icon(Icons.chat_bubble_outline),
              tooltip: 'Chat con Paciente',
              onPressed: _openPatientChat,
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ==========================================
              // 1. TARJETA: PLAN INTERACTIVO (Figma P-015)
              // ==========================================
              Container(
                key: const Key('p015_interactive_plan_card'),
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderCol),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Cabecera: Título + Badge de estado real
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(
                                  Icons.auto_awesome_rounded,
                                  color: Color(0xFF0284C7),
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Plan Interactivo',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: textPrimary,
                                    letterSpacing: -0.2,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: progressPercent == 100
                                  ? const Color(0xFF16A34A).withValues(alpha: 0.15)
                                  : const Color(0xFF0284C7).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              planStatusTag,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: progressPercent == 100
                                    ? const Color(0xFF16A34A)
                                    : const Color(0xFF0284C7),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Barra y porcentaje de progreso
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '$completedProceduresCount de $totalProceduresCount procedimientos completados',
                            style: TextStyle(fontSize: 12, color: textSecondary, fontWeight: FontWeight.w500),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$progressPercent%',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF16A34A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progressRatio,
                        backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF16A34A)),
                        minHeight: 7,
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Carrusel horizontal de piezas dentales
                    NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification is ScrollStartNotification && notification.dragDetails != null) {
                          _pauseAutoScrollTemporarily();
                        }
                        return false;
                      },
                      child: SizedBox(
                        height: 104,
                        child: ListView.builder(
                          key: const Key('p015_teeth_carousel_list'),
                          controller: _carouselController,
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          itemCount: _permanentTeethSequence.length,
                          itemBuilder: (context, index) {
                            final fdi = _permanentTeethSequence[index];
                            final tooth = _teethData[fdi] ??
                                ToothClinicalData(
                                  fdi: fdi,
                                  anatomicalName: DentalSpanishNomenclature.getToothName(fdi),
                                );
                            final isSelected = fdi == _selectedFdi;
                            final isMolar = [18, 17, 16, 26, 27, 28, 48, 47, 46, 36, 37, 38].contains(fdi);

                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: InkWell(
                                key: Key('p015_tooth_card_$fdi'),
                                onTap: () {
                                  _pauseAutoScrollTemporarily();
                                  setState(() => _selectedFdi = fdi);
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  width: 66,
                                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? (isDark ? const Color(0xFF0369A1).withValues(alpha: 0.3) : const Color(0xFFE0F2FE))
                                        : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color(0xFF0284C7)
                                          : tooth.getBorderColor(isDark),
                                      width: isSelected ? 2.0 : 1.2,
                                    ),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                              color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      // Número FDI
                                      Text(
                                        '$fdi',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: isSelected ? FontWeight.w900 : FontWeight.bold,
                                          color: isSelected
                                              ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1))
                                              : textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      // Gráfico anatómico vectorial
                                      CustomPaint(
                                        size: const Size(32, 42),
                                        painter: ToothVectorPainter(
                                          fillColor: tooth.getSeverityColor(isDark),
                                          strokeColor: tooth.getBorderColor(isDark),
                                          isMolar: isMolar,
                                          isSelected: isSelected,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      // Tag breve de severidad
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: tooth.severity != ToothSeverity.none
                                              ? tooth.getSeverityColor(isDark).withValues(alpha: 0.2)
                                              : Colors.transparent,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          tooth.severityShortTag,
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                            color: tooth.severity != ToothSeverity.none
                                              ? tooth.getBorderColor(isDark)
                                              : textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Controles de navegación manual por flechas
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        IconButton(
                          key: const Key('p015_carousel_left_btn'),
                          icon: const Icon(Icons.arrow_back_ios_rounded, size: 16),
                          color: textSecondary,
                          onPressed: () => _scrollCarousel(false),
                          tooltip: 'Desplazar a la izquierda',
                        ),
                        IconButton(
                          key: const Key('p015_carousel_right_btn'),
                          icon: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
                          color: textSecondary,
                          onPressed: () => _scrollCarousel(true),
                          tooltip: 'Desplazar a la derecha',
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),

                    // Leyenda de severidades de Figma P-015
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              _buildLegendItem(const Color(0xFF16A34A), 'D1 · Leve', textPrimary),
                              _buildLegendItem(const Color(0xFFEAB308), 'D2 · Moderado', textPrimary),
                              _buildLegendItem(const Color(0xFFEA580C), 'D3 · Severo', textPrimary),
                              _buildLegendItem(const Color(0xFFDC2626), 'D4 · Crítico', textPrimary),
                              _buildLegendItem(
                                isDark ? const Color(0xFF334155) : Colors.white,
                                'Sin hallazgo',
                                textPrimary,
                                hasBorder: true,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Nota: El color blanco refleja ausencia de hallazgos activos en este plan, no constituye garantía diagnóstica.',
                            style: TextStyle(fontSize: 10, color: textSecondary, height: 1.25),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Detalle de la pieza seleccionada (Panel Interactivo)
                    _buildSelectedToothDetailCard(isDark, textPrimary, textSecondary, borderCol),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ==========================================
              // 2. TARJETA: PRÓXIMA CITA (Figma P-015)
              // ==========================================
              _buildUpcomingAppointmentCard(isDark, cardBg, textPrimary, textSecondary, borderCol),
              const SizedBox(height: 16),

              // ==========================================
              // 3. TARJETA: PRESUPUESTO APROBADO (Figma P-015 / O-027)
              // ==========================================
              _buildApprovedBudgetCard(isDark, cardBg, textPrimary, textSecondary, borderCol, cleanShortId),

              // Botón exclusivo de Odontólogo: Chat con Paciente (Figma O-027)
              if (widget.isDentistView) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    key: const Key('o027_chat_with_patient_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.chat_bubble_outline, size: 20),
                    label: const Text(
                      'Chat con Paciente',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    onPressed: _openPatientChat,
                  ),
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegendItem(Color color, String label, Color textColor, {bool hasBorder = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: hasBorder ? Border.all(color: const Color(0xFF94A3B8), width: 1) : null,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textColor),
        ),
      ],
    );
  }

  Widget _buildSelectedToothDetailCard(
    bool isDark,
    Color textPrimary,
    Color textSecondary,
    Color borderCol,
  ) {
    final tooth = _teethData[_selectedFdi] ??
        ToothClinicalData(
          fdi: _selectedFdi,
          anatomicalName: DentalSpanishNomenclature.getToothName(_selectedFdi),
        );

    final hasFindings = tooth.activeFindings.isNotEmpty || tooth.treatments.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderCol),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pieza FDI ${tooth.fdi}',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: textPrimary),
                    ),
                    Text(
                      tooth.anatomicalName,
                      style: TextStyle(fontSize: 11, color: textSecondary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: tooth.getSeverityColor(isDark).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: tooth.getBorderColor(isDark), width: 1),
                ),
                child: Text(
                  tooth.severityLabel,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: tooth.getBorderColor(isDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: borderCol),
          const SizedBox(height: 8),

          if (hasFindings) ...[
            if (tooth.activeFindings.isNotEmpty) ...[
              Text(
                'Hallazgos clínicos validados:',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textSecondary),
              ),
              const SizedBox(height: 3),
              ...tooth.activeFindings.map((f) {
                final notes = f['notes'] ?? f['clinical_notes'] ?? 'Lesión confirmada por odontólogo';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• ', style: TextStyle(fontWeight: FontWeight.bold)),
                      Expanded(
                        child: Text(
                          '$notes',
                          style: TextStyle(fontSize: 11.5, color: textPrimary),
                        ),
                      ),
                    ],
                  ),
                );
              }),
              const SizedBox(height: 6),
            ],

            if (tooth.treatments.isNotEmpty) ...[
              Text(
                'Tratamiento programado:',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textSecondary),
              ),
              const SizedBox(height: 3),
              ...tooth.treatments.map((t) {
                final name = t['procedure_name'] ?? 'Procedimiento Odontológico';
                final price = (t['unit_price'] as num?)?.toDouble() ?? 0.0;
                final status = (t['status'] as String? ?? 'Planificado');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '• $name ($status)',
                          style: TextStyle(fontSize: 11.5, color: textPrimary, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Text(
                        'S/ ${price.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ] else ...[
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Pieza sin tratamientos asignados en este plan aceptado.',
                    style: TextStyle(fontSize: 11, color: textSecondary),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUpcomingAppointmentCard(
    bool isDark,
    Color cardBg,
    Color textPrimary,
    Color textSecondary,
    Color borderCol,
  ) {
    final app = _appointment;
    final primaryAccent = widget.isDentistView
        ? const Color(0xFF00C2CB)
        : const Color(0xFF0284C7);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderCol),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Encabezado de la tarjeta con Badge de Estado
          Padding(
            padding: const EdgeInsets.only(left: 14, right: 14, top: 12, bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: primaryAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.calendar_month_rounded,
                        color: primaryAccent,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Próxima Cita',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
                if (app != null)
                  Container(
                    key: Key(widget.isDentistView
                        ? 'o027_upcoming_appointment_status_badge'
                        : 'p015_upcoming_appointment_status_badge'),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      (app['status'] as String? ?? 'CONFIRMADA').toUpperCase(),
                      style: const TextStyle(
                        color: Color(0xFF16A34A),
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: borderCol),

          if (_isLoadingAppointment) ...[
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            ),
          ] else if (app != null) ...[
            // 1. Fila Superior: Tap en la Cita -> Abre Calendario/Agenda
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: Key(widget.isDentistView
                    ? 'o027_upcoming_appointment_calendar_tap'
                    : 'p015_upcoming_appointment_calendar_tap'),
                onTap: () {
                  if (widget.isDentistView) {
                    context.push(
                      '/patient/agenda',
                      extra: {
                        'patientId': widget.patientId,
                        'patientName': widget.patientName,
                        'isDentistView': true,
                      },
                    );
                  } else {
                    context.push('/patient/agenda');
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: primaryAccent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.calendar_month_rounded,
                          color: primaryAccent,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _formatAppointmentDate(app),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              (app['reason'] as String?) ?? 'Control de tratamiento y evolución',
                              style: TextStyle(fontSize: 12, color: textSecondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        key: Key(widget.isDentistView
                            ? 'o027_upcoming_calendar_chevron'
                            : 'p015_upcoming_calendar_chevron'),
                        color: primaryAccent,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: borderCol),

            // 2. Fila Inferior: Tap en Ubicación -> Abre Mapa / Info Clínica
            Material(
              color: Colors.transparent,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
              child: InkWell(
                key: Key(widget.isDentistView
                    ? 'o027_upcoming_appointment_clinic_tap'
                    : 'p015_upcoming_appointment_clinic_tap'),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                onTap: () {
                  context.push(
                    '/patient/clinic-info',
                    extra: {
                      'clinicId': app['clinic_id'],
                      'initialAddress': app['clinic_address'],
                      'isDentistView': widget.isDentistView,
                    },
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(
                    children: [
                      Icon(Icons.location_on_outlined, size: 16, color: primaryAccent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          (app['clinic_address'] as String?) ?? _effectiveClinicName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        key: Key(widget.isDentistView
                            ? 'o027_upcoming_clinic_chevron'
                            : 'p015_upcoming_clinic_chevron'),
                        color: primaryAccent,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ] else ...[
            // Estado Vacío Discreto Interactivo
            Material(
              color: Colors.transparent,
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
              child: InkWell(
                key: Key(widget.isDentistView
                    ? 'o027_empty_appointment_card'
                    : 'p015_empty_appointment_card'),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                onTap: () {
                  if (widget.isDentistView) {
                    // Caso B: Odontólogo sin próximas citas -> Agendar Nueva Cita (O-020) con paciente preseleccionado
                    context.push(
                      '/appointments/new',
                      extra: {
                        'patient_id': widget.patientId,
                        'patient_name': widget.patientName,
                      },
                    );
                  } else {
                    context.push('/patient/agenda');
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: textSecondary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.event_available_outlined,
                          color: textSecondary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.isDentistView
                                  ? 'Sin citas programadas con este paciente'
                                  : 'No tienes citas programadas',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.isDentistView
                                  ? 'Pulsa para agendar una nueva cita o consulta el historial clínico abajo.'
                                  : 'Tu odontólogo programará tus citas de control o tratamiento aquí.',
                              style: TextStyle(fontSize: 11, color: textSecondary, height: 1.3),
                            ),
                            if (widget.isDentistView) ...[
                              const SizedBox(height: 6),
                              GestureDetector(
                                key: const Key('o027_view_patient_history_btn'),
                                onTap: () {
                                  context.push(
                                    '/patient/agenda',
                                    extra: {
                                      'patientId': widget.patientId,
                                      'patientName': widget.patientName,
                                      'isDentistView': true,
                                    },
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.only(top: 2, bottom: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.history_rounded, size: 14, color: primaryAccent),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Consultar historial de citas',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: primaryAccent,
                                          decoration: TextDecoration.underline,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: textSecondary,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _formatAppointmentDate(Map<String, dynamic> app) {
    final date = app['appointment_date'] as String? ?? '';
    final startTime = app['start_time'] as String? ?? '09:00';
    final endTime = app['end_time'] as String? ?? '09:30';
    final sShort = startTime.length >= 5 ? startTime.substring(0, 5) : startTime;
    final eShort = endTime.length >= 5 ? endTime.substring(0, 5) : endTime;
    return '$date · $sShort - $eShort';
  }

  void _openPatientChat() {
    context.push(
      '/chat/${widget.patientId}',
      extra: {
        'patient_name': widget.patientName,
      },
    );
  }

  void _openPatientFinances() {
    if (widget.isDentistView) {
      context.push(
        '/patients/${widget.patientId}/finances',
        extra: {
          'patient_name': widget.patientName,
          'plan_id': widget.planId,
          'budget_id': widget.budgetId,
        },
      );
    }
  }

  Widget _buildApprovedBudgetCard(
    bool isDark,
    Color cardBg,
    Color textPrimary,
    Color textSecondary,
    Color borderCol,
    String cleanShortId,
  ) {
    final procedureCount = widget.items.isNotEmpty ? widget.items.length : 1;

    final cardContent = Container(
      key: widget.isDentistView
          ? const Key('o027_approved_budget_card')
          : const Key('p015_approved_budget_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: widget.isDentistView
              ? const Color(0xFF0284C7).withValues(alpha: 0.6)
              : borderCol,
          width: widget.isDentistView ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.receipt_long_rounded,
                        color: Color(0xFF16A34A),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Presupuesto Aprobado',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                          letterSpacing: -0.2,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Plan v${widget.version} · #$cleanShortId',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                    ),
                  ),
                  if (widget.isDentistView) ...[
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Color(0xFF0284C7)),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: borderCol),
          const SizedBox(height: 12),

          InkWell(
            key: widget.isDentistView ? const Key('o027_total_amount_section') : null,
            onTap: widget.isDentistView ? _openPatientFinances : null,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Valor Total del Plan',
                          style: TextStyle(fontSize: 11, color: textSecondary, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$procedureCount procedimiento${procedureCount == 1 ? '' : 's'}',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary),
                        ),
                        if (_generalProcedures.isNotEmpty)
                          Text(
                            '(${_generalProcedures.length} general sin pieza dental)',
                            style: TextStyle(fontSize: 10.5, color: textSecondary),
                          ),
                        if ((widget.treatmentDurationFormatted != null && widget.treatmentDurationFormatted!.isNotEmpty) ||
                            (_loadedBudget?.treatmentDurationValue != null && _loadedBudget!.treatmentDurationValue! > 0) ||
                            (widget.treatmentDurationValue != null && widget.treatmentDurationValue! > 0))
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              'Duración total estimada: ${widget.treatmentDurationFormatted ?? (_loadedBudget?.treatmentDurationValue != null ? '${_loadedBudget!.treatmentDurationValue} ${_loadedBudget!.treatmentDurationUnit ?? "meses"}' : '${widget.treatmentDurationValue} ${widget.treatmentDurationUnit ?? "meses"}')}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                              ),
                            ),
                          ),
                        if (widget.isDentistView)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                Icon(Icons.touch_app_rounded, size: 13, color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                                const SizedBox(width: 4),
                                Text(
                                  'Ver Finanzas del Paciente (O-030)',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'S/ ${widget.totalAmount.toStringAsFixed(2)}',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF15803D),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Botón de consulta del documento del plan aprobado (P-074)
          SizedBox(
            width: double.infinity,
            height: 40,
            child: OutlinedButton.icon(
              key: const Key('p015_view_plan_document_btn'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0284C7),
                side: const BorderSide(color: Color(0xFFBAE6FD), width: 1.2),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              icon: const Icon(Icons.description_outlined, size: 16),
              label: const Text('Consultar detalle del plan', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              onPressed: () {
                final effVal = widget.treatmentDurationValue ?? _loadedBudget?.treatmentDurationValue;
                final effUnit = widget.treatmentDurationUnit ?? _loadedBudget?.treatmentDurationUnit;
                final effFormatted = widget.treatmentDurationFormatted ??
                    (effVal != null && effVal > 0 ? '$effVal ${effUnit ?? "meses"}' : null);

                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => P074TreatmentPlanScreen(
                      budgetId: widget.budgetId ?? widget.planId,
                      planId: widget.planId,
                      version: widget.version,
                      patientName: widget.patientName,
                      patientId: widget.patientId,
                      items: widget.items,
                      totalAmount: widget.totalAmount,
                      treatmentDurationValue: effVal,
                      treatmentDurationUnit: effUnit,
                      treatmentDurationFormatted: effFormatted,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );

    if (widget.isDentistView) {
      return InkWell(
        key: const Key('o027_budget_card_tap'),
        onTap: _openPatientFinances,
        borderRadius: BorderRadius.circular(18),
        child: cardContent,
      );
    }
    return cardContent;
  }
}
