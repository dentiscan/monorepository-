import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/config/api_config.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/network/media_headers.dart';
import '../../data/radiograph_repository.dart';
import '../../utils/dental_spanish_nomenclature.dart';
import '../../../patients/data/budget_repository.dart';
import '../../../patients/data/treatment_repository.dart';
import '../../../patients/presentation/screens/o009_add_treatment_screen.dart';
import 'o068_case_closing_screen.dart';
import 'o065_findings_review_screen.dart';
import '../../../patients/presentation/screens/o080_procedure_modal.dart';
import '../../services/panoramic_radiograph_pdf_service.dart';

/// Pantalla Oficial Figma: O-006 · Visor de Hallazgos IA
/// Cubre los marcos y variantes de Figma:
/// - O-006: Visor de hallazgos IA (1984:57189, 1984:56917, 1984:57053)
/// - O-141: Visor sin hallazgo seleccionado (1984:58083)
/// - O-140: Hallazgos filtrados por confianza (1984:57946)
/// - O-142: Mapa de calor activado (1984:58220)
/// - O-144: Anotaciones ocultas (1984:58356)
/// - O-161: Mapa de calor sin anotaciones (1984:58664)
/// - O-156: Capas del visor (1984:58491)
/// - O-163: Radiografía ampliada y sus 9 variantes (1984:59253...)
/// - O-063: Confianza insuficiente (1984:57586)
/// - O-064: Filtro de confianza (1984:57614)
/// - O-137: Detalle de hallazgo (1984:57795)
/// - O-065: Revisión de hallazgos (1984:57642)
/// - O-061: Lesión sin severidad (1984:57560)
/// - O-094: Error de edición de hallazgo (1984:57746)
/// - O-138: Hallazgo corregido (1984:57809)
/// - O-160: Lesión añadida manualmente (1984:58500)
/// - O-068: Validación clínica final (1984:57680)
double _parseConfidence(dynamic raw) {
  if (raw == null) return 0.0;
  if (raw is num) {
    final v = raw.toDouble();
    return v > 1.0 ? v / 100.0 : v;
  }
  if (raw is String) {
    final clean = raw.replaceAll('%', '').trim();
    final parsed = double.tryParse(clean) ?? 0.0;
    return parsed > 1.0 ? parsed / 100.0 : parsed;
  }
  return 0.0;
}

class O032AiPanoramicViewerScreen extends StatefulWidget {
  final String radiographId;
  final String patientId;
  final String patientName;
  final String imageUrl;
  final Map<String, dynamic>? initialAnalysis;
  final RadiographRepository? repository;
  final TransformationController? transformationController;
  final TreatmentRepository? treatmentRepository;
  final BudgetRepository? budgetRepository;
  final bool isReadOnly;
  final String? dentistName;
  final String? studyDate;
  final String? studyStatus;
  final String? customTitle;

  const O032AiPanoramicViewerScreen({
    super.key,
    required this.radiographId,
    required this.patientId,
    this.patientName = 'Paciente',
    required this.imageUrl,
    this.initialAnalysis,
    this.repository,
    this.transformationController,
    this.treatmentRepository,
    this.budgetRepository,
    this.isReadOnly = false,
    this.dentistName,
    this.studyDate,
    this.studyStatus,
    this.customTitle,
  });

  @override
  State<O032AiPanoramicViewerScreen> createState() => _O032AiPanoramicViewerScreenState();
}

class _O032AiPanoramicViewerScreenState extends State<O032AiPanoramicViewerScreen> with SingleTickerProviderStateMixin {
  late final RadiographRepository _repository;
  late final TreatmentRepository _treatmentRepository;
  late final BudgetRepository _budgetRepository;
  late final TransformationController _transformCtrl;
  late final AnimationController _zoomAnimCtrl;
  Animation<Matrix4>? _zoomAnimation;
  Size? _lastViewerSize;

  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _analysis;
  Map<String, dynamic>? _savedReview;
  String? _loadedImageUrl;

  String get _effectiveImageUrl {
    if (widget.imageUrl.isNotEmpty) return widget.imageUrl;
    if (_loadedImageUrl != null && _loadedImageUrl!.isNotEmpty) return _loadedImageUrl!;
    final anImg = _analysis?['image_url']?.toString();
    if (anImg != null && anImg.isNotEmpty) return anImg;
    return '';
  }

  // Estado de Selección de Hallazgo (O-141 vs O-006 / O-137)
  String? _selectedFindingId;
  int? _selectedToothFdi;

  // Filtros de Capas y Visualización según Figma O-141 / O-006:
  // Predeterminados: Solo U-Net y piezas FDI asociadas a caries están activas al inicio.
  bool _showTeeth = false;                 // YOLO11-Tooth: OFF predeterminado
  bool _showCaries = false;                // YOLO11-Caries: OFF predeterminado
  bool _showHeatmapMasks = true;           // Attention U-Net: ON predeterminado
  bool _showFindings = false;              // YOLO11-Findings: OFF predeterminado
  final Set<int> _disabledFindingClassIds = {}; // Clases individuales ocultadas en O-156
  bool _findingsAccordionExpanded = false; // Sub-lista colapsable en Otros Hallazgos
  bool _showCariesAssociatedFdi = true;    // FDI con sospecha de caries: ON predeterminado
  bool _showSeverityAi = true;             // EfficientNet-B0: ON (fail-closed)
  bool _hideAllAnnotations = false;        // O-144: Anotaciones ocultas
  bool _pureHeatmapMode = false;            // O-161: Mapa de calor sin anotaciones
  double _confidenceThreshold = 0.25;      // O-140 / O-064: Filtro de confianza calibrado con YOLO11-Caries (25%)

  // Modo Radiografía Ampliada Horizontal (O-163)
  bool _isFullscreenExpanded = false;
  bool _isLandscapeLayersOpen = false;

  // Revisión Profesional Odontológica (O-065, O-138, O-061, O-160)
  // caries_id -> {action: 'CONFIRMED'|'DISCARDED'|'CORRECTED', tooth_fdi: int, notes: String}
  final Map<String, Map<String, dynamic>> _reviewedActions = {};
  final Map<String, String> _manualSeverity = {}; // O-061: D0-D4 asignado por odontólogo o IA válida
  final Map<String, String> _severityStatus = {}; // BLOCKED_PROVENANCE | UNDETERMINED | AI_PREDICTED | PROFESSIONAL_CONFIRMED | PROFESSIONAL_CORRECTED
  final Map<String, String> _manualPriority = {}; // Baja, Media, Alta provisional o manual
  final Map<String, String> _customDescriptions = {}; // Descripciones clínicas editadas
  final List<Map<String, dynamic>> _additionalTreatments = []; // O-141: Tratamientos adicionales
  final List<Map<String, dynamic>> _manualLesions = []; // O-160: Lesiones agregadas por el doctor
  final Map<String, int> _annotationCorrelatives = {};
  int _nextCorrelativeNumber = 1;
  final Map<String, BudgetItemModel> _discardedBudgetItems = {};

  int _getOrAssignCorrelative(String id) {
    if (!_annotationCorrelatives.containsKey(id)) {
      _annotationCorrelatives[id] = _nextCorrelativeNumber++;
    }
    return _annotationCorrelatives[id]!;
  }
  String? _editError; // O-094: Error de edición de hallazgo
  bool _isSavingReview = false;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? RadiographRepository();
    final dio = Dio();
    const storage = FlutterSecureStorage();
    _treatmentRepository = widget.treatmentRepository ?? TreatmentRepository(dio: dio, secureStorage: storage);
    _budgetRepository = widget.budgetRepository ?? BudgetRepository(dio: dio, secureStorage: storage);
    _transformCtrl = widget.transformationController ?? TransformationController();
    _zoomAnimCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );

    if (widget.initialAnalysis != null) {
      _analysis = widget.initialAnalysis;
      _isLoading = false;
      _initializeReviewStates();
    } else {
      _loadAnalysis();
    }
  }

  @override
  void didUpdateWidget(covariant O032AiPanoramicViewerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldRunId = oldWidget.initialAnalysis?['analysis_run_id']?.toString();
    final newRunId = widget.initialAnalysis?['analysis_run_id']?.toString();
    if (widget.radiographId != oldWidget.radiographId || oldRunId != newRunId) {
      _reviewedActions.clear();
      _manualSeverity.clear();
      _severityStatus.clear();
      _manualPriority.clear();
      _customDescriptions.clear();
      _annotationCorrelatives.clear();
      _nextCorrelativeNumber = 1;
      if (widget.initialAnalysis != null) {
        setState(() {
          _analysis = widget.initialAnalysis;
          _isLoading = false;
        });
        _initializeReviewStates();
      } else {
        setState(() {
          _analysis = null;
          _savedReview = null;
          _isLoading = true;
        });
        _loadAnalysis();
      }
    }
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    _zoomAnimation?.removeListener(_onZoomAnimUpdate);
    _zoomAnimCtrl.dispose();
    super.dispose();
  }

  List<dynamic> _getEffectiveRawCaries() {
    final exp = _analysis?['experimental_dual_roi_5ia'];
    if (exp is Map) {
      final v6 = exp['v6_multiscale'];
      if (v6 is Map && v6['enabled'] == true && v6['fused_caries_suspicions'] is List) {
        final fused = v6['fused_caries_suspicions'] as List;
        if (fused.isNotEmpty) return List<dynamic>.from(fused);
      }
    }
    return List<dynamic>.from(
      _analysis?['caries_suspicions'] ??
          _analysis?['caries_detections'] ??
          _analysis?['caries'] ??
          _analysis?['caries_findings'] ??
          [],
    );
  }

  int _resolveFindingClassId(dynamic f) {
    if (f is! Map) return -1;
    final rawCid = f['class_id'];
    if (rawCid is int) return rawCid;
    if (rawCid != null) {
      final parsed = int.tryParse(rawCid.toString());
      if (parsed != null) return parsed;
    }
    final cname = (f['finding_type'] ?? f['class_name'] ?? f['label'] ?? 'hallazgo').toString();
    return 10000 + cname.hashCode.abs() % 10000;
  }

  List<Map<String, dynamic>> _groupDetectedOtherFindings(List<dynamic> otherFindings) {
    final Map<int, Map<String, dynamic>> grouped = {};
    for (final f in otherFindings) {
      if (f is! Map) continue;
      final cid = _resolveFindingClassId(f);
      final cname = (f['finding_type'] ?? f['class_name'] ?? f['label'] ?? 'hallazgo').toString();
      final rawEs = f['display_name_es']?.toString().trim() ?? '';
      final displayEs = rawEs.isNotEmpty ? rawEs : DentalSpanishNomenclature.translateFinding(cname);
      final existing = grouped[cid];
      if (existing == null) {
        grouped[cid] = {
          'class_id': cid,
          'class_name': cname,
          'display_name_es': displayEs,
          'count': 1,
        };
      } else {
        existing['count'] = (existing['count'] as int) + 1;
      }
    }
    final out = grouped.values.toList();
    out.sort((a, b) => (b['count'] as int).compareTo(a['count'] as int));
    return out;
  }

  List<dynamic> _activeFilteredOtherFindings(List<dynamic> otherFindings) {
    if (!_showFindings || _hideAllAnnotations || _pureHeatmapMode) return [];
    return otherFindings.where((f) => !_disabledFindingClassIds.contains(_resolveFindingClassId(f))).toList();
  }

  String _buildSeverityAiLayerSubtitle() {
    final expRoot = _analysis?['experimental_dual_roi_5ia'];
    int expSuggestions = 0;
    if (expRoot is Map && expRoot['lesion_dual_roi_decisions'] is List) {
      for (final d in expRoot['lesion_dual_roi_decisions'] as List) {
        if (d is Map) {
          final sug = d['suggested_severity']?.toString().trim() ?? '';
          if (sug.isNotEmpty && sug != 'null') expSuggestions++;
        }
      }
    }
    int profCount = 0;
    _severityStatus.forEach((_, st) {
      if (st == 'PROFESSIONAL_CONFIRMED' || st == 'PROFESSIONAL_CORRECTED') {
        profCount++;
      }
    });
    final gateStatus = (_analysis?['clinical_governance']?['severity_status'] ?? 'BLOCKED_PROVENANCE').toString();
    if (expSuggestions > 0) {
      final base = 'QA Exp.: $expSuggestions sugerencia${expSuggestions == 1 ? '' : 's'} Dual-ROI · Gate clínica $gateStatus';
      return profCount > 0 ? '$base · $profCount revisada(s)' : base;
    }
    if (profCount > 0) {
      return 'Gate clínica: $gateStatus · $profCount revisada(s) por odontólogo';
    }
    return 'Estado: $gateStatus · Sin clasificación automática';
  }

  Widget _buildOtrosHallazgosLayerSection({
    required List<dynamic> otherFindings,
    required String keyPrefix,
    required VoidCallback onStateChanged,
    bool isDarkPanel = false,
  }) {
    final groups = _groupDetectedOtherFindings(otherFindings);
    final int totalCount = otherFindings.length;
    final int enabledClassCount = _showFindings
        ? groups.where((g) => !_disabledFindingClassIds.contains(g['class_id'] as int)).length
        : 0;
    int activeInstancesCount = 0;
    if (_showFindings) {
      for (final g in groups) {
        if (!_disabledFindingClassIds.contains(g['class_id'] as int)) {
          activeInstancesCount += (g['count'] as int);
        }
      }
    }
    final bool isAllOn = _showFindings && (groups.isEmpty || enabledClassCount == groups.length);
    final bool isPartial = _showFindings && groups.isNotEmpty && enabledClassCount > 0 && enabledClassCount < groups.length;
    final bool? triStateVal = isPartial ? null : isAllOn;

    final Color titleColor = isDarkPanel ? Colors.white : (Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF0F172A));
    final Color subtitleColor = isDarkPanel ? Colors.white70 : const Color(0xFF64748B);
    final String statusSubtitle = groups.isEmpty
        ? 'YOLO11-Findings V29: sin hallazgos detectados en esta placa'
        : isPartial
            ? 'Parcialmente activos ($activeInstancesCount de $totalCount en $enabledClassCount/${groups.length} clases)'
            : (isAllOn ? 'Todos activos (${groups.length} clase${groups.length == 1 ? '' : 's'} detectadas)' : 'Todos desactivados');

    void toggleMaster(bool turnOn) {
      if (turnOn) {
        _showFindings = true;
        _disabledFindingClassIds.clear();
      } else {
        _showFindings = false;
      }
      onStateChanged();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          key: Key('${keyPrefix}_layer_findings_header'),
          dense: isDarkPanel,
          contentPadding: isDarkPanel ? const EdgeInsets.symmetric(horizontal: 12) : null,
          leading: groups.isNotEmpty
              ? Checkbox(
                  key: Key('${keyPrefix}_findings_tristate'),
                  tristate: true,
                  value: triStateVal,
                  activeColor: const Color(0xFF8B5CF6),
                  onChanged: (_) => toggleMaster(!isAllOn),
                )
              : null,
          title: Text(
            'Otros Hallazgos ($totalCount)',
            style: TextStyle(
              fontSize: isDarkPanel ? 12 : 15,
              color: titleColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Text(
            statusSubtitle,
            style: TextStyle(fontSize: isDarkPanel ? 10 : 12, color: subtitleColor),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (groups.isNotEmpty)
                IconButton(
                  key: Key('${keyPrefix}_findings_expand_btn'),
                  icon: Icon(
                    _findingsAccordionExpanded ? Icons.expand_less : Icons.expand_more,
                    color: titleColor,
                    size: isDarkPanel ? 18 : 22,
                  ),
                  tooltip: 'Desplegar clases individuales',
                  onPressed: () {
                    _findingsAccordionExpanded = !_findingsAccordionExpanded;
                    onStateChanged();
                  },
                ),
              Switch(
                key: Key('${keyPrefix}_layer_findings'),
                value: isAllOn || isPartial,
                activeThumbColor: const Color(0xFF8B5CF6),
                onChanged: toggleMaster,
              ),
            ],
          ),
          onTap: groups.isNotEmpty
              ? () {
                  _findingsAccordionExpanded = !_findingsAccordionExpanded;
                  onStateChanged();
                }
              : null,
        ),
        if (_findingsAccordionExpanded && groups.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(left: isDarkPanel ? 20 : 28, right: 8, bottom: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: groups.map((g) {
                final int cid = g['class_id'] as int;
                final int cnt = g['count'] as int;
                final String labelEs = g['display_name_es'] as String;
                final String cname = g['class_name'] as String;
                final bool classActive = _showFindings && !_disabledFindingClassIds.contains(cid);
                return SwitchListTile(
                  key: Key('${keyPrefix}_finding_class_$cid'),
                  dense: true,
                  title: Text(
                    '$labelEs ($cnt)',
                    style: TextStyle(fontSize: isDarkPanel ? 11.5 : 13.5, color: titleColor, fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    cname,
                    style: TextStyle(fontSize: isDarkPanel ? 9.5 : 11, color: subtitleColor),
                  ),
                  value: classActive,
                  activeThumbColor: const Color(0xFFA78BFA),
                  onChanged: (val) {
                    if (val) {
                      if (!_showFindings) {
                        _showFindings = true;
                        _disabledFindingClassIds.clear();
                        for (final other in groups) {
                          final ocid = other['class_id'] as int;
                          if (ocid != cid) _disabledFindingClassIds.add(ocid);
                        }
                      } else {
                        _disabledFindingClassIds.remove(cid);
                      }
                    } else {
                      _disabledFindingClassIds.add(cid);
                      final anyLeft = groups.any((other) => !_disabledFindingClassIds.contains(other['class_id'] as int));
                      if (!anyLeft) {
                        _showFindings = false;
                      }
                    }
                    onStateChanged();
                  },
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  void _initializeReviewStates() {
    if (_analysis == null) return;
    final caries = _getEffectiveRawCaries();
    for (var c in caries) {
      final cid = c['caries_id']?.toString() ?? 'c';
      _getOrAssignCorrelative(cid);
      final int? rawFdi = int.tryParse(c['associated_fdi']?.toString() ?? '');
      // Si el hallazgo ya fue confirmado previamente o modificado, conservar ese estado; de lo contrario inicializar en PENDIENTE
      if (!_reviewedActions.containsKey(cid)) {
        final savedFindings = _savedReview?['findings_review'] as List<dynamic>? ??
            _savedReview?['reviewed_findings'] as List<dynamic>?;
        final savedMatch = savedFindings?.firstWhere(
          (f) => f is Map && (f['caries_id']?.toString() == cid || f['finding_id']?.toString() == cid),
          orElse: () => null,
        );
        if (savedMatch != null && savedMatch['action'] != null) {
          _reviewedActions[cid] = Map<String, dynamic>.from(savedMatch);
          final savedSev = savedMatch['severity']?.toString();
          if (savedSev != null && savedSev.trim().isNotEmpty && savedSev != 'null') {
            _manualSeverity[cid] = savedSev.trim();
            final String? origAi = _cleanNullableText(savedMatch['ai_severity']) ?? _getOriginalAiSeverity(c);
            final String? expSug = _cleanNullableText(savedMatch['experimental_suggested_severity']) ?? _getExperimentalSuggestedSeverity(cid);
            _severityStatus[cid] = _resolveProfessionalSeverityStatus(
              selectedSeverity: savedSev.trim(),
              originalAiSeverity: origAi,
              experimentalSuggestedSeverity: expSug,
              fallbackStatus: savedMatch['severity_status']?.toString(),
            );
          } else {
            _manualSeverity.remove(cid);
            final savedStatus = savedMatch['severity_status']?.toString();
            if (savedStatus != null && savedStatus.isNotEmpty) {
              _severityStatus[cid] = savedStatus;
            }
          }
          if (savedMatch['priority'] != null) {
            _manualPriority[cid] = savedMatch['priority'].toString();
          }
          if (savedMatch['custom_description'] != null || savedMatch['notes'] != null) {
            _customDescriptions[cid] = (savedMatch['custom_description'] ?? savedMatch['notes']).toString();
          }
        } else if (c['reviewed_action'] != null || c['status'] == 'CONFIRMED') {
          _reviewedActions[cid] = {
            'caries_id': cid,
            'action': c['reviewed_action']?.toString() ?? 'CONFIRMED',
            'tooth_fdi': rawFdi,
            'notes': 'Confirmado previamente por odontologo.',
          };
        } else {
          // Estado normal inicial segun Figma O-006: PENDIENTE
          _reviewedActions[cid] = {
            'caries_id': cid,
            'action': 'PENDING',
            'tooth_fdi': rawFdi,
            'notes': 'Pendiente de revision odontologica.',
          };
        }
      }

      if (_severityStatus[cid] != 'PROFESSIONAL_CONFIRMED' &&
          _severityStatus[cid] != 'PROFESSIONAL_CORRECTED') {
        final sevAssessment = c['severity_assessment'] as Map<String, dynamic>?;
        final pred = sevAssessment?['predicted_severity']?.toString();
        final status = sevAssessment?['status']?.toString();
        if (pred != null && pred.isNotEmpty && status == 'PREDICTED') {
          _manualSeverity[cid] = pred;
          _severityStatus[cid] = 'AI_PREDICTED';
        } else {
          // Sin clasificación automática ni autoadjudicación D1 cuando IA está bloqueada o sin clasificar
          _manualSeverity.remove(cid);
          if (status == 'BLOCKED_PROVENANCE' ||
              sevAssessment?['classification_enabled'] == false) {
            _severityStatus[cid] = 'BLOCKED_PROVENANCE';
          } else if (status == 'NOT_RUN' ||
              status == 'UNAVAILABLE' ||
              status == 'FAILED' ||
              status == 'ERROR' ||
              status == 'PROCESSING') {
            _severityStatus[cid] = status!;
          } else {
            _severityStatus[cid] = 'UNDETERMINED';
          }
        }
      }
    }

    // Restaurar tratamientos adicionales persistidos si no existen en memoria
    if (_additionalTreatments.isEmpty && _savedReview?['additional_treatments'] != null) {
      final savedTx = List<Map<String, dynamic>>.from(
        (_savedReview!['additional_treatments'] as List).map((e) => Map<String, dynamic>.from(e as Map))
      );
      _additionalTreatments.addAll(savedTx);
      for (var tx in savedTx) {
        final tid = tx['id']?.toString() ?? '';
        if (tid.isNotEmpty && !_reviewedActions.containsKey(tid)) {
          _reviewedActions[tid] = {
            'id': tid,
            'tooth_fdi': tx['tooth_fdi'] ?? (tx['tooth_number'] as int?),
            'action': tx['action'] ?? 'CONFIRMED',
            'procedure': tx['procedure'] ?? tx['name'],
            'price': tx['price'],
            'severity': tx['severity'],
            'severity_status': tx['severity_status'],
            'priority': tx['priority'] ?? 'MEDIA',
            'notes': tx['clinical_notes'] ?? tx['notes'],
          };
        }
      }
    }
    // Restaurar lesiones manuales persistidas si no existen en memoria
    if (_manualLesions.isEmpty && _savedReview?['manual_findings'] != null) {
      final savedManual = List<Map<String, dynamic>>.from(
        (_savedReview!['manual_findings'] as List).map((e) => Map<String, dynamic>.from(e as Map))
      );
      _manualLesions.addAll(savedManual);
    }

    // Estado inicial O-141: Ningún hallazgo seleccionado por defecto
    // Permite al odontólogo explorar el estado O-141 y seleccionar voluntariamente
  }

  String get _effectiveDentistName {
    if (widget.dentistName != null && widget.dentistName!.isNotEmpty) {
      return widget.dentistName!;
    }
    final fromAnalysis = _analysis?['dentist_name'] ?? _analysis?['professional_name'] ?? _analysis?['odontologist_name'];
    if (fromAnalysis != null && fromAnalysis.toString().isNotEmpty) {
      return fromAnalysis.toString();
    }
    final fromReview = _savedReview?['dentist_name'] ?? _savedReview?['professional_name'];
    if (fromReview != null && fromReview.toString().isNotEmpty) {
      return fromReview.toString();
    }
    return 'Dr. Carlos Valdivia QA';
  }

  String get _effectiveStudyDate {
    if (widget.studyDate != null && widget.studyDate!.isNotEmpty) {
      return widget.studyDate!;
    }
    final rawDate = _analysis?['created_at'] ?? _savedReview?['reviewed_at'];
    if (rawDate != null) {
      final parsed = DateTime.tryParse(rawDate.toString());
      if (parsed != null) {
        const months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
        final d = parsed.day.toString().padLeft(2, '0');
        final m = months[parsed.month - 1];
        final y = parsed.year;
        final h = parsed.hour.toString().padLeft(2, '0');
        final min = parsed.minute.toString().padLeft(2, '0');
        return '$d $m $y, $h:$min';
      }
    }
    return '08 nov 2026';
  }

  Future<void> _loadAnalysis() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    // Resolver URL de imagen original del estudio si no vino en el constructor
    if (widget.imageUrl.isEmpty && (_loadedImageUrl == null || _loadedImageUrl!.isEmpty)) {
      try {
        final radInfo = await _repository.getRadiographById(widget.radiographId);
        final rawUrl = radInfo?['image_url']?.toString();
        if (rawUrl != null && rawUrl.isNotEmpty && mounted) {
          setState(() {
            _loadedImageUrl = rawUrl;
          });
        }
      } catch (_) {}
    }

    try {
      final data = await _repository.getRadiographAnalysis(widget.radiographId);
      final rev = await _repository.getRadiographReview(widget.radiographId);
      if (mounted) {
        setState(() {
          _analysis = data;
          _savedReview = rev;
          _isLoading = false;
        });
        _initializeReviewStates();
      }
    } catch (e) {
      if (widget.isReadOnly) {
        // En modo solo lectura (paciente), no ejecutar re-análisis con IA
        if (mounted) {
          setState(() {
            _analysis = {
              'radiograph_id': widget.radiographId,
              'image_url': widget.imageUrl,
              'teeth': [],
              'caries_suspicions': [],
              'other_findings': [],
              'summary': {'findings_count': 0},
            };
            _isLoading = false;
          });
        }
        return;
      }
      // Si aún no está analizada (modo odontólogo), intentar analizarla
      try {
        final data = ApiConfig.experimental5iaQaEnabled
            ? await _repository.analyzeRadiographExperimentalQa(widget.radiographId)
            : ApiConfig.cloudResearch5iaOptInEnabled
                ? await _repository.analyzeRadiographCloudResearch5ia(widget.radiographId)
                : await _repository.analyzeRadiograph(widget.radiographId);
        if (mounted) {
          setState(() {
            _analysis = data;
            _isLoading = false;
          });
          _initializeReviewStates();
        }
      } catch (err) {
        if (mounted) {
          setState(() {
            _errorMessage = err.toString().replaceAll('Exception: ', '');
            _isLoading = false;
          });
        }
      }
    }
  }

  // O-156: Capas del Visor
  void _openLayersModal() {
    final rawCaries = _getEffectiveRawCaries();
    final caries = rawCaries.where((c) {
      final conf = _parseConfidence(c['confidence']);
      return conf >= _confidenceThreshold;
    }).toList();

    final Set<int> cariesFdiSet = {};
    for (final c in caries) {
      final raw = c['associated_fdi'] ?? c['tooth_fdi'] ?? c['fdi'];
      final parsed = int.tryParse(raw?.toString() ?? '');
      if (parsed != null) cariesFdiSet.add(parsed);
    }
    final Set<int> cariesFdiModalSet = {};
    for (final c in caries) {
      final raw = c['associated_fdi'] ?? c['tooth_fdi'] ?? c['fdi'];
      final parsed = int.tryParse(raw?.toString() ?? '');
      if (parsed != null) cariesFdiModalSet.add(parsed);
    }
    final otherFindings = List<dynamic>.from(_analysis?['other_findings'] ?? []);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.isDark(context) ? const Color(0xFF1E293B) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'O-156 · Capas del Visor',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const Divider(),

                    // Presets de visualización Figma O-156
                    const Text(
                      'MODOS PRINCIPALES (FIGMA O-156)',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B), letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          key: const Key('layer_mode_solo_radiografia'),
                          avatar: const Icon(Icons.image_outlined, size: 14),
                          label: const Text('Solo radiografía'),
                          onPressed: () {
                            setModalState(() {
                              _hideAllAnnotations = true;
                              _pureHeatmapMode = false;
                              _showHeatmapMasks = false;
                            });
                            setState(() {
                              _hideAllAnnotations = true;
                              _pureHeatmapMode = false;
                              _showHeatmapMasks = false;
                            });
                          },
                        ),
                        ActionChip(
                          key: const Key('layer_mode_radiografia_y_anotaciones'),
                          avatar: const Icon(Icons.layers_outlined, size: 14),
                          label: const Text('Radiografía y anotaciones'),
                          onPressed: () {
                            setModalState(() {
                              _hideAllAnnotations = false;
                              _pureHeatmapMode = false;
                              _showHeatmapMasks = false;
                              _showCaries = true;
                              _showCariesAssociatedFdi = true;
                            });
                            setState(() {
                              _hideAllAnnotations = false;
                              _pureHeatmapMode = false;
                              _showHeatmapMasks = false;
                              _showCaries = true;
                              _showCariesAssociatedFdi = true;
                            });
                          },
                        ),
                        ActionChip(
                          key: const Key('layer_mode_anotaciones_y_mapa'),
                          avatar: const Icon(Icons.blur_on_outlined, size: 14),
                          label: const Text('Anotaciones y mapa de calor'),
                          onPressed: () {
                            setModalState(() {
                              _hideAllAnnotations = false;
                              _pureHeatmapMode = false;
                              _showHeatmapMasks = true;
                              _showCaries = true;
                              _showCariesAssociatedFdi = true;
                            });
                            setState(() {
                              _hideAllAnnotations = false;
                              _pureHeatmapMode = false;
                              _showHeatmapMasks = true;
                              _showCaries = true;
                              _showCariesAssociatedFdi = true;
                            });
                          },
                        ),
                        ActionChip(
                          key: const Key('layer_mode_solo_mapa'),
                          avatar: const Icon(Icons.gradient_outlined, size: 14),
                          label: const Text('Solo mapa de calor'),
                          onPressed: () {
                            setModalState(() {
                              _hideAllAnnotations = false;
                              _pureHeatmapMode = true;
                              _showHeatmapMasks = true;
                              _showTeeth = false;
                              _showCaries = false;
                            });
                            setState(() {
                              _hideAllAnnotations = false;
                              _pureHeatmapMode = true;
                              _showHeatmapMasks = true;
                              _showTeeth = false;
                              _showCaries = false;
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Divider(),
                    SwitchListTile(
                      key: const Key('modal_layer_caries_fdi'),
                      title: Text('FDI con sospecha de caries (${cariesFdiModalSet.length} pieza${cariesFdiModalSet.length == 1 ? '' : 's'})'),
                      subtitle: const Text('Identificador y caja de piezas con sospecha activa (ej: FDI 22)'),
                      value: _showCariesAssociatedFdi,
                      activeThumbColor: const Color(0xFF38BDF8),
                      onChanged: (v) {
                        setModalState(() => _showCariesAssociatedFdi = v);
                        setState(() => _showCariesAssociatedFdi = v);
                      },
                    ),
                    SwitchListTile(
                      key: const Key('modal_layer_teeth'),
                      title: const Text('Dientes FDI (32 piezas)'),
                      subtitle: const Text('YOLO11-Tooth: Cajas delimitadoras completas con nomenclatura FDI'),
                      value: _showTeeth,
                      activeThumbColor: const Color(0xFF38BDF8),
                      onChanged: (v) {
                        setModalState(() => _showTeeth = v);
                        setState(() => _showTeeth = v);
                      },
                    ),
                    SwitchListTile(
                      key: const Key('modal_layer_caries'),
                      title: const Text('Lesiones de Caries'),
                      subtitle: const Text('YOLO11-Caries: Cajas ámbar de detección primaria'),
                      value: _showCaries,
                      activeThumbColor: const Color(0xFFF59E0B),
                      onChanged: (v) {
                        setModalState(() => _showCaries = v);
                        setState(() => _showCaries = v);
                      },
                    ),
                    SwitchListTile(
                      key: const Key('modal_layer_masks'),
                      title: const Text('Mapa de Calor / Máscaras U-Net (O-142)'),
                      subtitle: const Text('Attention U-Net: Polígonos magenta de segmentación semántica'),
                      value: _showHeatmapMasks,
                      activeThumbColor: const Color(0xFFEC4899),
                      onChanged: (v) {
                        setModalState(() => _showHeatmapMasks = v);
                        setState(() => _showHeatmapMasks = v);
                      },
                    ),
                    _buildOtrosHallazgosLayerSection(
                      otherFindings: otherFindings,
                      keyPrefix: 'modal',
                      onStateChanged: () {
                        setModalState(() {});
                        setState(() {});
                      },
                    ),
                    SwitchListTile(
                      key: const Key('modal_layer_severity'),
                      title: const Text('Severidad IA (EfficientNet-B0)'),
                      subtitle: Text(_buildSeverityAiLayerSubtitle()),
                      value: _showSeverityAi,
                      activeThumbColor: const Color(0xFF10B981),
                      onChanged: (v) {
                        setModalState(() => _showSeverityAi = v);
                        setState(() => _showSeverityAi = v);
                      },
                    ),
                    const Divider(),
                    SwitchListTile(
                      key: const Key('modal_layer_hide_all'),
                      title: const Text('Ocultar todas las anotaciones (O-144)'),
                      subtitle: const Text('Visualizar exclusivamente la placa pura en alta resolución'),
                      value: _hideAllAnnotations,
                      activeThumbColor: const Color(0xFF0284C7),
                      onChanged: (v) {
                        setModalState(() => _hideAllAnnotations = v);
                        setState(() => _hideAllAnnotations = v);
                      },
                    ),
                    SwitchListTile(
                      key: const Key('modal_layer_pure_heatmap'),
                      title: const Text('Mapa de Calor sin anotaciones (O-161)'),
                      subtitle: const Text('Muestra polígonos U-Net sin cajas ni textos'),
                      value: _pureHeatmapMode,
                      activeThumbColor: const Color(0xFFEC4899),
                      onChanged: (v) {
                        setModalState(() {
                          _pureHeatmapMode = v;
                          if (v) {
                            _showHeatmapMasks = true;
                            _showTeeth = false;
                            _showCaries = false;
                          }
                        });
                        setState(() {
                          _pureHeatmapMode = v;
                          if (v) {
                            _showHeatmapMasks = true;
                            _showTeeth = false;
                            _showCaries = false;
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // O-064 / O-140: Filtro de Confianza
  void _openConfidenceFilterModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.isDark(context) ? const Color(0xFF1E293B) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'O-064 · Filtro de Confianza (O-140)',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Muestra únicamente hallazgos con confianza mínima igual o superior a ${(_confidenceThreshold * 100).toInt()}%',
                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 16),
                  Slider(
                    key: const Key('confidence_slider'),
                    value: _confidenceThreshold.clamp(0.15, 0.95),
                    min: 0.15,
                    max: 0.95,
                    divisions: 16,
                    label: '${(_confidenceThreshold * 100).toInt()}%',
                    onChanged: (val) {
                      setModalState(() => _confidenceThreshold = val);
                      setState(() => _confidenceThreshold = val);
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: const [
                      Text('15% (Sensible)', style: TextStyle(fontSize: 11, color: Colors.grey)),
                      Text('50% (Equilibrado)', style: TextStyle(fontSize: 11, color: Colors.grey)),
                      Text('95% (Específico)', style: TextStyle(fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Aplicar Filtro'),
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

  // O-163: Radiografía Ampliada Horizontal (Pantalla Completa Landscape)
  Future<void> _enterFullscreenLandscape() async {
    if (mounted) {
      setState(() {
        _isFullscreenExpanded = true;
        _isLandscapeLayersOpen = false;
      });
    }
    try {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } catch (_) {}
  }

  Future<void> _exitFullscreenLandscape() async {
    if (mounted) {
      setState(() {
        _isFullscreenExpanded = false;
        _isLandscapeLayersOpen = false;
      });
    }
    try {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    } catch (_) {}
  }

  void _toggleFullscreenMode() {
    if (_isFullscreenExpanded) {
      _exitFullscreenLandscape();
    } else {
      _enterFullscreenLandscape();
    }
  }

  // O-160: Añadir Lesión Manualmente
  void _openAddManualLesionDialog() {
    final fdiCtrl = TextEditingController(text: '37');
    String lesionType = 'Caries Dental';
    final notesCtrl = TextEditingController(text: 'Lesión detectada en inspección clínica no capturada por IA.');

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('O-160 · Añadir Lesión Manualmente'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Registra una sospecha clínica identificada por el odontólogo no detectada por la IA.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: fdiCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Pieza FDI (11 a 48)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: lesionType,
                  decoration: const InputDecoration(labelText: 'Tipo de Hallazgo'),
                  items: const [
                    DropdownMenuItem(value: 'Caries Dental', child: Text('Caries Dental')),
                    DropdownMenuItem(value: 'Desgaste / Erosión', child: Text('Desgaste / Erosión')),
                    DropdownMenuItem(value: 'Fractura Dental', child: Text('Fractura Dental')),
                    DropdownMenuItem(value: 'Lesión Periapical', child: Text('Lesión Periapical')),
                  ],
                  onChanged: (v) => lesionType = v ?? lesionType,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'Nota Clínica'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () {
                final toothNum = int.tryParse(fdiCtrl.text.trim());
                if (toothNum == null || toothNum < 11 || toothNum > 48) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Pieza FDI inválida (debe ser entre 11 y 48).')),
                  );
                  return;
                }
                final newId = 'manual_${DateTime.now().millisecondsSinceEpoch}';
                setState(() {
                  _manualLesions.add({
                    'caries_id': newId,
                    'tooth_fdi': toothNum,
                    'finding_type': lesionType,
                    'confidence': 1.0,
                    'is_manual': true,
                    'notes': notesCtrl.text.trim(),
                  });
                  _reviewedActions[newId] = {
                    'caries_id': newId,
                    'action': 'CONFIRMED',
                    'tooth_fdi': toothNum,
                    'notes': notesCtrl.text.trim(),
                  };
                  _selectedFindingId = newId;
                });
                Navigator.pop(ctx);
              },
              child: const Text('Añadir al Plan'),
            ),
          ],
        );
      },
    );
  }

  // O-065: Revisión de Hallazgos y Auditoría Clínica (Historial de Solo Lectura según Figma)
  void _openReviewFindingsModal() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => O065FindingsReviewScreen(
          radiographId: widget.radiographId,
          patientId: widget.patientId,
          patientName: widget.patientName,
          analysisData: _analysis,
          reviewedActions: _reviewedActions,
          manualSeverity: _manualSeverity,
          severityStatus: _severityStatus,
          manualPriority: _manualPriority,
          customDescriptions: _customDescriptions,
          manualLesions: _manualLesions,
          additionalTreatments: _additionalTreatments,
          repository: _repository,
          initialSavedReview: _savedReview,
        ),
      ),
    );
  }

  // O-068: Validación Clínica Final y Transición a Tratamiento

  // =========================================================================
  // CONSUMO CENTRALIZADO DE PRIORIDAD ANATÓMICA V6 (MOTOR BACKEND ÚNICO)
  // =========================================================================
  Map<String, dynamic> _calculateFindingPriority(Map<String, dynamic> finding, int toothFdi) {
    final cid = finding['caries_id']?.toString() ?? 'c';
    if (_manualPriority.containsKey(cid) && _manualPriority[cid] != null) {
      final level = _manualPriority[cid]!;
      return {
        'level': level,
        'reason': 'Prioridad profesional: $level (modificada por odontólogo)',
        'is_manual': true,
      };
    }

    final backendPrio = finding['anatomical_priority'];
    if (backendPrio is Map && backendPrio['level'] != null) {
      return {
        'level': backendPrio['level'].toString(),
        'reason': backendPrio['reason_text']?.toString() ?? 'Prioridad calculada por motor anatómico V6.',
        'reason_code': backendPrio['reason_code']?.toString(),
        'responsible_class_name': backendPrio['responsible_class_name']?.toString(),
        'responsible_display_name_es': backendPrio['responsible_display_name_es']?.toString(),
        'relative_distance': backendPrio['relative_distance'],
        'distance_mode': backendPrio['distance_mode']?.toString(),
        'direction_relation': backendPrio['direction_relation']?.toString(),
        'is_manual': false,
      };
    }

    return {
      'level': 'Baja',
      'reason': 'Prioridad baja: análisis sin evaluación anatómica V6 o sin hallazgos complementarios relevantes',
      'is_manual': false,
    };
  }

  // =========================================================================
  // GOBERNANZA DE SEVERIDAD CLÍNICA (D1, D2, D3, D4) SEGÚN FIGMA O-141 / O-006
  // =========================================================================
  String? _getFindingSeverityValue(String cid, Map<String, dynamic> c) {
    final manual = _manualSeverity[cid];
    if (manual != null && manual.trim().isNotEmpty && manual != 'null') {
      return manual.trim();
    }
    final sevAssessment = c['severity_assessment'] as Map<String, dynamic>?;
    final pred = sevAssessment?['predicted_severity']?.toString();
    final status = sevAssessment?['status']?.toString();
    if (pred != null && pred.isNotEmpty && status == 'PREDICTED') {
      return pred;
    }
    return null;
  }

  String? _getOriginalAiSeverity(Map<String, dynamic> c) {
    final sevAssessment = c['severity_assessment'] as Map<String, dynamic>?;
    final pred = sevAssessment?['predicted_severity']?.toString().trim();
    final status = sevAssessment?['status']?.toString();
    if (pred != null && pred.isNotEmpty && pred != 'null' && status == 'PREDICTED') {
      return pred;
    }
    return null;
  }

  Map<String, dynamic>? _getExperimentalDecisionForCaries(String cid) {
    final expRoot = _analysis?['experimental_dual_roi_5ia'];
    if (expRoot is! Map) return null;
    final decisions = expRoot['lesion_dual_roi_decisions'];
    if (decisions is! List) return null;
    for (final d in decisions) {
      if (d is Map && d['detection_id']?.toString() == cid) {
        return Map<String, dynamic>.from(d);
      }
    }
    return null;
  }

  String? _getExperimentalSuggestedSeverity(String cid) {
    final dec = _getExperimentalDecisionForCaries(cid);
    final sug = dec?['suggested_severity']?.toString().trim();
    if (sug != null && sug.isNotEmpty && sug != 'null') return sug;
    return null;
  }

  String? _cleanNullableText(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (s.isEmpty || s == 'null') return null;
    return s;
  }

  String _formatSelectionReasonLabel(Map<String, dynamic> dec) {
    final reason = dec['selection_reason']?.toString() ?? '';
    switch (reason) {
      case 'HIGHER_CONFIDENCE_A':
        return 'mayor confianza ROI Dental';
      case 'HIGHER_CONFIDENCE_B':
        return 'mayor confianza ROI Focal';
      case 'EQUAL_CONFIDENCE_HIGHER_SEVERITY_A':
      case 'EQUAL_CONFIDENCE_HIGHER_SEVERITY_B':
        return 'empate de confianza -> mayor severidad';
      case 'EXACT_AGREEMENT':
        return 'acuerdo exacto';
      default:
        return reason.isNotEmpty ? reason : 'mayor confianza y desempate por severidad';
    }
  }

  String _resolveProfessionalSeverityStatus({
    required String? selectedSeverity,
    required String? originalAiSeverity,
    required String? experimentalSuggestedSeverity,
    String? fallbackStatus,
  }) {
    final cleanSev = _cleanNullableText(selectedSeverity);
    if (cleanSev == null) {
      return fallbackStatus ?? 'UNDETERMINED';
    }
    final cleanAi = _cleanNullableText(originalAiSeverity);
    if (cleanAi != null) {
      return cleanSev != cleanAi ? 'PROFESSIONAL_CORRECTED' : 'PROFESSIONAL_CONFIRMED';
    }
    final cleanExp = _cleanNullableText(experimentalSuggestedSeverity);
    if (cleanExp != null) {
      return cleanSev != cleanExp ? 'PROFESSIONAL_CORRECTED' : 'PROFESSIONAL_CONFIRMED';
    }
    return fallbackStatus ?? 'PROFESSIONAL_CONFIRMED';
  }

  Map<String, dynamic>? _buildExperimentalReferenceAudit(String cid) {
    final dec = _getExperimentalDecisionForCaries(cid);
    if (dec == null) return null;
    final roiA = dec['roi_a'] is Map ? Map<String, dynamic>.from(dec['roi_a'] as Map) : null;
    final roiB = dec['roi_b'] is Map ? Map<String, dynamic>.from(dec['roi_b'] as Map) : null;
    final expRoot = _analysis?['experimental_dual_roi_5ia'];
    return {
      'experimental_status': dec['experimental_status'] ?? 'EXPERIMENTAL_QA_ONLY_UNVALIDATED',
      'clinical_gate_preserved': dec['clinical_gate_preserved'] ?? 'BLOCKED_PROVENANCE',
      'analysis_run_id': dec['analysis_run_id'] ?? _analysis?['analysis_run_id'],
      'experimental_internal_run_id': dec['experimental_internal_run_id'] ?? (expRoot is Map ? expRoot['experimental_internal_run_id'] : null),
      'policy_id': dec['policy_id'] ?? 'DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1',
      'policy_version': dec['policy_version'] ?? '1.0.0',
      'suggested_severity': dec['suggested_severity'],
      'selected_confidence': dec['selected_confidence'],
      'selected_branch': dec['selected_branch'],
      'selected_strategy': dec['selected_strategy'],
      'selection_reason': dec['selection_reason'],
      'confidence_difference': dec['confidence_difference'],
      'severity_difference': dec['severity_difference'],
      'concordance_status': dec['concordance_status'],
      'major_discrepancy_flag': dec['major_discrepancy_flag'],
      'abstention_reason': dec['abstention_reason'],
      'efficientnet_version': dec['efficientnet_version'],
      'efficientnet_sha256': dec['efficientnet_sha256'],
      'roi_a_strategy': roiA?['strategy'],
      'roi_a_prediction': roiA?['predicted_class'] ?? roiA?['inference']?['predicted_class'],
      'roi_a_confidence': roiA?['confidence_uncalibrated'] ?? roiA?['inference']?['confidence'],
      'roi_b_strategy': roiB?['strategy'],
      'roi_b_prediction': roiB?['predicted_class'] ?? roiB?['inference']?['predicted_class'],
      'roi_b_confidence': roiB?['confidence_uncalibrated'] ?? roiB?['inference']?['confidence'],
    };
  }

  String? _resolveSeveritySource(String? sev, String sevStatus, String? aiSev) {
    if (sev == null || sev.trim().isEmpty || sev == 'null') {
      return null;
    }
    if (sevStatus == 'AI_PREDICTED' &&
        aiSev != null &&
        sev.trim() == aiSev.trim()) {
      return 'IA';
    }
    return 'ODONTOLOGO';
  }

  String _getFindingSeverityStatus(String cid, Map<String, dynamic> c) {
    if (_severityStatus.containsKey(cid)) {
      return _severityStatus[cid]!;
    }
    final sevAssessment = c['severity_assessment'] as Map<String, dynamic>?;
    final st = sevAssessment?['status']?.toString();
    if (st == 'NOT_RUN' ||
        st == 'UNAVAILABLE' ||
        st == 'FAILED' ||
        st == 'ERROR' ||
        st == 'PROCESSING' ||
        st == 'BLOCKED_PROVENANCE') {
      return st!;
    }
    if (sevAssessment?['classification_enabled'] == false) {
      return 'BLOCKED_PROVENANCE';
    }
    return 'UNDETERMINED';
  }

  // =========================================================================
  // DESCRIPCIÓN CLÍNICA EN ESPAÑOL CON DATOS REALES (SECCIÓN 7)
  // =========================================================================
  String _generateFindingDescription(Map<String, dynamic> finding, int toothFdi) {
    final cid = finding['caries_id']?.toString() ?? 'c';
    if (_customDescriptions.containsKey(cid) && _customDescriptions[cid]!.trim().isNotEmpty) {
      return _customDescriptions[cid]!;
    }
    final conf = _parseConfidence(finding['confidence']);
    final confFormatted = DentalSpanishNomenclature.formatConfidence(conf);
    final hasMask = finding['segmentation_mask'] != null;
    final maskText = hasMask ? ' Attention U-Net generó una delimitación de la región sospechosa.' : '';
    final locText = toothFdi > 0 ? 'localizada en la pieza $toothFdi' : 'pendiente de asignación FDI por el odontólogo';
    String baseDesc = 'Posible lesión cariosa $locText, identificada por YOLO11-Caries con una confianza del $confFormatted.$maskText';
    final expDec = _getExperimentalDecisionForCaries(cid);
    if (expDec != null) {
      final roiAPred = (expDec['roi_a']?['predicted_class'] ?? expDec['roi_a']?['inference']?['predicted_class'])?.toString() ?? 'N/D';
      final roiBPred = (expDec['roi_b']?['predicted_class'] ?? expDec['roi_b']?['inference']?['predicted_class'])?.toString() ?? 'N/D';
      final sug = expDec['suggested_severity']?.toString();
      final policy = expDec['policy_id']?.toString() ?? 'DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1';
      final discNote = expDec['major_discrepancy_flag'] == true ? ' Discrepancia mayor entre ROI dental y focal.' : '';
      final selConfNum = expDec['selected_confidence'] as num?;
      final confTag = selConfNum != null ? ' (conf. ${(selConfNum.toDouble() * 100).toStringAsFixed(1)}% · ${_formatSelectionReasonLabel(expDec)})' : '';
      if (sug != null && sug.isNotEmpty && sug != 'null') {
        baseDesc += ' Sugerencia experimental QA ($policy): $sug$confTag (ROI Dental: $roiAPred · ROI Focal: $roiBPred).$discNote';
      } else {
        final absReason = expDec['abstention_reason']?.toString() ?? 'ABSTAINED';
        baseDesc += ' Sugerencia experimental QA: abstención ($absReason; ROI Dental: $roiAPred · ROI Focal: $roiBPred).';
      }
    }
    return '$baseDesc Requiere confirmación odontológica.';
  }

  // =========================================================================
  // ACCIONES CLÍNICAS: ACEPTAR, DESCARTAR, TRANSICIONES (SECCIÓN 8)
  // =========================================================================
  Future<void> _excludeBudgetItem(String itemId, String procName, int fdi, double price) async {
    try {
      final budgets = await _budgetRepository.getPatientBudgets(widget.patientId);
      final draftBudgets = budgets.where((b) =>
        b.status == 'DRAFT' &&
        ((widget.radiographId.isNotEmpty && b.radiographId == widget.radiographId) ||
         (_analysis?['analysis_id'] != null && b.analysisId == _analysis!['analysis_id'].toString()))
      ).toList();
      if (draftBudgets.isNotEmpty) {
        final activeDraft = draftBudgets.first;
        final removedItem = activeDraft.items.firstWhere(
          (it) => it.id == itemId,
          orElse: () => BudgetItemModel(
            id: itemId,
            procedureName: procName,
            toothNumber: fdi,
            unitPrice: price,
            quantity: 1,
            subtotal: price,
          ),
        );
        _discardedBudgetItems[itemId] = removedItem;
        final updatedItems = activeDraft.items.where((it) => it.id != itemId).toList();
        await _budgetRepository.updateBudget(
          budgetId: activeDraft.id,
          radiographId: widget.radiographId,
          analysisId: _analysis?['analysis_id']?.toString() ?? widget.radiographId,
          items: updatedItems,
        );
      }
    } catch (e) {
      debugPrint('[O-006] Error al excluir ítem del presupuesto: $e');
    }
  }

  Future<void> _restoreBudgetItem(String itemId, String procName, int fdi, double price, [String? notes]) async {
    try {
      final budgets = await _budgetRepository.getPatientBudgets(widget.patientId);
      final draftBudgets = budgets.where((b) =>
        b.status == 'DRAFT' &&
        ((widget.radiographId.isNotEmpty && b.radiographId == widget.radiographId) ||
         (_analysis?['analysis_id'] != null && b.analysisId == _analysis!['analysis_id'].toString()))
      ).toList();
      if (draftBudgets.isNotEmpty) {
        final activeDraft = draftBudgets.first;
        final alreadyPresent = activeDraft.items.any((it) => it.id == itemId);
        if (!alreadyPresent) {
          final itemToRestore = _discardedBudgetItems[itemId] ?? BudgetItemModel(
            id: itemId,
            procedureName: procName,
            toothNumber: fdi,
            unitPrice: price,
            quantity: 1,
            subtotal: price,
            notes: notes,
          );
          final updatedItems = [...activeDraft.items, itemToRestore];
          await _budgetRepository.updateBudget(
            budgetId: activeDraft.id,
            radiographId: widget.radiographId,
            analysisId: _analysis?['analysis_id']?.toString() ?? widget.radiographId,
            items: updatedItems,
          );
          _discardedBudgetItems.remove(itemId);
        }
      }
    } catch (e) {
      debugPrint('[O-006] Error al restaurar ítem en presupuesto: $e');
    }
  }

  Future<void> _addOrUpdateBudgetItem(
    String itemId,
    String procName,
    int fdi,
    double price, [
    String? notes,
  ]) async {
    try {
      final budgets = await _budgetRepository.getPatientBudgets(widget.patientId);
      final draftBudgets = budgets.where((b) =>
        b.status == 'DRAFT' &&
        ((widget.radiographId.isNotEmpty && b.radiographId == widget.radiographId) ||
         (_analysis?['analysis_id'] != null && b.analysisId == _analysis!['analysis_id'].toString()))
      ).toList();
      TreatmentBudgetModel activeDraft;
      if (draftBudgets.isEmpty) {
        activeDraft = await _budgetRepository.createBudget(
          patientId: widget.patientId,
          radiographId: widget.radiographId,
          analysisId: _analysis?['analysis_id']?.toString() ?? widget.radiographId,
          title: 'Presupuesto Inicial · ${widget.patientName}',
          items: [],
        );
      } else {
        activeDraft = draftBudgets.first;
      }
      final existingIndex = activeDraft.items.indexWhere((it) => it.id == itemId);
      final newItem = BudgetItemModel(
        id: itemId,
        procedureName: procName,
        toothNumber: fdi,
        unitPrice: price,
        quantity: 1,
        subtotal: price,
        notes: notes,
      );
      final updatedItems = List<BudgetItemModel>.from(activeDraft.items);
      if (existingIndex >= 0) {
        updatedItems[existingIndex] = newItem;
      } else {
        updatedItems.add(newItem);
      }
      await _budgetRepository.updateBudget(
        budgetId: activeDraft.id,
        items: updatedItems,
      );
      _discardedBudgetItems.remove(itemId);
    } catch (e) {
      debugPrint('[O-006] Error al agregar/actualizar ítem en presupuesto: $e');
    }
  }

  void _acceptFinding(String cariesId, int toothFdi) {
    final prev = _reviewedActions[cariesId] ?? {};
    final prevAction = prev['action'] ?? 'PENDING';
    final prevVisualStatus = prev['visual_status'] ?? 'PENDING';
    if (prevAction == 'CONFIRMED' && prevVisualStatus == 'ACCEPTED') {
      return; // Ya está confirmada y con estado visual aceptado, evitar operaciones duplicadas
    }

    final procName = prev['procedure']?.toString();
    final hasProcedure = procName != null && procName.trim().isNotEmpty;

    // CASO B: NO EXISTE PROCEDIMIENTO ASOCIADO -> Abrir selector flotante de catálogo
    if (!hasProcedure) {
      final rawCaries = _getEffectiveRawCaries();
      final finding = rawCaries.firstWhere(
        (c) => (c['caries_id'] ?? c['id'])?.toString() == cariesId,
        orElse: () => {'caries_id': cariesId, 'tooth_fdi': toothFdi, 'finding_type': 'Posible lesión cariosa'},
      );
      _openSelectTreatmentModalForFinding(cariesId, toothFdi, Map<String, dynamic>.from(finding));
      return;
    }

    // CASO A: YA EXISTE PROCEDIMIENTO ASOCIADO -> Confirmar inmediatamente
    final wasDiscarded = prevAction == 'DISCARDED';
    setState(() {
      final historyList = List<Map<String, dynamic>>.from(prev['history'] ?? []);
      historyList.add({
        'from': prevVisualStatus,
        'to': 'CONFIRMED',
        'timestamp': DateTime.now().toIso8601String(),
        'by': 'odontologo',
      });
      _reviewedActions[cariesId] = {
        ...prev,
        'caries_id': cariesId,
        'action': 'CONFIRMED',
        'visual_status': 'ACCEPTED',
        'tooth_fdi': toothFdi,
        'notes': wasDiscarded
            ? 'Restaurado a confirmado por odontólogo tras descarte previo.'
            : (prev['notes'] ?? 'Confirmado por odontólogo en revisión clínica.'),
        'reviewed_at': DateTime.now().toIso8601String(),
        'history': historyList,
      };
    });

    final price = (prev['price'] as num?)?.toDouble() ?? 0.0;
    _restoreBudgetItem(cariesId, procName, toothFdi, price, prev['notes']?.toString());

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Pieza $toothFdi: Hallazgo confirmado formalmente.'),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF16A34A),
      ),
    );
  }

  void _discardFinding(String cariesId, int toothFdi) {
    final prevAction = _reviewedActions[cariesId]?['action'] ?? 'PENDING';
    final prevVisualStatus = _reviewedActions[cariesId]?['visual_status'] ?? 'PENDING';
    if (prevAction == 'DISCARDED' && prevVisualStatus == 'DISCARDED') {
      return; // Ya está descartada, evitar operaciones duplicadas
    }
    final prev = _reviewedActions[cariesId] ?? {};
    setState(() {
      final historyList = List<Map<String, dynamic>>.from(prev['history'] ?? []);
      historyList.add({
        'from': prevAction,
        'to': 'DISCARDED',
        'timestamp': DateTime.now().toIso8601String(),
        'by': 'odontologo',
      });
      _reviewedActions[cariesId] = {
        ...prev,
        'caries_id': cariesId,
        'action': 'DISCARDED',
        'visual_status': 'DISCARDED',
        'tooth_fdi': toothFdi,
        'notes': 'Descartado en inspección clínica (falso positivo o artefacto).',
        'reviewed_at': DateTime.now().toIso8601String(),
        'history': historyList,
      };
      if (_selectedFindingId == cariesId) {
        _selectedFindingId = null;
      }
    });

    final procName = prev['procedure']?.toString();
    if (procName != null && procName.isNotEmpty) {
      final price = (prev['price'] as num?)?.toDouble() ?? 0.0;
      _excludeBudgetItem(cariesId, procName, toothFdi, price);
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Pieza $toothFdi: Hallazgo descartado (excluido del plan).'),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFFDC2626),
      ),
    );
  }

  Future<void> _editAiFinding(String cariesId, Map<String, dynamic> finding) async {
    final current = _reviewedActions[cariesId] ?? {};
    final currentFdi = (current['tooth_fdi'] as int?) ??
        int.tryParse(finding['associated_fdi']?.toString() ?? finding['tooth_fdi']?.toString() ?? '') ??
        _selectedToothFdi;
    final currentSev = _manualSeverity[cariesId] ?? _getFindingSeverityValue(cariesId, finding);
    final currentPrio = _manualPriority[cariesId] ?? (_calculateFindingPriority(finding, currentFdi ?? 0)['level'] as String);
    // Priorizar la última descripción profesional guardada; si nunca se editó, precargar la descripción mostrada por la IA
    final initialClinicalNote = _customDescriptions.containsKey(cariesId) && _customDescriptions[cariesId]!.trim().isNotEmpty
        ? _customDescriptions[cariesId]!
        : _generateFindingDescription(finding, currentFdi ?? 0);

    final hasProcedure = current['procedure'] != null && current['procedure'].toString().isNotEmpty;

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (ctx) => O009AddTreatmentScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          analysisId: _analysis?['analysis_id']?.toString() ?? widget.radiographId,
          initialToothFdi: currentFdi ?? 0,
          initialSeverity: currentSev,
          initialPriority: currentPrio,
          isEditMode: true,
          isAiFinding: true,
          customAppBarTitle: 'Editar Hallazgo y Tratamiento',
          existingTreatmentId: cariesId,
          initialProcedureName: hasProcedure ? current['procedure']?.toString() : null,
          initialProcedureId: hasProcedure ? current['procedure_id']?.toString() : null,
          initialPrice: hasProcedure ? (current['price'] as num?)?.toDouble() : null,
          initialDurationValue: hasProcedure ? (current['duration_value'] as int?) : null,
          initialDurationUnit: hasProcedure ? current['duration_unit']?.toString() : null,
          initialNotes: initialClinicalNote,
          associatedFindingId: cariesId,
          treatmentRepository: _treatmentRepository,
          budgetRepository: _budgetRepository,
          radiographAnalysis: _analysis,
          radiographImageUrl: widget.imageUrl,
          reviewedActions: _reviewedActions,
          radiographRepository: _repository,
        ),
      ),
    );

    if (result != null && mounted) {
      final newFdi = int.tryParse(result['tooth_fdi']?.toString() ?? '') ?? currentFdi;
      final String? newSev = result['severity']?.toString();
      final bool hasValidSev = newSev != null && newSev.trim().isNotEmpty && newSev != 'null';
      final newPrio = result['priority']?.toString() ?? currentPrio;
      final newNotes = result['notes']?.toString().trim() ?? '';
      final procName = result['procedure']?.toString();
      final procId = result['procedure_id']?.toString();
      final price = (result['price'] as num?)?.toDouble();
      final durationVal = result['duration_value'] as int?;
      final durationUnit = result['duration_unit']?.toString();

      final currentProc = hasProcedure ? current['procedure']?.toString() : null;
      final currentProcId = hasProcedure ? current['procedure_id']?.toString() : null;
      final currentPrice = hasProcedure ? (current['price'] as num?)?.toDouble() : null;
      final currentDurationVal = hasProcedure ? (current['duration_value'] as int?) : null;
      final currentDurationUnit = hasProcedure ? current['duration_unit']?.toString() : null;

      final bool notesChanged = newNotes.isNotEmpty && newNotes != initialClinicalNote.trim();
      final bool fdiChanged = newFdi != currentFdi;
      final bool sevChanged = (hasValidSev ? newSev : null) != currentSev;
      final bool prioChanged = newPrio != currentPrio;
      final bool procChanged = (procName ?? '') != (currentProc ?? '');
      final bool procIdChanged = (procId ?? '') != (currentProcId ?? '');
      final bool priceChanged = price != currentPrice;
      final bool durationValChanged = durationVal != currentDurationVal;
      final bool durationUnitChanged = (durationUnit ?? '') != (currentDurationUnit ?? '');

      final bool hasChanged = fdiChanged ||
          sevChanged ||
          prioChanged ||
          notesChanged ||
          procChanged ||
          procIdChanged ||
          priceChanged ||
          durationValChanged ||
          durationUnitChanged;

      final prevVisualStatus = current['visual_status']?.toString() ?? 'PENDING';
      final newVisualStatus = hasChanged ? 'EDITED' : prevVisualStatus;
      final String? origAiSev = _getOriginalAiSeverity(finding);
      final String? expSugSev = _getExperimentalSuggestedSeverity(cariesId);
      final String nextSevStatus = hasValidSev
          ? _resolveProfessionalSeverityStatus(
              selectedSeverity: newSev,
              originalAiSeverity: origAiSev,
              experimentalSuggestedSeverity: expSugSev,
              fallbackStatus: 'PROFESSIONAL_CONFIRMED',
            )
          : _getFindingSeverityStatus(cariesId, finding);
      final String? nextSevSource = _resolveSeveritySource(
        hasValidSev ? newSev : null,
        nextSevStatus,
        origAiSev,
      );
      final expAudit = _buildExperimentalReferenceAudit(cariesId);

      setState(() {
        final prevAction = current['action'] ?? 'PENDING';
        final nextAction = (hasChanged && prevAction == 'PENDING') ? 'CORRECTED' : prevAction;
        final historyList = List<Map<String, dynamic>>.from(current['history'] ?? []);
        if (hasChanged) {
          historyList.add({
            'from': prevVisualStatus,
            'to': 'EDITED',
            'timestamp': DateTime.now().toIso8601String(),
            'by': 'odontologo',
          });
        }
        _reviewedActions[cariesId] = {
          ...current,
          'caries_id': cariesId,
          'action': nextAction,
          'visual_status': newVisualStatus,
          'tooth_fdi': newFdi,
          'severity': hasValidSev ? newSev : null,
          'ai_severity': origAiSev,
          'severity_status': nextSevStatus,
          'severity_source': nextSevSource,
          if (expAudit != null) ...{
            'experimental_suggested_severity': expAudit['suggested_severity'],
            'experimental_reference': expAudit,
          },
          'priority': newPrio,
          'notes': newNotes.isNotEmpty ? newNotes : (current['notes'] ?? initialClinicalNote),
          if (procName != null && procName.isNotEmpty) ...{
            'procedure': procName,
            'procedure_id': procId,
            'price': price,
            'duration_value': durationVal,
            'duration_unit': durationUnit,
          },
          'history': historyList,
        };
        if (newSev != null && newSev.trim().isNotEmpty && newSev != 'null') {
          _manualSeverity[cariesId] = newSev;
        } else {
          _manualSeverity.remove(cariesId);
        }
        _severityStatus[cariesId] = nextSevStatus;
        _manualPriority[cariesId] = newPrio;
        if (newNotes.isNotEmpty) {
          _customDescriptions[cariesId] = newNotes;
        }
      });

      if (procName != null && procName.isNotEmpty) {
        _addOrUpdateBudgetItem(
          cariesId,
          procName,
          newFdi ?? 0,
          price ?? 0.0,
          newNotes.isNotEmpty ? newNotes : initialClinicalNote,
        );
      }

      final msg = (procName != null && procName.isNotEmpty)
          ? '✓ Hallazgo y tratamiento actualizados.'
          : '✓ Corrección clínica de hallazgo guardada.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    }
  }

  // =========================================================================
  // AÑADIR TRATAMIENTO ADICIONAL (O-009 / O-010) (SECCIÓN 9)
  // =========================================================================
  Future<void> _openAddAdditionalTreatmentDialog() async {
    final rawCaries = _getEffectiveRawCaries();
    Map<String, dynamic>? selectedFinding;
    if (_selectedFindingId != null) {
      for (final c in rawCaries) {
        if (c['caries_id']?.toString() == _selectedFindingId) {
          selectedFinding = Map<String, dynamic>.from(c);
          break;
        }
      }
    }

    final int? initialFdi = _selectedToothFdi ??
        (selectedFinding != null
            ? int.tryParse(selectedFinding['associated_fdi']?.toString() ?? selectedFinding['tooth_fdi']?.toString() ?? '')
            : null);

    final String? initialSev = selectedFinding != null
        ? _getFindingSeverityValue(selectedFinding['caries_id']?.toString() ?? '', selectedFinding)
        : null;

    final String initialPrio = selectedFinding != null
        ? (_calculateFindingPriority(selectedFinding, initialFdi ?? 0)['level'] as String)
        : 'Media';

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (ctx) => O009AddTreatmentScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          analysisId: _analysis?['analysis_id']?.toString() ?? widget.radiographId,
          initialToothFdi: initialFdi ?? 0,
          initialSeverity: initialSev,
          initialPriority: initialPrio,
          associatedFindingId: selectedFinding?['caries_id']?.toString(),
          treatmentRepository: _treatmentRepository,
          budgetRepository: _budgetRepository,
          radiographAnalysis: _analysis,
          radiographImageUrl: widget.imageUrl,
          reviewedActions: _reviewedActions,
          radiographRepository: _repository,
        ),
      ),
    );

    if (result != null && mounted) {
      final txId = result['id']?.toString() ?? 'tx_${DateTime.now().millisecondsSinceEpoch}';
      result['id'] = txId;
      result['origin'] = 'ODONTOLOGO';
      result['type'] = 'TRATAMIENTO_ADICIONAL';
      result['is_manual'] = true;
      result['is_treatment'] = true;
      final corr = _getOrAssignCorrelative(txId);
      result['correlation_num'] = corr;
      final fdi = int.tryParse(result['tooth_fdi']?.toString() ?? '') ?? initialFdi;

      setState(() {
        _additionalTreatments.add(result);
        _reviewedActions[txId] = {
          'action': 'CONFIRMED',
          'visual_status': 'ACCEPTED',
          'tooth_fdi': fdi,
          'severity': result['severity']?.toString() ?? initialSev,
          'priority': result['priority']?.toString() ?? initialPrio,
          'procedure': result['procedure'] ?? result['name'],
          'procedure_id': result['procedure_id'],
          'price': result['price'],
          'duration_value': result['duration_value'],
          'duration_unit': result['duration_unit'],
          'notes': result['notes'],
        };
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✓ Tratamiento "${result['procedure'] ?? result['name']}" añadido al presupuesto.'),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    }
  }

  Future<void> _editAdditionalTreatment(Map<String, dynamic> tx) async {
    final txId = tx['id'] as String;
    final current = _reviewedActions[txId] ?? {};
    final currentFdi = (tx['tooth_fdi'] as int?) ?? (tx['tooth_number'] as int?) ?? (current['tooth_fdi'] as int?);
    final String? currentSev = tx['severity']?.toString();
    final currentPrio = (tx['priority'] as String?) ?? 'Media';
    final currentProc = (tx['procedure'] ?? tx['name'])?.toString() ?? '';
    final currentProcId = tx['procedure_id']?.toString() ?? '';
    final currentPrice = (tx['price'] as num?)?.toDouble() ?? 0.0;
    final currentDurationVal = tx['duration_value'] as int? ?? 45;
    final currentDurationUnit = tx['duration_unit'] as String? ?? 'minutos';
    final currentNotes = (tx['notes'] as String?)?.trim() ?? '';

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (ctx) => O009AddTreatmentScreen(
          patientId: widget.patientId,
          patientName: widget.patientName,
          analysisId: _analysis?['analysis_id']?.toString() ?? widget.radiographId,
          initialToothFdi: currentFdi ?? 0,
          initialSeverity: currentSev,
          initialPriority: currentPrio,
          isEditMode: true,
          existingTreatmentId: txId,
          initialProcedureName: currentProc,
          initialProcedureId: currentProcId.isNotEmpty ? currentProcId : null,
          initialPrice: currentPrice,
          initialDurationValue: currentDurationVal,
          initialDurationUnit: currentDurationUnit,
          initialNotes: currentNotes.isNotEmpty ? currentNotes : null,
          treatmentRepository: _treatmentRepository,
          budgetRepository: _budgetRepository,
          radiographAnalysis: _analysis,
          radiographImageUrl: widget.imageUrl,
          reviewedActions: _reviewedActions,
          radiographRepository: _repository,
        ),
      ),
    );

    if (result != null && mounted) {
      final newFdi = int.tryParse(result['tooth_fdi']?.toString() ?? '') ?? currentFdi;
      final newSev = result['severity']?.toString() ?? currentSev;
      final newPrio = result['priority']?.toString() ?? currentPrio;
      final newNotes = result['notes']?.toString().trim() ?? '';
      final newProc = (result['procedure'] ?? result['name'])?.toString() ?? '';
      final newProcId = result['procedure_id']?.toString() ?? '';
      final newPrice = (result['price'] as num?)?.toDouble() ?? 0.0;
      final newDurationVal = result['duration_value'] as int? ?? 45;
      final newDurationUnit = result['duration_unit']?.toString() ?? 'minutos';

      final bool hasChanged = newFdi != currentFdi ||
          newSev != currentSev ||
          newPrio != currentPrio ||
          newNotes != currentNotes ||
          newProc != currentProc ||
          newProcId != currentProcId ||
          newPrice != currentPrice ||
          newDurationVal != currentDurationVal ||
          newDurationUnit != currentDurationUnit;

      final prevVisualStatus = current['visual_status']?.toString() ?? 'ACCEPTED';
      final newVisualStatus = hasChanged ? 'EDITED' : prevVisualStatus;

      setState(() {
        final idx = _additionalTreatments.indexWhere((t) => t['id'] == txId);
        if (idx >= 0) {
          result['correlation_num'] = _annotationCorrelatives[txId];
          result['origin'] = 'ODONTOLOGO';
          result['type'] = 'TRATAMIENTO_ADICIONAL';
          result['is_manual'] = true;
          result['is_treatment'] = true;
          result['visual_status'] = newVisualStatus;
          _additionalTreatments[idx] = result;
          _reviewedActions[txId] = {
            ...current,
            'action': current['action'] ?? 'CONFIRMED',
            'visual_status': newVisualStatus,
            'tooth_fdi': newFdi,
            'severity': newSev,
            'priority': newPrio,
            'procedure': newProc,
            'procedure_id': newProcId,
            'price': newPrice,
            'duration_value': newDurationVal,
            'duration_unit': newDurationUnit,
            'notes': newNotes,
          };
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✓ Tratamiento "${result['procedure'] ?? result['name']}" actualizado.'),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    }
  }

  Future<void> _discardAdditionalTreatment(String txId, int fdi) async {
    final idx = _additionalTreatments.indexWhere((t) => t['id'] == txId);
    if (idx < 0) return;
    final tx = _additionalTreatments[idx];
    final procName = tx['procedure'] ?? tx['name'] ?? 'Tratamiento';

    setState(() {
      final prev = _reviewedActions[txId] ?? {};
      _reviewedActions[txId] = {
        ...prev,
        'action': 'DISCARDED',
        'visual_status': 'DISCARDED',
        'tooth_fdi': fdi,
      };
    });

    final price = (tx['price'] as num?)?.toDouble() ?? 0.0;
    await _excludeBudgetItem(txId, procName, fdi, price);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tratamiento "$procName" descartado y excluido del presupuesto.'),
          backgroundColor: const Color(0xFFDC2626),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _acceptAdditionalTreatment(String txId, int fdi) async {
    final current = _reviewedActions[txId];
    if (current?['action'] == 'CONFIRMED' && current?['visual_status'] == 'ACCEPTED') {
      return;
    }

    final idx = _additionalTreatments.indexWhere((t) => t['id'] == txId);
    if (idx < 0) return;
    final tx = _additionalTreatments[idx];
    final procName = tx['procedure'] ?? tx['name'] ?? 'Tratamiento';

    setState(() {
      final prev = _reviewedActions[txId] ?? {};
      _reviewedActions[txId] = {
        ...prev,
        'action': 'CONFIRMED',
        'visual_status': 'ACCEPTED',
        'tooth_fdi': fdi,
      };
    });

    final price = (tx['price'] as num?)?.toDouble() ?? 0.0;
    await _restoreBudgetItem(txId, procName, fdi, price, tx['notes'] as String?);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tratamiento "$procName" reincorporado al presupuesto activo.'),
          backgroundColor: const Color(0xFF10B981),
        ),
      );
    }
  }

  // =========================================================================
  // SELECCIÓN FLOTANTE DE CATÁLOGO PARA VINCULACIÓN DE TRATAMIENTO (O-006 / O-010)
  // =========================================================================
  Future<Map<String, dynamic>?> _openSelectTreatmentModalForFinding(
    String cariesId,
    int toothFdi,
    Map<String, dynamic> finding,
  ) async {
    final findingTitle = finding['finding_type']?.toString() ?? 'Posible lesión cariosa';

    return await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bCtx) {
        return _SelectTreatmentSheet(
          cariesId: cariesId,
          toothFdi: toothFdi,
          findingTitle: findingTitle,
          treatmentRepository: _treatmentRepository,
          onProcedureSelected: (proc) async {
            final procName = (proc['procedure'] ?? proc['name'])?.toString() ?? 'Tratamiento';
            final procId = proc['id']?.toString() ?? proc['procedure_id']?.toString();
            final price = (proc['price'] as num?)?.toDouble() ?? 0.0;
            final durVal = proc['duration_value'] as int? ?? 45;
            final durUnit = proc['duration_unit']?.toString() ?? 'minutos';

            final current = _reviewedActions[cariesId] ?? {};
            final historyList = List<Map<String, dynamic>>.from(current['history'] ?? []);
            historyList.add({
              'from': current['visual_status'] ?? 'PENDING',
              'to': 'ACCEPTED',
              'timestamp': DateTime.now().toIso8601String(),
              'by': 'odontologo',
            });

            final String? origAiSev = _getOriginalAiSeverity(finding);
            final String? expSugSev = _getExperimentalSuggestedSeverity(cariesId);
            final String? currentSev =
                _manualSeverity[cariesId] ??
                current['severity']?.toString() ??
                _getFindingSeverityValue(cariesId, finding);
            final String nextSevStatus =
                (currentSev != null && currentSev.isNotEmpty)
                ? _resolveProfessionalSeverityStatus(
                    selectedSeverity: currentSev,
                    originalAiSeverity: origAiSev,
                    experimentalSuggestedSeverity: expSugSev,
                    fallbackStatus: _severityStatus[cariesId] ?? 'PROFESSIONAL_CONFIRMED',
                  )
                : _getFindingSeverityStatus(cariesId, finding);
            final String? nextSevSource = _resolveSeveritySource(
              currentSev,
              nextSevStatus,
              origAiSev,
            );
            final expAudit = _buildExperimentalReferenceAudit(cariesId);
            final currentPrio = _manualPriority[cariesId] ?? current['priority'] ?? (_calculateFindingPriority(finding, toothFdi)['level'] as String? ?? 'Media');
            setState(() {
              _reviewedActions[cariesId] = {
                ...current,
                'caries_id': cariesId,
                'action': 'CONFIRMED',
                'visual_status': 'ACCEPTED',
                'tooth_fdi': toothFdi,
                'severity': currentSev,
                'ai_severity': origAiSev,
                'severity_status': nextSevStatus,
                'severity_source': nextSevSource,
                if (expAudit != null) ...{
                  'experimental_suggested_severity': expAudit['suggested_severity'],
                  'experimental_reference': expAudit,
                },
                'priority': currentPrio,
                'procedure': procName,
                'procedure_id': procId,
                'price': price,
                'duration_value': durVal,
                'duration_unit': durUnit,
                'notes': current['notes'] ?? _generateFindingDescription(finding, toothFdi),
                'history': historyList,
              };
              if (currentSev != null && currentSev.isNotEmpty) {
                _manualSeverity[cariesId] ??= currentSev;
              }
              _severityStatus[cariesId] = nextSevStatus;
              _manualPriority[cariesId] ??= currentPrio;
            });

            await _addOrUpdateBudgetItem(
              cariesId,
              procName,
              toothFdi,
              price,
              current['notes']?.toString(),
            );

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Pieza $toothFdi: Procedimiento "$procName" vinculado y hallazgo confirmado.'),
                  backgroundColor: const Color(0xFF16A34A),
                  duration: const Duration(seconds: 2),
                ),
              );
            }

            if (bCtx.mounted) Navigator.pop(bCtx, proc);
          },
        );
      },
    );
  }

  // =========================================================================
  // VALIDACIÓN PREVIA Y CIERRE DE CASO O-068 (SIN SELECTOR D1-D4)
  // =========================================================================
  void _openFinalValidationDialog() {
    int confirmedCount = 0;
    int discardedCount = 0;
    _reviewedActions.forEach((_, v) {
      if (v['action'] == 'CONFIRMED' || v['action'] == 'CORRECTED') confirmedCount++;
      if (v['action'] == 'DISCARDED') discardedCount++;
    });

    final rawCaries = _getEffectiveRawCaries();
    final caries = rawCaries.where((c) {
      final conf = _parseConfidence(c['confidence']);
      return conf >= _confidenceThreshold;
    }).toList();

    // 1. Identificar hallazgos IA activos que aún no tienen procedimiento asociado
    final unlinkedActiveAi = <Map<String, dynamic>>[];
    for (var c in caries) {
      final cid = (c['caries_id'] ?? c['id'])?.toString() ?? 'c';
      final current = _reviewedActions[cid];
      final action = current?['action'] ?? 'PENDING';
      if (action != 'CONFIRMED' && action != 'CORRECTED') continue; // Considerar hallazgos confirmados o corregidos
      final proc = current?['procedure'] ?? c['procedure'];
      if (proc == null || proc.toString().trim().isEmpty) {
        final fdi = (current?['tooth_fdi'] as int?) ??
            int.tryParse(c['associated_fdi']?.toString() ?? c['tooth_fdi']?.toString() ?? '');
        unlinkedActiveAi.add({
          ...c,
          'caries_id': cid,
          'tooth_fdi': fdi,
        });
      }
    }

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dCtx, setDS) {
            final hasUnlinked = unlinkedActiveAi.isNotEmpty;

            return AlertDialog(
              key: const Key('o068_validation_dialog'),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(
                    hasUnlinked ? Icons.warning_amber_rounded : Icons.assignment_turned_in_rounded,
                    color: hasUnlinked ? const Color(0xFFEA580C) : const Color(0xFF10B981),
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'O-068 · Validación Clínica Final',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        if (hasUnlinked)
                          const Text(
                            'Tratamientos pendientes de vinculación',
                            style: TextStyle(fontSize: 11, color: Color(0xFFEA580C), fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasUnlinked
                          ? 'Para generar el plan de tratamiento oficial, todo hallazgo activo debe tener un procedimiento clínico del catálogo asignado por el odontólogo.'
                          : 'Revisa el balance de decisiones profesionales antes de aprobar y proceder al Cierre de Caso:',
                      style: const TextStyle(fontSize: 13, height: 1.35),
                    ),
                    const SizedBox(height: 12),

                    // Balance de decisiones
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: hasUnlinked
                            ? const Color(0xFFFFF7ED)
                            : Colors.green.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: hasUnlinked
                              ? const Color(0xFFFDBA74)
                              : Colors.green.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('• Hallazgos confirmados: $confirmedCount', style: const TextStyle(fontWeight: FontWeight.bold)),
                          Text('• Falsos positivos descartados: $discardedCount'),
                          Text('• Tratamientos adicionales añadidos: ${_additionalTreatments.where((tx) => (_reviewedActions[tx['id']]?['action'] ?? 'CONFIRMED') != 'DISCARDED').length}'),
                          Text('• Lesiones manuales añadidas: ${_manualLesions.length}'),
                          if (hasUnlinked) ...[
                            const SizedBox(height: 4),
                            Text(
                              '⚠ Hallazgos pendientes de procedimiento: ${unlinkedActiveAi.length}',
                              style: const TextStyle(color: Color(0xFFEA580C), fontWeight: FontWeight.bold),
                            ),
                          ],
                        ],
                      ),
                    ),

                    if (hasUnlinked) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'HALLAZGOS QUE REQUIEREN PROCEDIMIENTO:',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(height: 6),
                      ...unlinkedActiveAi.map((item) {
                        final cid = item['caries_id']?.toString() ?? 'c';
                        final fdi = item['tooth_fdi'];
                        final title = item['finding_type']?.toString() ?? 'Posible lesión cariosa';

                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE0F2FE),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFF7DD3FC)),
                                ),
                                child: Text(
                                  fdi != null ? 'Pieza $fdi' : 'Pieza sin asignar',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                                    ),
                                    const Text(
                                      'Falta seleccionar un procedimiento',
                                      style: TextStyle(color: Color(0xFFDC2626), fontSize: 11, fontStyle: FontStyle.italic),
                                    ),
                                  ],
                                ),
                              ),
                              ElevatedButton(
                                key: Key('link_proc_btn_$cid'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0284C7),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                onPressed: () async {
                                  final selected = await _openSelectTreatmentModalForFinding(cid, fdi as int, item);
                                  if (selected != null) {
                                    setDS(() {
                                      unlinkedActiveAi.removeWhere((x) => x['caries_id'] == cid);
                                      confirmedCount++;
                                    });
                                  }
                                },
                                child: const Text('Vincular'),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],

                    const SizedBox(height: 8),
                    const Text(
                      'Al confirmar, se guardará el dictamen profesional y se abrirá el Cierre de Caso O-068.',
                      style: TextStyle(fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  key: const Key('approve_validation_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: hasUnlinked ? const Color(0xFF94A3B8) : const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: hasUnlinked
                      ? () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Debes vincular un procedimiento a cada hallazgo activo antes de continuar.'),
                              backgroundColor: Color(0xFFEA580C),
                            ),
                          );
                        }
                      : () {
                          // Respetar decisiones del odontólogo: solo sincronizar severidad/prioridad de hallazgos ya confirmados
                          for (var c in caries) {
                            final cid = c['caries_id']?.toString() ?? 'c';
                            final actVal = _reviewedActions[cid]?['action'];
                            if (actVal == 'CONFIRMED' || actVal == 'CORRECTED') {
                              final currentFdi = _reviewedActions[cid]?['tooth_fdi'] ?? (c['associated_fdi'] as int?) ?? int.tryParse(c['tooth_fdi']?.toString() ?? '');
                              final calculatedPrio = currentFdi != null ? (_calculateFindingPriority(c, currentFdi)['level'] as String?) ?? 'Media' : 'Media';
                              _reviewedActions[cid] ??= {'caries_id': cid, 'tooth_fdi': currentFdi};
                              final resolvedSev = _getFindingSeverityValue(cid, c);
                              final origAiSev = _getOriginalAiSeverity(c);
                              final expSugSev = _getExperimentalSuggestedSeverity(cid);
                              if (resolvedSev != null && resolvedSev.isNotEmpty) {
                                _manualSeverity[cid] = resolvedSev;
                                _severityStatus[cid] = _resolveProfessionalSeverityStatus(
                                  selectedSeverity: resolvedSev,
                                  originalAiSeverity: origAiSev,
                                  experimentalSuggestedSeverity: expSugSev,
                                  fallbackStatus: _severityStatus[cid] ?? 'PROFESSIONAL_CONFIRMED',
                                );
                              }
                              final resolvedSevStatus = _getFindingSeverityStatus(cid, c);
                              _reviewedActions[cid]!['severity'] = resolvedSev;
                              _reviewedActions[cid]!['ai_severity'] = origAiSev;
                              _reviewedActions[cid]!['severity_status'] = resolvedSevStatus;
                              _reviewedActions[cid]!['severity_source'] = _resolveSeveritySource(resolvedSev, resolvedSevStatus, origAiSev);
                              _manualPriority[cid] ??= calculatedPrio;
                              _reviewedActions[cid]!['priority'] = _manualPriority[cid];
                            }
                          }
                          Navigator.pop(ctx);
                          _saveReviewAndNavigateToCaseClosing();
                        },
                  child: Text(hasUnlinked ? 'Vincular Pendientes' : 'Confirmar y Continuar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _saveReviewAndNavigateToCaseClosing() async {
    setState(() => _isSavingReview = true);
    try {
      final approvedFindings = <Map<String, dynamic>>[];
      final rawCaries = _getEffectiveRawCaries();
      for (var act in _reviewedActions.values) {
        final cid = act['caries_id']?.toString() ?? act['id']?.toString();
        // Incluir hallazgos confirmados o corregidos manualmente por el odontólogo
        if (act['action'] != 'CONFIRMED' && act['action'] != 'CORRECTED') continue;

        Map<String, dynamic>? rawMatch;
        if (cid != null) {
          for (final c in rawCaries) {
            if (c['caries_id']?.toString() == cid) {
              rawMatch = Map<String, dynamic>.from(c);
              break;
            }
          }
        }
        final effectiveFdi = (act['tooth_fdi'] as int?) ??
            (rawMatch != null
                ? int.tryParse(rawMatch['associated_fdi']?.toString() ?? rawMatch['tooth_fdi']?.toString() ?? '')
                : null);

        final effectivePrio = (cid != null ? _manualPriority[cid] : null) ??
            act['priority']?.toString() ??
            (rawMatch != null && effectiveFdi != null ? (_calculateFindingPriority(rawMatch, effectiveFdi)['level'] as String?) : null) ??
            'Media';

        final String? effectiveAiSev = rawMatch != null
            ? _getOriginalAiSeverity(rawMatch)
            : (act['ai_severity']?.toString().trim().isNotEmpty == true &&
                    act['ai_severity']?.toString() != 'null'
                ? act['ai_severity']?.toString()
                : null);

        final String? effectiveSev = (cid != null ? _manualSeverity[cid] : null) ??
            act['severity']?.toString() ??
            (rawMatch != null ? _getFindingSeverityValue(cid ?? '', rawMatch) : null);

        final String? expSugSev = cid != null ? _getExperimentalSuggestedSeverity(cid) : _cleanNullableText(act['experimental_suggested_severity']);
        final effectiveSevStatus = (effectiveSev != null && effectiveSev.isNotEmpty)
            ? _resolveProfessionalSeverityStatus(
                selectedSeverity: effectiveSev,
                originalAiSeverity: effectiveAiSev,
                experimentalSuggestedSeverity: expSugSev,
                fallbackStatus: (cid != null ? _severityStatus[cid] : null) ??
                    act['severity_status']?.toString() ??
                    'PROFESSIONAL_CONFIRMED',
              )
            : ((cid != null ? _severityStatus[cid] : null) ??
                act['severity_status']?.toString() ??
                (rawMatch != null ? _getFindingSeverityStatus(cid ?? '', rawMatch) : 'UNDETERMINED'));

        final String? effectiveSevSource = _resolveSeveritySource(
          effectiveSev,
          effectiveSevStatus,
          effectiveAiSev,
        );

        final effectiveNotes = (cid != null ? _customDescriptions[cid] : null) ??
            act['notes']?.toString();
        final expAudit = cid != null ? _buildExperimentalReferenceAudit(cid) : null;

        approvedFindings.add({
          ...act,
          if (cid != null) 'caries_id': cid,
          'tooth_fdi': effectiveFdi,
          'priority': effectivePrio,
          'severity': effectiveSev,
          'ai_severity': effectiveAiSev,
          'severity_status': effectiveSevStatus,
          'severity_source': effectiveSevSource,
          if (expAudit != null) ...{
            'experimental_suggested_severity': expAudit['suggested_severity'],
            'experimental_reference': expAudit,
          },
          'custom_description': effectiveNotes,
          if (effectiveNotes != null) 'notes': effectiveNotes,
        });
      }

      final activeTreatments = _additionalTreatments.where((tx) =>
          (_reviewedActions[tx['id']]?['action'] ?? 'CONFIRMED') != 'DISCARDED').map((tx) {
        final tid = tx['id']?.toString();
        final rev = tid != null ? _reviewedActions[tid] : null;
        final String? txSev = (rev?['severity'] ?? tx['severity'])?.toString();
        final String txSevStatus = (rev?['severity_status'] ??
                tx['severity_status'] ??
                ((txSev != null && txSev.isNotEmpty && txSev != 'null')
                    ? 'PROFESSIONAL_CONFIRMED'
                    : 'UNDETERMINED'))
            .toString();
        return {
          ...tx,
          if (rev != null) ...rev,
          'priority': rev?['priority'] ?? tx['priority'] ?? 'Media',
          'severity': (txSev != null && txSev.isNotEmpty && txSev != 'null') ? txSev : null,
          'severity_status': txSevStatus,
          'severity_source': _resolveSeveritySource(txSev, txSevStatus, null),
          'tooth_fdi': rev?['tooth_fdi'] ?? tx['tooth_fdi'],
          'notes': rev?['notes'] ?? tx['notes'],
          'procedure': rev?['procedure'] ?? tx['procedure'] ?? tx['name'],
          'price': rev?['price'] ?? tx['price'],
          'duration_value': rev?['duration_value'] ?? tx['duration_value'],
          'duration_unit': rev?['duration_unit'] ?? tx['duration_unit'],
        };
      }).toList();

      final findingsPayload = approvedFindings.map((act) => Map<String, dynamic>.from(act)).toList();

      Map<String, dynamic>? res;
      try {
        res = await _repository.reviewRadiographFindings(
          widget.radiographId,
          {
            'patient_id': widget.patientId,
            if (_analysis?['analysis_run_id'] != null)
              'analysis_run_id': _analysis!['analysis_run_id'].toString(),
            'reviewed_findings': findingsPayload,
            'findings_review': findingsPayload,
            'additional_treatments': activeTreatments,
            'clinical_notes': 'Validación clínica final aprobada por odontólogo (O-068). Plan generado.',
          },
        );
      } catch (e) {
        debugPrint('[O-032] Advertencia al sincronizar validación con backend: $e. Continuando en modo profesional local.');
      }

      if (mounted) {
        setState(() {
          _savedReview = res;
          _isSavingReview = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Validación clínica registrada exitosamente. Abriendo Cierre de Caso O-068.'),
            backgroundColor: Color(0xFF10B981),
            duration: Duration(seconds: 2),
          ),
        );

        // Navegar a la pantalla oficial O-068 Cierre de Caso
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (ctx) => O068CaseClosingScreen(
              patientId: widget.patientId,
              patientName: widget.patientName,
              radiographId: widget.radiographId,
              analysisId: _analysis?['analysis_id']?.toString() ?? widget.radiographId,
              approvalDate: DateTime.now(),
              version: 'v1.0',
              approvedFindings: approvedFindings,
              additionalTreatments: activeTreatments,
              budgetRepository: _budgetRepository,
              treatmentRepository: _treatmentRepository,
              radiographAnalysis: _analysis,
              radiographImageUrl: widget.imageUrl,
              radiographRepository: _repository,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSavingReview = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al procesar Cierre de Caso: $e')),
        );
      }
    }
  }

  // =========================================================================
  // MODAL DE EDICIÓN DE HALLAZGO (O-137 / O-061 / O-094)
  // =========================================================================
  // ignore: unused_element
  void _showEditFindingDialog(String cariesId, Map<String, dynamic> finding) {
    final current = _reviewedActions[cariesId] ?? {
      'action': 'CONFIRMED',
      'tooth_fdi': int.tryParse(finding['associated_fdi']?.toString() ?? finding['tooth_fdi']?.toString() ?? '') ?? _selectedToothFdi ?? 11,
      'notes': 'Revisado por odontólogo.',
    };

    int selectedFdi = (current['tooth_fdi'] as int?) ?? int.tryParse(finding['associated_fdi']?.toString() ?? finding['tooth_fdi']?.toString() ?? '') ?? 11;
    String selectedAction = current['action'] as String? ?? 'CONFIRMED';
    String? severity = _manualSeverity[cariesId] ?? _getFindingSeverityValue(cariesId, finding);
    String priority = _manualPriority[cariesId] ?? _calculateFindingPriority(finding, selectedFdi)['level'] as String;
    final defaultDesc = _generateFindingDescription(finding, selectedFdi);
    final descController = TextEditingController(text: _customDescriptions[cariesId] ?? defaultDesc);
    final notesController = TextEditingController(text: current['notes']?.toString() ?? '');
    _editError = null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.isDark(context) ? const Color(0xFF1E293B) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(modalContext).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'O-137 · Detalle y Validación de Hallazgo',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(modalContext)),
                      ],
                    ),
                    const Divider(),
                    if (_editError != null)
                      Container(
                        padding: const EdgeInsets.all(8),
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'O-094 · ${_editError!}',
                          style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                        ),
                      ),
                    const Text('Acción Clínica Odontológica:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('Confirmar (O-138)'),
                          selected: selectedAction == 'CONFIRMED',
                          selectedColor: const Color(0xFF10B981).withValues(alpha: 0.2),
                          onSelected: (v) => setModalState(() => selectedAction = 'CONFIRMED'),
                        ),
                        ChoiceChip(
                          label: const Text('Corregir FDI'),
                          selected: selectedAction == 'CORRECTED',
                          selectedColor: const Color(0xFF3B82F6).withValues(alpha: 0.2),
                          onSelected: (v) => setModalState(() => selectedAction = 'CORRECTED'),
                        ),
                        ChoiceChip(
                          label: const Text('Descartar'),
                          selected: selectedAction == 'DISCARDED',
                          selectedColor: const Color(0xFFEF4444).withValues(alpha: 0.2),
                          onSelected: (v) => setModalState(() => selectedAction = 'DISCARDED'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('Pieza FDI Asignada:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: selectedFdi,
                      decoration: const InputDecoration(border: OutlineInputBorder(), contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
                      items: [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28, 48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38]
                          .map((toothNum) => DropdownMenuItem(
                                value: toothNum,
                                child: Text(
                                  'Pieza $toothNum · ${DentalSpanishNomenclature.getToothName(toothNum)}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ))
                          .toList(),
                      onChanged: (val) => setModalState(() => selectedFdi = val ?? selectedFdi),
                    ),
                    const SizedBox(height: 14),
                    // O-061: Clasificación de Severidad Manual Profesional (D1, D2, D3, D4)
                    Row(
                      children: const [
                        Expanded(
                          child: Text(
                            'O-061 · Clasificación Clínica Profesional (Severidad):',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 6),
                        Icon(Icons.shield_outlined, size: 14, color: Colors.amber),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Builder(
                      builder: (_) {
                        final expDec = _getExperimentalDecisionForCaries(cariesId);
                        final expSug = _getExperimentalSuggestedSeverity(cariesId);
                        final roiAPred = (expDec?['roi_a']?['predicted_class'] ?? expDec?['roi_a']?['inference']?['predicted_class'])?.toString() ?? '-';
                        final roiBPred = (expDec?['roi_b']?['predicted_class'] ?? expDec?['roi_b']?['inference']?['predicted_class'])?.toString() ?? '-';
                        final pol = expDec?['policy_id']?.toString() ?? 'DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1';
                        final reasonTag = expDec != null ? ' · ${_formatSelectionReasonLabel(expDec)}' : '';
                        final msg = expSug != null
                            ? 'Sugerencia experimental QA ($pol): $expSug (ROI-A $roiAPred / ROI-B $roiBPred$reasonTag). Decisión clínica del odontólogo:'
                            : 'Decisión clínica del odontólogo (EfficientNet-B0 en calibración fail-closed):';
                        return Text(
                          msg,
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: const Text('Por definir'),
                          selected: severity == null,
                          onSelected: (v) => setModalState(() => severity = null),
                        ),
                        ChoiceChip(
                          label: const Text('D1: Esmalte sup.'),
                          selected: severity == 'D1',
                          onSelected: (v) => setModalState(() => severity = v ? 'D1' : null),
                        ),
                        ChoiceChip(
                          label: const Text('D2: Esmalte prof.'),
                          selected: severity == 'D2',
                          onSelected: (v) => setModalState(() => severity = v ? 'D2' : null),
                        ),
                        ChoiceChip(
                          label: const Text('D3: Dentina'),
                          selected: severity == 'D3',
                          onSelected: (v) => setModalState(() => severity = v ? 'D3' : null),
                        ),
                        ChoiceChip(
                          label: const Text('D4: Afectación pulpar'),
                          selected: severity == 'D4',
                          onSelected: (v) => setModalState(() => severity = v ? 'D4' : null),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // Prioridad Operativa de Revisión
                    const Text('Prioridad Operativa de Revisión:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: ['Baja', 'Media', 'Alta'].map((p) {
                        return ChoiceChip(
                          label: Text(p),
                          selected: priority == p,
                          onSelected: (v) => setModalState(() => priority = p),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    const Text('Descripción Clínica (en español):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: descController,
                      maxLines: 2,
                      decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Descripción del hallazgo...'),
                    ),
                    const SizedBox(height: 14),
                    const Text('Notas Clínicas del Odontólogo:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: notesController,
                      decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'Observación diagnóstica adicional...'),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 45,
                      child: ElevatedButton(
                        key: const Key('save_finding_edit_btn'),
                        onPressed: () {
                          if (selectedFdi < 11 || selectedFdi > 48) {
                            setModalState(() {
                              _editError = 'Error: Pieza FDI inválida. Debe estar entre 11 y 48.';
                            });
                            return;
                          }

                          setState(() {
                            final String? origAiSev = _getOriginalAiSeverity(finding);
                            final String? expSugSev = _getExperimentalSuggestedSeverity(cariesId);
                            final String nextSevStatus = (severity != null && severity!.isNotEmpty)
                                ? _resolveProfessionalSeverityStatus(
                                    selectedSeverity: severity,
                                    originalAiSeverity: origAiSev,
                                    experimentalSuggestedSeverity: expSugSev,
                                    fallbackStatus: 'PROFESSIONAL_CONFIRMED',
                                  )
                                : _getFindingSeverityStatus(cariesId, finding);
                            final expAudit = _buildExperimentalReferenceAudit(cariesId);
                            _reviewedActions[cariesId] = {
                              'caries_id': cariesId,
                              'action': selectedAction,
                              'tooth_fdi': selectedFdi,
                              'severity': severity,
                              'ai_severity': origAiSev,
                              'severity_status': nextSevStatus,
                              'severity_source': _resolveSeveritySource(severity, nextSevStatus, origAiSev),
                              if (expAudit != null) ...{
                                'experimental_suggested_severity': expAudit['suggested_severity'],
                                'experimental_reference': expAudit,
                              },
                              'notes': notesController.text.trim(),
                            };
                            if (severity != null && severity!.isNotEmpty) {
                              _manualSeverity[cariesId] = severity!;
                            } else {
                              _manualSeverity.remove(cariesId);
                            }
                            _severityStatus[cariesId] = nextSevStatus;
                            _manualPriority[cariesId] = priority;
                            _customDescriptions[cariesId] = descController.text.trim();
                          });
                          Navigator.pop(modalContext);
                        },
                        child: const Text('Guardar Modificación del Hallazgo'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final primary = isDark ? AppColors.figmaDarkPrimary : const Color(0xFF0284C7);

    if (_isFullscreenExpanded) {
      // O-163: Radiografía Ampliada Horizontal según Figma O-163
      return _buildExpandedLandscapeViewer();
    }

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        leading: IconButton(
          key: Key(widget.isReadOnly ? 'p019_back_btn' : 'o006_back_btn'),
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              Navigator.of(context).pushReplacementNamed('/dashboard');
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.customTitle ?? (widget.isReadOnly ? 'P-019 · Radiografía del Paciente' : 'O-006 · Visor de Hallazgos IA'),
              key: Key(widget.isReadOnly ? 'p019_app_bar_title' : 'o006_app_bar_title'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              widget.isReadOnly
                  ? '$_effectiveDentistName • $_effectiveStudyDate'
                  : '${widget.patientName} • Ortopantomografía',
              key: Key(widget.isReadOnly ? 'p019_dentist_name_subtitle' : 'o006_patient_subtitle'),
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          if (!widget.isReadOnly)
            IconButton(
              key: const Key('o065_history_btn'),
              icon: const Icon(Icons.history_rounded),
              tooltip: 'Historial y Revisión de Hallazgos (O-065)',
              onPressed: _openReviewFindingsModal,
            ),
          IconButton(
            key: const Key('panoramic_pdf_download_btn'),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            tooltip: 'Descargar Reporte PDF',
            onPressed: () async {
              try {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Generando Reporte Radiográfico Panorámico PDF...')),
                );
                final imgBytes = await _repository.getRadiographImageBytes(_effectiveImageUrl);
                final rawPdfCaries = _getEffectiveRawCaries();
                final pdfFindings = <RadiographicFinding>[];
                for (final c in rawPdfCaries) {
                  if (c is! Map) continue;
                  final cid = (c['caries_id'] ?? c['id'])?.toString() ?? 'c';
                  final act = _reviewedActions[cid];
                  final actionStr = act?['action']?.toString() ?? 'PENDING';
                  if (actionStr == 'DISCARDED') continue;
                  final conf = _parseConfidence(c['confidence']);
                  if (conf < _confidenceThreshold && actionStr != 'CONFIRMED') continue;
                  final fdiObj = act?['tooth_fdi'] ?? c['associated_fdi'] ?? c['tooth_fdi'];
                  final fdiStr = fdiObj != null ? fdiObj.toString() : 'Sin asignar';
                  final sevVal = _getFindingSeverityValue(cid, Map<String, dynamic>.from(c));
                  final sevSt = _getFindingSeverityStatus(cid, Map<String, dynamic>.from(c));
                  final sevLabel = (sevVal != null && sevVal.isNotEmpty)
                      ? sevVal
                      : ((sevSt == 'BLOCKED_PROVENANCE' ||
                              sevSt == 'NOT_RUN' ||
                              sevSt == 'UNAVAILABLE' ||
                              sevSt == 'FAILED' ||
                              sevSt == 'ERROR' ||
                              sevSt == 'PROCESSING')
                          ? 'Sin severidad IA · Por definir'
                          : 'Por definir');
                  pdfFindings.add(
                    RadiographicFinding(
                      toothFdi: fdiStr,
                      lesionType: c['finding_type']?.toString() ?? 'Posible lesión cariosa',
                      location: 'Región dental FDI $fdiStr',
                      severity: sevLabel,
                      confidence: conf * 100.0,
                      validationStatus: actionStr == 'CONFIRMED'
                          ? 'Confirmado por Odontólogo'
                          : (actionStr == 'CORRECTED'
                              ? 'Corregido por Odontólogo'
                              : 'Pendiente de revisión'),
                    ),
                  );
                }
                final reportData = PanoramicReportData(
                  studyId: widget.radiographId.isNotEmpty ? widget.radiographId : 'RAD-001',
                  patientName: widget.patientName,
                  patientCode: widget.patientId.length >= 8 ? widget.patientId.substring(0, 8).toUpperCase() : widget.patientId.toUpperCase(),
                  studyDate: _effectiveStudyDate,
                  radiographImageBytes: imgBytes,
                  imageUrl: _effectiveImageUrl,
                  aiAnalysis: _analysis,
                  dentistName: widget.dentistName ?? 'Odontólogo tratante',
                  dentistCop: 'COP',
                  findings: pdfFindings,
                );
                final bytes = await PanoramicRadiographPdfService.generatePanoramicReportPdf(reportData);
                await PanoramicRadiographPdfService.openOrSharePdf(bytes, 'Reporte_Radiografico_${widget.radiographId}.pdf');
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                }
              }
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(child: Text(_errorMessage!, style: const TextStyle(color: Colors.red)))
              : _buildMainContent(cardBg, primary),
    );
  }

  Widget _buildMainContent(Color cardBg, Color primary) {
    final isDark = AppColors.isDark(context);
    final teeth = List<dynamic>.from(_analysis?['teeth'] ?? _analysis?['teeth_detections'] ?? []);
    final rawCaries = _getEffectiveRawCaries();
    final otherFindings = List<dynamic>.from(_analysis?['other_findings'] ?? []);

    // Aplicar Filtro de Confianza (O-140)
    final caries = rawCaries.where((c) {
      final conf = _parseConfidence(c['confidence']);
      return conf >= _confidenceThreshold;
    }).toList();

    final Set<int> cariesFdiSet = {};
    for (final c in caries) {
      final raw = c['associated_fdi'] ?? c['tooth_fdi'] ?? c['fdi'];
      final parsed = int.tryParse(raw?.toString() ?? '');
      if (parsed != null) cariesFdiSet.add(parsed);
    }

    return Column(
      children: [
        // 1. Banner de Gobernanza Bioética Fail-Closed (O-061) / Información para paciente P-019
        Container(
          key: Key(widget.isReadOnly ? 'p019_governance_banner' : 'o061_governance_banner'),
          width: double.infinity,
          color: widget.isReadOnly ? const Color(0xFFEFF6FF) : const Color(0xFFFEF3C7),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              Icon(
                widget.isReadOnly ? Icons.verified_user_outlined : Icons.shield_outlined,
                color: widget.isReadOnly ? const Color(0xFF0284C7) : const Color(0xFFD97706),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Builder(
                  builder: (context) {
                    final sevState = _analysis?['clinical_governance']?['severity_status']?.toString() ?? 'BLOCKED_PROVENANCE';
                    final hasExp5ia = _analysis?['experimental_dual_roi_5ia'] != null;
                    final govBannerText = widget.isReadOnly
                        ? 'Estudio radiográfico maxilofacial oficial supervisado por $_effectiveDentistName. Modo consulta (solo lectura).'
                        : sevState == 'BLOCKED_PROVENANCE'
                            ? (hasExp5ia
                                ? 'Gobernanza Fail-Closed: Compuerta clínica BLOCKED_PROVENANCE (referencia experimental QA Doble-ROI activa: mayor confianza y desempate por severidad). Las detecciones y sugerencias son asistenciales; la clasificación (D1/D2/D3/D4) es decisión exclusiva del odontólogo.'
                                : 'Gobernanza Fail-Closed: Severidad bloqueada por procedencia (BLOCKED_PROVENANCE). Las detecciones son asistenciales; la clasificación (D1/D2/D3/D4) es decisión exclusiva del odontólogo.')
                            : 'Gobernanza Fail-Closed: Severidad en calibración ($sevState). Las detecciones son asistenciales; la clasificación (D1/D2/D3/D4) es decisión exclusiva del odontólogo.';
                    return Text(
                      govBannerText,
                      style: TextStyle(
                        fontSize: 10,
                        color: widget.isReadOnly ? const Color(0xFF0369A1) : const Color(0xFF92400E),
                        fontWeight: FontWeight.w500,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),

        // 2. Toolbar de Filtros y Capas Rápidas (O-156, O-142, O-144, O-161, O-140)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          color: cardBg,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  key: const Key('toggle_caries_fdi_chip'),
                  avatar: const Icon(Icons.fmd_good_outlined, size: 14, color: Color(0xFF38BDF8)),
                  label: Text('FDI Caries (${cariesFdiSet.length})'),
                  selected: _showCariesAssociatedFdi && !_hideAllAnnotations,
                  onSelected: (v) => setState(() => _showCariesAssociatedFdi = v),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  key: const Key('toggle_teeth_chip'),
                  label: Text('Dientes FDI (${teeth.length})'),
                  selected: _showTeeth && !_hideAllAnnotations,
                  onSelected: (v) => setState(() => _showTeeth = v),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  key: const Key('toggle_caries_chip'),
                  label: Text('Caries (${caries.length})'),
                  selected: _showCaries && !_hideAllAnnotations,
                  onSelected: (v) => setState(() => _showCaries = v),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  key: const Key('toggle_masks_chip'),
                  label: const Text('Mapa U-Net (O-142)'),
                  selected: _showHeatmapMasks && !_hideAllAnnotations,
                  onSelected: (v) => setState(() => _showHeatmapMasks = v),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  key: const Key('toggle_findings_chip'),
                  label: Text('Otros (${otherFindings.length})'),
                  selected: _showFindings && !_hideAllAnnotations,
                  onSelected: (v) => setState(() => _showFindings = v),
                ),
                const SizedBox(width: 6),
                FilterChip(
                  key: const Key('toggle_hide_annotations_chip'),
                  label: const Text('Ocultar Anotaciones (O-144)'),
                  selected: _hideAllAnnotations,
                  onSelected: (v) => setState(() => _hideAllAnnotations = v),
                ),
                const SizedBox(width: 6),
                ActionChip(
                  key: const Key('conf_filter_chip'),
                  avatar: const Icon(Icons.tune, size: 14),
                  label: Text('≥ ${(_confidenceThreshold * 100).toInt()}% (O-140)'),
                  onPressed: _openConfidenceFilterModal,
                ),
              ],
            ),
          ),
        ),

        // 3. Visor Panorámico Interactivo con Zoom y CustomPaint
        Expanded(
          flex: 4,
          child: Container(
            color: Colors.black,
            child: Center(
              child: AspectRatio(
                aspectRatio: ((_analysis?['image_metadata']?['aspect_ratio'] as num?)?.toDouble() ?? 2.0).clamp(0.5, 3.5),
                child: Stack(
                  children: [
                    InteractiveViewer(
                      key: const Key('panoramic_interactive_viewer'),
                      transformationController: _transformCtrl,
                      minScale: 0.8,
                      maxScale: 6.0,
                      boundaryMargin: const EdgeInsets.all(40),
                      child: LayoutBuilder(
                        builder: (ctx, constraints) {
                          _lastViewerSize = constraints.biggest;
                          return GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onDoubleTapDown: (details) => _handleDoubleTap(details.localPosition, constraints.biggest),
                            onDoubleTap: () {},
                            onTapUp: (details) => _handleRadiographTap(details.localPosition, constraints.biggest),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                _buildRadiographImage(),
                                _buildOverlayLayer(),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    // BOTÓN A: AMPLIAR (Esquina superior derecha de la radiografía según Figma O-006)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: _buildRadiographFloatingButton(
                        key: const Key('fullscreen_btn'),
                        icon: Icons.fullscreen_rounded,
                        tooltip: 'Ampliar Radiografía (O-163)',
                        onPressed: _toggleFullscreenMode,
                      ),
                    ),
                    // BOTÓN B: CAPAS (Lateral derecho, cerca de la esquina inferior derecha según Figma O-006)
                    Positioned(
                      bottom: 10,
                      right: 10,
                      child: _buildRadiographFloatingButton(
                        key: const Key('layers_btn'),
                        icon: Icons.layers_outlined,
                        tooltip: 'Capas y Modelos IA (O-156)',
                        onPressed: _openLayersModal,
                      ),
                    ),
                    // BOTÓN C: CONTROLES DE ZOOM FLOTANTES (+ / - / Restablecer)
                    Positioned(
                      bottom: 10,
                      left: 10,
                      child: _buildFloatingZoomControls(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // 4. Panel Inferior tipo Bottom Sheet según Figma O-141 / O-006
        Expanded(
          flex: 6,
          child: _buildBottomSheetReviewPanel(
            cardBg: cardBg,
            primary: primary,
            caries: caries,
            teeth: teeth,
            isDark: isDark,
          ),
        ),
      ],
    );
  }



  Widget _buildRadiographFloatingButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: Colors.transparent,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          key: key,
          onTap: onPressed,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xCC0F172A),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white24, width: 0.8),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black45,
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              icon,
              size: 20,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  // Animación fluida de matriz de transformación (Google Maps Style)
  void _animateToMatrix(Matrix4 targetMatrix) {
    _zoomAnimation?.removeListener(_onZoomAnimUpdate);
    _zoomAnimCtrl.reset();
    _zoomAnimation = Matrix4Tween(
      begin: _transformCtrl.value,
      end: targetMatrix,
    ).animate(CurvedAnimation(parent: _zoomAnimCtrl, curve: Curves.easeOutCubic));
    _zoomAnimation!.addListener(_onZoomAnimUpdate);
    _zoomAnimCtrl.forward();
  }

  void _onZoomAnimUpdate() {
    if (_zoomAnimation != null) {
      _transformCtrl.value = _zoomAnimation!.value;
    }
  }

  // Control visible: Botón + (Acercar)
  void _zoomIn() {
    final matrix = _transformCtrl.value;
    final currentScale = matrix.getMaxScaleOnAxis();
    if (currentScale >= 5.8) return;

    final targetScale = (currentScale * 1.5).clamp(0.8, 6.0);
    final ratio = targetScale / currentScale;

    final viewSize = _lastViewerSize ?? const Size(400, 250);
    final px = viewSize.width / 2.0;
    final py = viewSize.height / 2.0;

    final tx = matrix.storage[12];
    final ty = matrix.storage[13];

    final newTx = ratio * tx + (1.0 - ratio) * px;
    final newTy = ratio * ty + (1.0 - ratio) * py;

    final targetMatrix = Matrix4.identity()
      ..storage[0] = targetScale
      ..storage[5] = targetScale
      ..storage[10] = 1.0
      ..storage[12] = newTx
      ..storage[13] = newTy
      ..storage[15] = 1.0;

    _animateToMatrix(targetMatrix);
  }

  // Control visible: Botón − (Alejar)
  void _zoomOut() {
    final matrix = _transformCtrl.value;
    final currentScale = matrix.getMaxScaleOnAxis();
    if (currentScale <= 0.85) return;

    final targetScale = (currentScale / 1.5).clamp(0.8, 6.0);
    if (targetScale <= 1.05) {
      _resetZoom();
      return;
    }

    final ratio = targetScale / currentScale;
    final viewSize = _lastViewerSize ?? const Size(400, 250);
    final px = viewSize.width / 2.0;
    final py = viewSize.height / 2.0;

    final tx = matrix.storage[12];
    final ty = matrix.storage[13];

    final newTx = ratio * tx + (1.0 - ratio) * px;
    final newTy = ratio * ty + (1.0 - ratio) * py;

    final targetMatrix = Matrix4.identity()
      ..storage[0] = targetScale
      ..storage[5] = targetScale
      ..storage[10] = 1.0
      ..storage[12] = newTx
      ..storage[13] = newTy
      ..storage[15] = 1.0;

    _animateToMatrix(targetMatrix);
  }

  // Control visible: Botón de Restablecimiento (Vista panorámica completa)
  void _resetZoom() {
    _animateToMatrix(Matrix4.identity());
  }

  // Gesto táctil: Doble toque sobre punto focal (Double tap to zoom)
  void _handleDoubleTap(Offset localPos, Size containerSize) {
    final matrix = _transformCtrl.value;
    final currentScale = matrix.getMaxScaleOnAxis();

    final px = localPos.dx * currentScale + matrix.storage[12];
    final py = localPos.dy * currentScale + matrix.storage[13];

    double targetScale;
    if (currentScale < 1.8) {
      targetScale = 2.5; // Nivel 3: Detalle Clínico
    } else if (currentScale < 3.5) {
      targetScale = 4.0; // Nivel 4: Inspección Focal
    } else {
      _resetZoom(); // Regresar a vista panorámica
      return;
    }

    final ratio = targetScale / currentScale;
    final tx = matrix.storage[12];
    final ty = matrix.storage[13];

    final newTx = ratio * tx + (1.0 - ratio) * px;
    final newTy = ratio * ty + (1.0 - ratio) * py;

    final targetMatrix = Matrix4.identity()
      ..storage[0] = targetScale
      ..storage[5] = targetScale
      ..storage[10] = 1.0
      ..storage[12] = newTx
      ..storage[13] = newTy
      ..storage[15] = 1.0;

    _animateToMatrix(targetMatrix);
  }

  // Barra de Controles Flotantes Compactos de Zoom (Figma O-163: Fondo celeste translúcido ~70%, íconos blancos)
  Widget _buildFloatingZoomControls() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Botón de Restablecimiento a Vista Completa
        Material(
          color: const Color(0xFF0284C7).withValues(alpha: 0.70),
          shape: const CircleBorder(),
          elevation: 4,
          shadowColor: Colors.black38,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 0.9),
            ),
            child: InkWell(
              key: const Key('zoom_reset_btn'),
              customBorder: const CircleBorder(),
              onTap: _resetZoom,
              child: const Padding(
                padding: EdgeInsets.all(8.0),
                child: Icon(Icons.fit_screen_outlined, size: 18, color: Colors.white),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        // Cluster vertical: Botón + y Botón - según Figma O-163
        Material(
          color: const Color(0xFF0284C7).withValues(alpha: 0.70),
          borderRadius: BorderRadius.circular(14),
          elevation: 4,
          shadowColor: Colors.black38,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 0.9),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  key: const Key('zoom_in_btn'),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
                  onTap: _zoomIn,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Icon(Icons.add, size: 20, color: Colors.white),
                  ),
                ),
                Container(
                  width: 24,
                  height: 0.9,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
                InkWell(
                  key: const Key('zoom_out_btn'),
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
                  onTap: _zoomOut,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Icon(Icons.remove, size: 20, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // Manejo de interacción táctil sobre la radiografía para seleccionar piezas o hallazgos
  void _handleRadiographTap(Offset localPos, Size containerSize) {
    _lastViewerSize = containerSize;
    if (_analysis == null) return;
    final meta = _analysis?['image_metadata'];
    final imgW = (meta?['width'] as num?)?.toDouble() ?? 0.0;
    final imgH = (meta?['height'] as num?)?.toDouble() ?? 0.0;
    if (imgW <= 0 || imgH <= 0) return;

    final w = containerSize.width;
    final h = containerSize.height;

    final double scale = (w / imgW < h / imgH) ? (w / imgW) : (h / imgH);
    final double dispW = imgW * scale;
    final double dispH = imgH * scale;
    final double offsetX = (w - dispW) / 2.0;
    final double offsetY = (h - dispH) / 2.0;

    double toX(double normX) => offsetX + (normX * dispW);
    double toY(double normY) => offsetY + (normY * dispH);

    final caries = _getEffectiveRawCaries();
    final teeth = List<dynamic>.from(_analysis?['teeth'] ?? _analysis?['teeth_detections'] ?? []);

    // 1. Prioridad: Comprobar si tocó alguna sospecha de caries IA
    for (var c in caries) {
      final norm = c['box_normalized'];
      if (norm != null) {
        final rect = Rect.fromLTRB(
          toX((norm['x1_norm'] as num).toDouble()),
          toY((norm['y1_norm'] as num).toDouble()),
          toX((norm['x2_norm'] as num).toDouble()),
          toY((norm['y2_norm'] as num).toDouble()),
        ).inflate(24.0);

        if (rect.contains(localPos)) {
          setState(() {
            _selectedFindingId = c['caries_id']?.toString();
          });
          return;
        }
      }
    }

    // 2. Comprobar si tocó alguna lesión manual agregada (O-160)
    for (var m in _manualLesions) {
      final norm = m['box_normalized'];
      if (norm != null) {
        final rect = Rect.fromLTRB(
          toX((norm['x1_norm'] as num).toDouble()),
          toY((norm['y1_norm'] as num).toDouble()),
          toX((norm['x2_norm'] as num).toDouble()),
          toY((norm['y2_norm'] as num).toDouble()),
        ).inflate(24.0);

        if (rect.contains(localPos)) {
          setState(() {
            _selectedFindingId = m['caries_id']?.toString();
          });
          return;
        }
      }
    }

    // 3. Comprobar si tocó alguna pieza dental FDI
    for (var t in teeth) {
      final norm = t['box_normalized'];
      if (norm != null) {
        final rect = Rect.fromLTRB(
          toX((norm['x1_norm'] as num).toDouble()),
          toY((norm['y1_norm'] as num).toDouble()),
          toX((norm['x2_norm'] as num).toDouble()),
          toY((norm['y2_norm'] as num).toDouble()),
        ).inflate(10.0);

        if (rect.contains(localPos)) {
          final toothFdi = t['fdi']?.toString() ?? t['tooth_fdi']?.toString();
          final associated = caries.firstWhere(
            (c) => c['associated_fdi']?.toString() == toothFdi,
            orElse: () => null,
          );
          if (associated != null) {
            setState(() {
              _selectedFindingId = associated['caries_id']?.toString();
            });
            return;
          }
          for (final m in _manualLesions) {
            if (m['tooth_fdi']?.toString() == toothFdi || m['associated_fdi']?.toString() == toothFdi) {
              setState(() {
                _selectedFindingId = m['caries_id']?.toString();
              });
              return;
            }
          }
          for (final tx in _additionalTreatments) {
            if (tx['tooth_fdi']?.toString() == toothFdi) {
              setState(() {
                _selectedFindingId = tx['id']?.toString();
              });
              return;
            }
          }
        }
      }
    }
  }

  // Indicador Flotante de Zoom Semántico (Google Maps Style)
  Widget _buildSemanticZoomBadge() {
    return ValueListenableBuilder<Matrix4>(
      valueListenable: _transformCtrl,
      builder: (context, matrix, _) {
        final zoom = matrix.getMaxScaleOnAxis();
        String badgeText;
        IconData badgeIcon;
        if (zoom < 1.35) {
          badgeText = '${zoom.toStringAsFixed(1)}x · Nivel 1: Vista General';
          badgeIcon = Icons.zoom_out_map;
        } else if (zoom < 2.1) {
          badgeText = '${zoom.toStringAsFixed(1)}x · Nivel 2: Piezas FDI';
          badgeIcon = Icons.grid_view;
        } else if (zoom < 3.2) {
          badgeText = '${zoom.toStringAsFixed(1)}x · Nivel 3: Detalle Clínico';
          badgeIcon = Icons.zoom_in;
        } else {
          badgeText = '${zoom.toStringAsFixed(1)}x · Nivel 4: Inspección Focal';
          badgeIcon = Icons.biotech;
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xCC0F172A),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.7), width: 1.0),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 1)),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(badgeIcon, size: 12, color: const Color(0xFF38BDF8)),
              const SizedBox(width: 5),
              Text(
                badgeText,
                style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
      },
    );
  }

  // O-141: Visor sin hallazgo seleccionado

  // =========================================================================
  // BADGES Y COMPONENTES VISUALES FIGMA O-141 / O-006
  // =========================================================================
  Widget _buildPriorityBadge(String priorityLevel) {
    Color bg;
    Color fg;
    switch (priorityLevel) {
      case 'Alta':
        bg = const Color(0xFFFEF2F2);
        fg = const Color(0xFFDC2626);
        break;
      case 'Media':
        bg = const Color(0xFFFFFBEB);
        fg = const Color(0xFFD97706);
        break;
      case 'Baja':
      default:
        bg = const Color(0xFFF1F5F9);
        fg = const Color(0xFF475569);
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Text(
        'Prioridad $priorityLevel',
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }

  Widget _buildSeverityBadge(String cid, String? sevVal, String? sevStatus, bool isDark) {
    Color bg;
    Color fg;
    String label;
    final bool hasSev = sevVal != null && sevVal.trim().isNotEmpty && sevVal != 'null';

    String? origAi = _cleanNullableText(_reviewedActions[cid]?['ai_severity']);
    if (origAi == null) {
      for (final item in _getEffectiveRawCaries()) {
        if (item is Map && item['caries_id']?.toString() == cid) {
          origAi = _getOriginalAiSeverity(Map<String, dynamic>.from(item));
          break;
        }
      }
    }
    final String? expSug = hasSev ? _getExperimentalSuggestedSeverity(cid) : null;
    final String effectiveStatus = (hasSev && (sevStatus == 'PROFESSIONAL_CONFIRMED' || sevStatus == 'PROFESSIONAL_CORRECTED'))
        ? _resolveProfessionalSeverityStatus(
            selectedSeverity: sevVal,
            originalAiSeverity: origAi,
            experimentalSuggestedSeverity: expSug,
            fallbackStatus: sevStatus,
          )
        : (sevStatus ?? 'UNDETERMINED');

    switch (effectiveStatus) {
      case 'PROFESSIONAL_CORRECTED':
        bg = isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
        fg = const Color(0xFF10B981);
        label = hasSev ? '$sevVal · Corregida (Odontólogo)' : 'Por definir';
        break;
      case 'PROFESSIONAL_CONFIRMED':
        bg = isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
        fg = const Color(0xFF10B981);
        label = hasSev ? '$sevVal · Confirmada (Odontólogo)' : 'Por definir';
        break;
      case 'AI_PREDICTED':
        bg = isDark ? const Color(0xFF0C4A6E) : const Color(0xFFE0F2FE);
        fg = const Color(0xFF0284C7);
        label = hasSev ? '$sevVal · IA' : 'Sin severidad IA · Por definir';
        break;
      case 'BLOCKED_PROVENANCE':
      case 'NOT_RUN':
      case 'UNAVAILABLE':
      case 'FAILED':
      case 'ERROR':
      case 'PROCESSING':
        final expSug = _getExperimentalSuggestedSeverity(cid);
        bg = isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7);
        fg = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
        label = hasSev
            ? '$sevVal · Manual'
            : (expSug != null ? 'Exp. $expSug · Por validar' : 'Sin severidad IA · Por definir');
        break;
      case 'UNDETERMINED':
      case 'DEFAULT_UNCONFIRMED':
      default:
        bg = isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9);
        fg = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
        label = hasSev ? '$sevVal · Por definir' : 'Sin severidad · Por definir';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: fg.withValues(alpha: 0.35), width: 0.9),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildModifiedBadge(String cid, {bool isDark = false}) {
    return Container(
      key: Key('badge_modified_$cid'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C4A6E).withValues(alpha: 0.35) : const Color(0xFFE0F2FE),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF7DD3FC), width: 0.9),
      ),
      child: const Text(
        'MODIFICADO',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: Color(0xFF0284C7),
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _buildOriginBadge(Map<String, dynamic> c, {bool isDark = false}) {
    final isAddedTreatment = c['is_treatment'] == true ||
        c['type'] == 'TRATAMIENTO_ADICIONAL' ||
        c['is_manual'] == true;
    final String label = isAddedTreatment ? 'Añadido' : 'IA';
    final Color bg = isAddedTreatment
        ? (isDark ? const Color(0xFF0C4A6E).withValues(alpha: 0.35) : const Color(0xFFE0F2FE))
        : (isDark ? const Color(0xFF312E81).withValues(alpha: 0.3) : const Color(0xFFEEF2FF));
    final Color fg = isAddedTreatment ? const Color(0xFF0284C7) : const Color(0xFF4F46E5);
    final Color border = isAddedTreatment ? const Color(0xFFBAE6FD) : const Color(0xFFC7D2FE);

    final id = c['id'] ?? c['caries_id'] ?? 'c';

    return Container(
      key: Key('origin_badge_$id'),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border, width: 0.9),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: fg,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  // =========================================================================
  // LISTA UNIFICADA DE ANOTACIONES CLÍNICAS (IA + MANUALES + TRATAMIENTOS)
  // =========================================================================
  List<Map<String, dynamic>> _getAllAnnotationsList([List<dynamic>? customCaries]) {
    final caries = customCaries ?? _getEffectiveRawCaries();
    final allAnnotations = <Map<String, dynamic>>[];
    for (var c in caries) {
      final cid = c['caries_id']?.toString() ?? 'c';
      _getOrAssignCorrelative(cid);
      final item = Map<String, dynamic>.from(c);
      final actionData = _reviewedActions[cid];
      if (actionData != null) {
        if (actionData['procedure'] != null) item['procedure'] = actionData['procedure'];
        if (actionData['procedure_id'] != null) item['procedure_id'] = actionData['procedure_id'];
        if (actionData['price'] != null) item['price'] = actionData['price'];
        if (actionData['duration_value'] != null) item['duration_value'] = actionData['duration_value'];
        if (actionData['duration_unit'] != null) item['duration_unit'] = actionData['duration_unit'];
        if (actionData['tooth_fdi'] != null) item['associated_fdi'] = actionData['tooth_fdi'];
        if (actionData['notes'] != null) item['notes'] = actionData['notes'];
        if (actionData['visual_status'] != null) item['visual_status'] = actionData['visual_status'];
      }
      allAnnotations.add(item);
    }
    for (var m in _manualLesions) {
      final mid = m['caries_id']?.toString() ?? 'm';
      _getOrAssignCorrelative(mid);
      final item = Map<String, dynamic>.from(m);
      item['is_manual'] = true;
      final actionData = _reviewedActions[mid];
      if (actionData != null && actionData['visual_status'] != null) {
        item['visual_status'] = actionData['visual_status'];
      }
      allAnnotations.add(item);
    }
    for (var tx in _additionalTreatments) {
      final txid = tx['id']?.toString() ?? 'tx';
      _getOrAssignCorrelative(txid);
      final item = Map<String, dynamic>.from(tx);
      item['is_treatment'] = true;
      item['is_manual'] = true;
      final actionData = _reviewedActions[txid];
      if (actionData != null && actionData['visual_status'] != null) {
        item['visual_status'] = actionData['visual_status'];
      }
      allAnnotations.add(item);
    }
    allAnnotations.sort((a, b) {
      final idA = (a['id'] ?? a['caries_id'] ?? '').toString();
      final idB = (b['id'] ?? b['caries_id'] ?? '').toString();
      return _getOrAssignCorrelative(idA).compareTo(_getOrAssignCorrelative(idB));
    });
    return allAnnotations;
  }

  // =========================================================================
  // PANEL INFERIOR TIPO BOTTOM SHEET SEGÚN FIGMA O-141 / O-006
  // =========================================================================
  Widget _buildBottomSheetReviewPanel({
    required Color cardBg,
    required Color primary,
    required List<dynamic> caries,
    required List<dynamic> teeth,
    required bool isDark,
  }) {
    final allAnnotations = _getAllAnnotationsList(caries);

    // Hallazgo seleccionado actual si existe
    Map<String, dynamic>? selectedFinding;
    if (_selectedFindingId != null) {
      for (var c in allAnnotations) {
        final cid = (c['id'] ?? c['caries_id'])?.toString();
        if (cid == _selectedFindingId) {
          selectedFinding = Map<String, dynamic>.from(c);
          break;
        }
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.08),
            blurRadius: 14,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        children: [
          if (_isSavingReview)
            const LinearProgressIndicator(minHeight: 3, color: Color(0xFF0284C7)),
          // Drag handle pill superior
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Cabecera del Panel Inferior
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Icon(
                  _selectedFindingId == null ? Icons.fact_check_outlined : Icons.remove_red_eye_outlined,
                  size: 16,
                  color: const Color(0xFF0284C7),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isReadOnly
                            ? (_selectedFindingId == null
                                ? 'P-019 · Radiografía Panorámica'
                                : 'P-019 · Detalle de Hallazgo')
                            : (_selectedFindingId == null
                                ? 'O-141 · Visor sin hallazgo seleccionado'
                                : 'O-006 · Visor con hallazgo seleccionado'),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (_savedReview != null || widget.isReadOnly)
                        Text(
                          '✓ Validación clínica: $_effectiveDentistName',
                          style: const TextStyle(fontSize: 10, color: Color(0xFF10B981), fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                if (!widget.isReadOnly) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    key: const Key('open_review_modal_btn'),
                    onPressed: _openReviewFindingsModal,
                    icon: const Icon(Icons.checklist, size: 14),
                    label: const Text('Revisar (O-065)', style: TextStyle(fontSize: 11)),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Divider(height: 1),

          // Contenido scrollable vertical del Bottom Sheet
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(left: 16, right: 16, top: 12, bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Tarjeta Superior: O-141 (Sin selección) vs O-006 (Con selección)
                  if (_selectedFindingId == null || selectedFinding == null)
                    Container(
                      key: const Key('o141_no_selection_card'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F243A) : const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isDark ? const Color(0xFF0284C7).withValues(alpha: 0.4) : const Color(0xFFBAE6FD),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.touch_app_outlined, color: Color(0xFF0284C7), size: 24),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Selecciona un hallazgo',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Apoyo diagnóstico · Revisión profesional',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Builder(builder: (ctx) {
                      final cid = (selectedFinding!['id'] ?? selectedFinding['caries_id'])?.toString() ?? 'c';
                      final isTx = selectedFinding['is_treatment'] == true || selectedFinding['type'] == 'TRATAMIENTO_ADICIONAL';
                      final current = _reviewedActions[cid] ?? {'action': isTx ? 'CONFIRMED' : 'PENDING', 'tooth_fdi': selectedFinding['tooth_fdi'] ?? selectedFinding['associated_fdi']};
                      final rawFdi = int.tryParse(current['tooth_fdi']?.toString() ?? selectedFinding['tooth_fdi']?.toString() ?? selectedFinding['associated_fdi']?.toString() ?? '') ?? _selectedToothFdi ?? 11;
                      final toothNameSpanish = DentalSpanishNomenclature.getToothName(rawFdi);
                      final conf = _parseConfidence(selectedFinding['confidence']);

                      return Container(
                        key: const Key('o006_selected_finding_card'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF0284C7), width: 1.5),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF0284C7),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          'Pieza $rawFdi',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _buildOriginBadge(selectedFinding, isDark: isDark),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isTx
                                        ? '$toothNameSpanish • ${selectedFinding['procedure'] ?? selectedFinding['name']}'
                                        : toothNameSpanish,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  isTx
                                      ? 'S/ ${(selectedFinding['price'] as num? ?? 0.0).toStringAsFixed(2)}'
                                      : DentalSpanishNomenclature.formatConfidence(conf),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: isTx
                                        ? const Color(0xFF0284C7)
                                        : (conf >= 0.70 ? const Color(0xFF0284C7) : const Color(0xFFF59E0B)),
                                  ),
                                ),
                                Text(
                                  isTx ? 'Presupuesto DRAFT' : 'Confianza del modelo',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: Colors.grey,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            IconButton(
                              key: const Key('deselect_finding_btn'),
                              icon: const Icon(Icons.clear_rounded, size: 20, color: Colors.grey),
                              tooltip: 'Cerrar selección',
                              onPressed: () => setState(() => _selectedFindingId = null),
                            ),
                          ],
                        ),
                      );
                    }),

                  // 2. Encabezado Oficial de Predicciones Preliminares Figma
                  Padding(
                    padding: const EdgeInsets.only(top: 18, bottom: 8),
                    child: Text(
                      'PREDICCIONES PRELIMINARES. REVISA PIEZA, SEVERIDAD Y CONFIANZA ANTES DE APROBAR O CORREGIR LOS HALLAZGOS',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                  ),

                  // 3. Lista de Anotaciones Clínicas (IA y Tratamientos Añadidos O-160)
                  if (allAnnotations.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      margin: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.check_circle_outline, color: Color(0xFF10B981), size: 36),
                          const SizedBox(height: 8),
                          const Text(
                            'No se detectaron sospechas de caries en esta radiografía.',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '(${teeth.length} piezas dentales analizadas con normalidad clínica)',
                            style: const TextStyle(fontSize: 11, color: Colors.grey),
                          ),
                          if (!widget.isReadOnly) ...[
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text('+ Añadir Lesión Manualmente (O-160)'),
                              onPressed: _openAddManualLesionDialog,
                            ),
                          ],
                        ],
                      ),
                    )
                  else
                    ...allAnnotations.asMap().entries.map((entry) {
                      final c = entry.value;
                      final isTreatment = c['is_treatment'] == true || c['type'] == 'TRATAMIENTO_ADICIONAL';
                      final cid = (c['id'] ?? c['caries_id'])?.toString() ?? 'c';
                      final isSelected = _selectedFindingId == cid;
                      final current = _reviewedActions[cid] ?? {'action': isTreatment ? 'CONFIRMED' : 'PENDING', 'tooth_fdi': c['tooth_fdi'] ?? c['associated_fdi']};
                      final action = current['action'] ?? (isTreatment ? 'CONFIRMED' : 'PENDING');

                      // Determinar estado visual desacoplado (EDITED, ACCEPTED, DISCARDED, PENDING)
                      final visualStatus = current['visual_status']?.toString() ??
                          c['visual_status']?.toString() ??
                          (action == 'DISCARDED'
                              ? 'DISCARDED'
                              : (action == 'CONFIRMED'
                                  ? 'ACCEPTED'
                                  : (isTreatment ? 'ACCEPTED' : 'PENDING')));

                      final isVisualDiscarded = visualStatus == 'DISCARDED' || action == 'DISCARDED';
                      final isVisualEdited = !isVisualDiscarded && visualStatus == 'EDITED';
                      final isVisualAccepted = !isVisualDiscarded && !isVisualEdited && (visualStatus == 'ACCEPTED' || action == 'CONFIRMED');

                      final isConfirmed = isVisualAccepted;
                      final isDiscarded = isVisualDiscarded;
                      final fdi = int.tryParse(current['tooth_fdi']?.toString() ?? c['tooth_fdi']?.toString() ?? c['associated_fdi']?.toString() ?? '') ?? 11;
                      final conf = _parseConfidence(c['confidence']);
                      
                      final String priorityLevel;
                      final String priorityReason;
                      if (isTreatment) {
                        priorityLevel = c['priority']?.toString() ?? 'Media';
                        priorityReason = 'Procedimiento planificado por odontólogo.';
                      } else {
                        final prioInfo = _calculateFindingPriority(c, fdi);
                        priorityLevel = prioInfo['level'] as String;
                        priorityReason = prioInfo['reason'] as String;
                      }

                      final String? sevVal = isTreatment
                          ? c['severity']?.toString()
                          : _getFindingSeverityValue(cid, c);
                      final String sevStatus = isTreatment
                          ? (c['severity_status']?.toString() ??
                              ((sevVal != null && sevVal.isNotEmpty) ? 'PROFESSIONAL_CONFIRMED' : 'UNDETERMINED'))
                          : _getFindingSeverityStatus(cid, c);
                      final description = isTreatment ? '' : _generateFindingDescription(c, fdi);
                      final corrNum = _getOrAssignCorrelative(cid);
                      final annotationNumStr = 'ANOTACIÓN ${corrNum.toString().padLeft(2, '0')}';

                      // ===============================================================
                      // ESTILOS DINÁMICOS SEGÚN ESTADO DE REVISIÓN (FIGMA O-006 / O-138)
                      // ===============================================================
                      final Color headerNumColor = isVisualEdited
                          ? const Color(0xFF0284C7)
                          : (isConfirmed
                              ? const Color(0xFF16A34A)
                              : isDiscarded
                                  ? const Color(0xFFDC2626)
                                  : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569)));

                      final Color toothBg = isVisualEdited
                          ? (isDark ? const Color(0xFF0C4A6E).withValues(alpha: 0.35) : const Color(0xFFE0F2FE))
                          : (isConfirmed
                              ? (isDark ? const Color(0xFF064E3B).withValues(alpha: 0.35) : const Color(0xFFDCFCE7))
                              : isDiscarded
                                  ? (isDark ? const Color(0xFF450A0A).withValues(alpha: 0.35) : const Color(0xFFFEE2E2))
                                  : const Color(0xFF0284C7).withValues(alpha: isDark ? 0.25 : 0.12));

                      final Color toothBorder = isVisualEdited
                          ? const Color(0xFF7DD3FC)
                          : (isConfirmed
                              ? const Color(0xFF86EFAC)
                              : isDiscarded
                                  ? const Color(0xFFFECACA)
                                  : const Color(0xFF0284C7).withValues(alpha: 0.4));

                      final Color toothTextColor = isVisualEdited
                          ? const Color(0xFF0284C7)
                          : (isConfirmed
                              ? const Color(0xFF15803D)
                              : isDiscarded
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF0284C7));

                      final Color boxBg = isVisualEdited
                          ? (isDark ? const Color(0xFF0C4A6E).withValues(alpha: 0.35) : const Color(0xFFE0F2FE))
                          : (isConfirmed
                              ? (isDark ? const Color(0xFF064E3B).withValues(alpha: 0.22) : const Color(0xFFF0FDF4))
                              : isDiscarded
                                  ? (isDark ? const Color(0xFF450A0A).withValues(alpha: 0.22) : const Color(0xFFFEF2F2))
                                  : (isDark ? const Color(0xFF1E293B) : Colors.white));

                      final Color boxBorder = isVisualEdited
                          ? (isDark ? const Color(0xFF0284C7) : const Color(0xFF7DD3FC))
                          : (isConfirmed
                              ? (isDark ? const Color(0xFF065F46) : const Color(0xFFBBF7D0))
                              : isDiscarded
                                  ? (isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFECACA))
                                  : isSelected
                                      ? const Color(0xFF0284C7)
                                      : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)));

                      final Color boxTextColor = isVisualEdited
                          ? (isDark ? const Color(0xFFE0F2FE) : const Color(0xFF075985))
                          : (isConfirmed
                              ? (isDark ? const Color(0xFFD1FAE5) : const Color(0xFF166534))
                              : isDiscarded
                                  ? const Color(0xFFDC2626)
                                  : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155)));

                      final Color subTextColor = isVisualEdited
                          ? (isDark ? const Color(0xFFBAE6FD) : const Color(0xFF0369A1))
                          : (isConfirmed
                              ? (isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D))
                              : isDiscarded
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF64748B));

                      final TextDecoration? textDec = isDiscarded ? TextDecoration.lineThrough : null;

                      // Doble relieve exterior (sombra superior e inferior) en MODIFICADO; sutil inferior en ACEPTADO
                      final List<BoxShadow>? boxElevatedShadow = isVisualEdited
                          ? [
                              const BoxShadow(
                                color: Color(0x330284C7),
                                offset: Offset(0, -3),
                                blurRadius: 7,
                                spreadRadius: 0,
                              ),
                              const BoxShadow(
                                color: Color(0x330284C7),
                                offset: Offset(0, 3),
                                blurRadius: 7,
                                spreadRadius: 0,
                              ),
                            ]
                          : (isConfirmed
                              ? [
                                  BoxShadow(
                                    color: const Color(0xFF16A34A).withValues(alpha: 0.16),
                                    offset: const Offset(0, 3),
                                    blurRadius: 7,
                                    spreadRadius: 0,
                                  ),
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    offset: const Offset(0, 1),
                                    blurRadius: 3,
                                  ),
                                ]
                              : (isSelected && !isDiscarded)
                                  ? [
                                      BoxShadow(
                                        color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null);

                      return GestureDetector(
                        key: Key('finding_card_$cid'),
                        onTap: () => setState(() => _selectedFindingId = cid),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // ===================================================================
                              // A. ENCABEZADO DE ANOTACIÓN — FUERA DEL CUADRO DE DESCRIPCIÓN
                              // ===================================================================
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                                child: Row(
                                  children: [
                                    // Izquierda y Centro: ANOTACIÓN XX, PIEZA YY, Severidad, Prioridad
                                    Expanded(
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          AnimatedDefaultTextStyle(
                                            duration: const Duration(milliseconds: 200),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.5,
                                              color: headerNumColor,
                                              decoration: textDec,
                                              decorationColor: headerNumColor,
                                            ),
                                            child: Text(annotationNumStr),
                                          ),
                                          AnimatedContainer(
                                            duration: const Duration(milliseconds: 200),
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                                            decoration: BoxDecoration(
                                              color: toothBg,
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(color: toothBorder, width: 0.9),
                                            ),
                                            child: Text(
                                              'Pieza $fdi',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: toothTextColor,
                                                letterSpacing: 0.3,
                                                decoration: textDec,
                                                decorationColor: toothTextColor,
                                              ),
                                            ),
                                          ),
                                          _buildSeverityBadge(cid, sevVal, sevStatus, isDark),
                                          _buildPriorityBadge(priorityLevel),
                                          _buildOriginBadge(c, isDark: isDark),
                                          if (isVisualEdited) _buildModifiedBadge(cid, isDark: isDark),
                                          if (widget.isReadOnly)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                              decoration: BoxDecoration(
                                                color: isConfirmed
                                                    ? const Color(0xFFDCFCE7)
                                                    : isVisualEdited
                                                        ? const Color(0xFFE0F2FE)
                                                        : isDiscarded
                                                            ? const Color(0xFFFEE2E2)
                                                            : const Color(0xFFFEF3C7),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: isConfirmed
                                                      ? const Color(0xFF86EFAC)
                                                      : isVisualEdited
                                                          ? const Color(0xFF7DD3FC)
                                                          : isDiscarded
                                                              ? const Color(0xFFFECACA)
                                                              : const Color(0xFFFDE68A),
                                                ),
                                              ),
                                              child: Text(
                                                isConfirmed
                                                    ? '✓ Confirmado por odontólogo'
                                                    : isVisualEdited
                                                        ? '✎ Corregido en consulta'
                                                        : isDiscarded
                                                            ? '✕ Descartado en revisión'
                                                            : '⧗ Predicción asistencial preliminar',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: isConfirmed
                                                      ? const Color(0xFF15803D)
                                                      : isVisualEdited
                                                          ? const Color(0xFF0284C7)
                                                          : isDiscarded
                                                              ? const Color(0xFFDC2626)
                                                              : const Color(0xFFB45309),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    if (!widget.isReadOnly) ...[
                                      const SizedBox(width: 4),

                                      // Derecha: Acciones Aceptar, Editar, Descartar
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            key: Key('accept_finding_'),
                                            tooltip: isConfirmed ? 'Hallazgo confirmado' : 'Aceptar hallazgo',
                                            icon: Icon(
                                              isConfirmed ? Icons.check_circle : Icons.check_circle_outline,
                                              size: 20,
                                              color: isConfirmed ? const Color(0xFF16A34A) : const Color(0xFF94A3B8),
                                            ),
                                            padding: const EdgeInsets.all(4),
                                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                            onPressed: isTreatment
                                                ? () => _acceptAdditionalTreatment(cid, fdi)
                                                : () => _acceptFinding(cid, fdi),
                                          ),
                                          const SizedBox(width: 2),
                                          IconButton(
                                            key: Key('edit_finding_'),
                                            tooltip: isTreatment ? 'Editar tratamiento (O-009)' : 'Editar hallazgo y tratamiento (O-009)',
                                            icon: Icon(
                                              isVisualEdited ? Icons.edit : Icons.edit_outlined,
                                              size: 20,
                                              color: isVisualEdited
                                                  ? const Color(0xFF0284C7)
                                                  : (c['procedure'] != null ? const Color(0xFF2563EB) : const Color(0xFF94A3B8)),
                                            ),
                                            padding: const EdgeInsets.all(4),
                                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                            onPressed: isTreatment
                                                ? () => _editAdditionalTreatment(c)
                                                : () => _editAiFinding(cid, c),
                                          ),
                                          const SizedBox(width: 2),
                                          IconButton(
                                            key: Key('discard_finding_'),
                                            tooltip: isDiscarded ? 'Hallazgo descartado' : 'Descartar hallazgo',
                                            icon: Icon(
                                              isDiscarded ? Icons.delete : Icons.delete_outline,
                                              size: 20,
                                              color: isDiscarded ? const Color(0xFFDC2626) : const Color(0xFF94A3B8),
                                            ),
                                            padding: const EdgeInsets.all(4),
                                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                            onPressed: isTreatment
                                                ? () => _discardAdditionalTreatment(cid, fdi)
                                                : () => _discardFinding(cid, fdi),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),

                              const SizedBox(height: 6),

                              // ===================================================================
                              // B. CUADRO DE TEXTO — SOLO DESCRIPCIÓN CON EFECTOS FIGMA O-006
                              // ===================================================================
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeInOut,
                                width: double.infinity,
                                margin: const EdgeInsets.symmetric(vertical: 3),
                                decoration: BoxDecoration(
                                  color: boxBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: boxBorder,
                                    width: (isSelected || isConfirmed || isDiscarded || isVisualEdited) ? 1.4 : 1.0,
                                  ),
                                  boxShadow: boxElevatedShadow,
                                ),
                                child: CustomPaint(
                                  foregroundPainter: isDiscarded
                                      ? const InnerTopShadowPainter(
                                          shadowColor: Color(0x35DC2626),
                                          radius: 12.0,
                                          shadowHeight: 12.0,
                                        )
                                      : null,
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        if (isTreatment || (c['procedure'] != null && c['procedure'].toString().isNotEmpty)) ...[
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${c['procedure'] ?? c['name']}',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.bold,
                                                    color: isDiscarded
                                                        ? const Color(0xFFDC2626)
                                                        : (isConfirmed
                                                            ? (isDark ? const Color(0xFFD1FAE5) : const Color(0xFF166534))
                                                            : boxTextColor),
                                                    decoration: textDec,
                                                    decorationColor: const Color(0xFFDC2626),
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                'S/ ${(c['price'] as num? ?? 0.0).toStringAsFixed(2)}',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.bold,
                                                  color: isDiscarded
                                                      ? const Color(0xFFDC2626)
                                                      : const Color(0xFF0284C7),
                                                  decoration: textDec,
                                                  decorationColor: const Color(0xFFDC2626),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 2,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.schedule, size: 12, color: subTextColor),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Duración: ${c['duration_value'] ?? 45} ${c['duration_unit'] ?? 'minutos'}',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: subTextColor,
                                                      decoration: textDec,
                                                      decorationColor: const Color(0xFFDC2626),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (c['procedure_id'] != null)
                                                Text(
                                                  '• Catálogo oficial',
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    color: subTextColor,
                                                    decoration: textDec,
                                                    decorationColor: const Color(0xFFDC2626),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          if (!isTreatment) const SizedBox(height: 8),
                                        ],
                                        if (!isTreatment) ...[
                                          Text(
                                            'Confianza del detector: ${DentalSpanishNomenclature.formatConfidence(conf)}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: subTextColor,
                                              decoration: textDec,
                                              decorationColor: const Color(0xFFDC2626),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            description,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: boxTextColor,
                                              height: 1.35,
                                              decoration: textDec,
                                              decorationColor: const Color(0xFFDC2626),
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            priorityReason,
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontStyle: FontStyle.italic,
                                              color: subTextColor,
                                              decoration: textDec,
                                              decorationColor: const Color(0xFFDC2626),
                                            ),
                                          ),
                                        ],
                                        if (isTreatment && (c['notes']?.toString() ?? '').isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          Text(
                                            c['notes'].toString(),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontStyle: FontStyle.italic,
                                              color: isDiscarded ? const Color(0xFFDC2626) : subTextColor,
                                              decoration: textDec,
                                              decorationColor: const Color(0xFFDC2626),
                                            ),
                                          ),
                                        ] else if (!isTreatment && (c['notes']?.toString() ?? '').isNotEmpty && c['notes'] != description) ...[
                                          const SizedBox(height: 6),
                                          Text(
                                            'Nota: ${c['notes']}',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontStyle: FontStyle.italic,
                                              color: isDiscarded ? const Color(0xFFDC2626) : subTextColor,
                                              decoration: textDec,
                                              decorationColor: const Color(0xFFDC2626),
                                            ),
                                          ),
                                        ],
                                      ],
                                    )
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                  // 4. Añadir Tratamiento Adicional (Sección 9)
                  if (!widget.isReadOnly)
                    TextButton.icon(
                      key: const Key('add_additional_treatment_btn'),
                    onPressed: _openAddAdditionalTreatmentDialog,
                    icon: const Icon(Icons.add_circle_outline, color: Color(0xFF0284C7), size: 18),
                    label: const Text(
                      '+ Añadir Tratamiento Adicional',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // 5. Mostrar segmentación (Attention U-Net) (Sección 10)
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: SwitchListTile(
                        key: const Key('toggle_unet_segmentation_bottom_switch'),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        dense: true,
                        title: const Text(
                          'Mostrar Mapas de Calor (Grad-CAM)',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Visualización actual: segmentación Attention U-Net; Grad-CAM no disponible',
                          style: TextStyle(fontSize: 10, color: Colors.grey),
                        ),
                        value: _showHeatmapMasks,
                        activeThumbColor: const Color(0xFF0284C7),
                        onChanged: (v) => setState(() => _showHeatmapMasks = v),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                ],
              ),
            ),
          ),

          // 6. Botón Principal Persistente: Aprobar Hallazgos y Generar Plan (Sección 11) / Panel Paciente
          if (!widget.isReadOnly)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(
                  top: BorderSide(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    width: 1,
                  ),
                ),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  key: const Key('save_review_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 2,
                  ),
                  onPressed: _openFinalValidationDialog,
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.assignment_turned_in_outlined, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'Aprobar Hallazgos y Generar Plan',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: cardBg,
                border: Border(
                  top: BorderSide(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    width: 1,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Odontólogo: ',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isDark ? Colors.white : const Color(0xFF0F172A)),
                        ),
                        Text(
                          'Estudio:  • ',
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    key: const Key('p019_close_viewer_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: const Text('Volver a Escaneos', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOverlayLayer() {
    final teeth = List<dynamic>.from(_analysis?['teeth'] ?? _analysis?['teeth_detections'] ?? []);
    final rawCaries = _getEffectiveRawCaries();
    final otherFindings = List<dynamic>.from(_analysis?['other_findings'] ?? []);

    final caries = rawCaries.where((c) {
      final conf = _parseConfidence(c['confidence']);
      return conf >= _confidenceThreshold;
    }).toList();

    final Set<int> cariesFdiSet = {};
    for (final c in caries) {
      final raw = c['associated_fdi'] ?? c['tooth_fdi'] ?? c['fdi'];
      final parsed = int.tryParse(raw?.toString() ?? '');
      if (parsed != null) cariesFdiSet.add(parsed);
    }

    // Piezas dentales activas según capas O-141 / O-156
    List<dynamic> activeTeeth = [];
    if (_hideAllAnnotations || _pureHeatmapMode) {
      activeTeeth = [];
    } else if (_showTeeth) {
      // Capa completa: mostrar todas las piezas dentales detectadas (32 piezas)
      activeTeeth = teeth;
    } else if (_showCariesAssociatedFdi) {
      // Capa focal predeterminada: mostrar únicamente piezas con sospecha de caries (ej: FDI 22)
      activeTeeth = teeth.where((t) {
        final fdi = int.tryParse(t['fdi']?.toString() ?? t['tooth_fdi']?.toString() ?? '');
        return fdi != null && cariesFdiSet.contains(fdi);
      }).toList();
    } else {
      activeTeeth = [];
    }

    final meta = _analysis?['image_metadata'];
    final imgW = (meta?['width'] as num?)?.toDouble() ?? 0.0;
    final imgH = (meta?['height'] as num?)?.toDouble() ?? 0.0;

    return CustomPaint(
      painter: PanoramicOverlayPainter(
        teeth: activeTeeth,
        caries: (_showCaries && !_hideAllAnnotations && !_pureHeatmapMode)
            ? caries
            : (_selectedFindingId != null && !_hideAllAnnotations && !_pureHeatmapMode)
                ? caries.where((c) => c['caries_id']?.toString() == _selectedFindingId).toList()
                : [],
        cariesForMasks: (!_hideAllAnnotations) ? caries : [],
        showMasks: _showHeatmapMasks && !_hideAllAnnotations,
        pureHeatmapMode: _pureHeatmapMode,
        otherFindings: _activeFilteredOtherFindings(otherFindings),
        manualLesions: (!_hideAllAnnotations) ? _manualLesions : [],
        selectedFindingId: _selectedFindingId,
        selectedToothFdi: _selectedToothFdi,
        imageWidth: imgW,
        imageHeight: imgH,
        transformationController: _transformCtrl,
      ),
    );
  }


  // =========================================================================
  // PANEL FLOTANTE SUPERIOR DE DETALLE DE HALLAZGO SEGÚN FIGMA O-163
  // =========================================================================
  Widget _buildLandscapeFindingDetailBanner(Map<String, dynamic> finding) {
    final cid = (finding['id'] ?? finding['caries_id'])?.toString() ?? 'c';
    final isTreatment = finding['is_treatment'] == true || finding['type'] == 'TRATAMIENTO_ADICIONAL';
    final current = _reviewedActions[cid] ?? {'action': isTreatment ? 'CONFIRMED' : 'PENDING', 'tooth_fdi': finding['tooth_fdi'] ?? finding['associated_fdi']};
    final rawFdi = int.tryParse(current['tooth_fdi']?.toString() ?? finding['tooth_fdi']?.toString() ?? finding['associated_fdi']?.toString() ?? '') ?? 11;

    final String? sevVal = isTreatment
        ? finding['severity']?.toString()
        : _getFindingSeverityValue(cid, finding);

    final conf = _parseConfidence(finding['confidence']);
    final confFormatted = DentalSpanishNomenclature.formatConfidence(conf);
    final confText = isTreatment ? 'DRAFT' : 'Confianza $confFormatted';

    final String briefDesc;
    if (isTreatment) {
      final proc = finding['procedure'] ?? finding['name'] ?? 'Procedimiento';
      briefDesc = 'Tratamiento planificado: $proc · S/ ${(finding['price'] as num? ?? 0.0).toStringAsFixed(2)}';
    } else {
      briefDesc = _generateFindingDescription(finding, rawFdi);
    }

    final sevStatus = isTreatment
        ? (finding['severity_status']?.toString() ??
            ((sevVal != null && sevVal.isNotEmpty) ? 'PROFESSIONAL_CONFIRMED' : 'UNDETERMINED'))
        : _getFindingSeverityStatus(cid, finding);
    final sevDisplay = (sevVal != null && sevVal.isNotEmpty)
        ? sevVal
        : ((sevStatus == 'BLOCKED_PROVENANCE' ||
                sevStatus == 'NOT_RUN' ||
                sevStatus == 'UNAVAILABLE' ||
                sevStatus == 'FAILED' ||
                sevStatus == 'ERROR' ||
                sevStatus == 'PROCESSING')
            ? 'Sin severidad IA · Por definir'
            : 'Sin severidad · Por definir');
    final clinicalSummary = isTreatment
        ? 'Tratamiento · Pieza $rawFdi · $sevDisplay · $briefDesc'
        : 'Caries · Pieza $rawFdi · $sevDisplay · Confianza $confFormatted · $briefDesc';

    Color sevColor;
    switch (sevVal) {
      case 'D4':
        sevColor = const Color(0xFFEF4444);
        break;
      case 'D3':
        sevColor = const Color(0xFFF97316);
        break;
      case 'D2':
        sevColor = const Color(0xFFFBBF24);
        break;
      case 'D1':
        sevColor = const Color(0xFF10B981);
        break;
      default:
        sevColor = const Color(0xFF94A3B8);
        break;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 260;
        return Container(
          key: const Key('o163_selected_finding_panel'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A).withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF0284C7), width: 1.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Badge Pieza FDI (ej. Pieza 22)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Pieza $rawFdi',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 5),

              // Badge Severidad (ej. D1, D2, D3, D4)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: sevColor.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: sevColor, width: 1.0),
                ),
                child: Text(
                  sevDisplay,
                  style: TextStyle(
                    color: sevColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 5),

              // Badge Confianza (ej. Confianza 36,0 %)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF38BDF8).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF38BDF8).withValues(alpha: 0.6), width: 0.8),
                ),
                child: Text(
                  confText,
                  style: const TextStyle(
                    color: Color(0xFF38BDF8),
                    fontWeight: FontWeight.w600,
                    fontSize: 10.5,
                  ),
                ),
              ),
              if (!isCompact) ...[
                const SizedBox(width: 8),
                // Breve descripción o resumen clínico (ej. Caries · Pieza 22 · D1 · Confianza 36,0 % · Posible lesión cariosa...)
                Expanded(
                  child: Text(
                    clinicalSummary,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ] else
                const Spacer(),
              const SizedBox(width: 4),

              // Botón cerrar / deseleccionar
              InkWell(
                key: const Key('o163_close_detail_panel_btn'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _selectedFindingId = null),
                child: const Padding(
                  padding: EdgeInsets.all(3.0),
                  child: Icon(Icons.close, size: 16, color: Colors.white70),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // =========================================================================
  // O-163: VISOR HORIZONTAL EXPANDIDO (LANDSCAPE) SEGÚN FIGMA O-163
  // =========================================================================
  Widget _buildExpandedLandscapeViewer() {
    final allAnnotations = _getAllAnnotationsList();
    Map<String, dynamic>? selectedFinding;
    if (_selectedFindingId != null) {
      for (var c in allAnnotations) {
        final cid = (c['id'] ?? c['caries_id'])?.toString();
        if (cid == _selectedFindingId) {
          selectedFinding = Map<String, dynamic>.from(c);
          break;
        }
      }
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isLandscapeLayersOpen) {
          setState(() => _isLandscapeLayersOpen = false);
        } else {
          _exitFullscreenLandscape();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Row(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Center(
                      child: InteractiveViewer(
                        key: const Key('panoramic_interactive_viewer'),
                        transformationController: _transformCtrl,
                        minScale: 0.8,
                        maxScale: 6.0,
                        boundaryMargin: const EdgeInsets.all(80),
                        child: AspectRatio(
                          aspectRatio: ((_analysis?['image_metadata']?['aspect_ratio'] as num?)?.toDouble() ?? 2.0).clamp(0.5, 3.5),
                          child: LayoutBuilder(
                            builder: (ctx, constraints) {
                              _lastViewerSize = constraints.biggest;
                              return GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onDoubleTapDown: (details) => _handleDoubleTap(details.localPosition, constraints.biggest),
                                onDoubleTap: () {},
                                onTapUp: (details) => _handleRadiographTap(details.localPosition, constraints.biggest),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    _buildRadiographImage(),
                                    _buildOverlayLayer(),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    // Barra superior flotante de controles Landscape O-163
                    Positioned(
                      top: 12,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xCC0F172A),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white24, width: 0.8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: const Key('landscape_exit_btn'),
                              icon: const Icon(Icons.fullscreen_exit, color: Colors.white, size: 20),
                              tooltip: 'Salir de Pantalla Completa (Volver a Vertical)',
                              onPressed: _exitFullscreenLandscape,
                            ),
                            Container(width: 1, height: 18, color: Colors.white24),
                            const SizedBox(width: 8),
                            const Text(
                              'O-163 · Radiografía Ampliada',
                              style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(width: 10),
                          ],
                        ),
                      ),
                    ),
                    // Panel superior informativo de hallazgo seleccionado según Figma O-163
                    if (_selectedFindingId != null && selectedFinding != null)
                      Positioned(
                        top: 12,
                        left: 236,
                        right: 64,
                        child: _buildLandscapeFindingDetailBanner(selectedFinding),
                      ),
                    // Botón flotante de Capas IA O-163 (esquina superior derecha según Figma)
                    Positioned(
                      top: 12,
                      right: 14,
                      child: Material(
                        color: _isLandscapeLayersOpen
                            ? const Color(0xFF0284C7)
                            : const Color(0xFF0284C7).withValues(alpha: 0.70),
                        borderRadius: BorderRadius.circular(14),
                        elevation: 4,
                        shadowColor: Colors.black38,
                        child: InkWell(
                          key: const Key('landscape_layers_btn'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            setState(() {
                              _isLandscapeLayersOpen = !_isLandscapeLayersOpen;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _isLandscapeLayersOpen
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.35),
                                width: 0.9,
                              ),
                            ),
                            child: const Icon(
                              Icons.layers_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Botones flotantes de Zoom (+ / - / Restablecer) alineados a la derecha
                    Positioned(
                      right: 14,
                      top: 66,
                      child: _buildFloatingZoomControls(),
                    ),
                    // Badge de Zoom Semántico (Google Maps LOD)
                    Positioned(
                      left: 14,
                      bottom: 14,
                      child: _buildSemanticZoomBadge(),
                    ),
                  ],
                ),
              ),
              if (_isLandscapeLayersOpen)
                SizedBox(
                  width: 320,
                  child: _buildLandscapeLayersPanel(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // Panel lateral derecho de capas para landscape (Figma O-163)
  Widget _buildLandscapeLayersPanel() {
    final teeth = List<dynamic>.from(_analysis?['teeth'] ?? _analysis?['teeth_detections'] ?? []);
    final rawCaries = _getEffectiveRawCaries();
    final caries = rawCaries.where((c) {
      final conf = _parseConfidence(c['confidence']);
      return conf >= _confidenceThreshold;
    }).toList();
    final Set<int> cariesFdiSet = {};
    for (final c in caries) {
      final raw = c['associated_fdi'] ?? c['tooth_fdi'] ?? c['fdi'];
      final parsed = int.tryParse(raw?.toString() ?? '');
      if (parsed != null) cariesFdiSet.add(parsed);
    }
    final otherFindings = List<dynamic>.from(_analysis?['other_findings'] ?? []);

    return Container(
      key: const Key('landscape_layers_panel'),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(
          left: BorderSide(color: Color(0xFF334155), width: 1.5),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Cabecera del Panel Lateral O-163
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFF334155), width: 1)),
            ),
            child: Row(
              children: [
                const Icon(Icons.layers_rounded, color: Color(0xFF38BDF8), size: 18),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Capas del Visor (O-163)',
                    style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  key: const Key('landscape_layers_close_btn'),
                  icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                  tooltip: 'Cerrar panel de capas',
                  onPressed: () => setState(() => _isLandscapeLayersOpen = false),
                ),
              ],
            ),
          ),
          // Lista de Capas con Switches y Sliders
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              children: [
                SwitchListTile(
                  key: const Key('landscape_layer_caries_fdi'),
                  dense: true,
                  title: Text(
                    'FDI con sospecha (${cariesFdiSet.length} pieza${cariesFdiSet.length == 1 ? '' : 's'})',
                    style: const TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('Piezas asociadas a caries (ej: FDI 22)', style: TextStyle(fontSize: 10, color: Colors.white70)),
                  value: _showCariesAssociatedFdi,
                  activeThumbColor: const Color(0xFF38BDF8),
                  onChanged: (v) => setState(() => _showCariesAssociatedFdi = v),
                ),
                SwitchListTile(
                  key: const Key('landscape_layer_teeth'),
                  dense: true,
                  title: Text(
                    'Dientes FDI (${teeth.isNotEmpty ? teeth.length : 32} piezas)',
                    style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('YOLO11-Tooth: Nomenclatura completa', style: TextStyle(fontSize: 10, color: Colors.white70)),
                  value: _showTeeth,
                  activeThumbColor: const Color(0xFF38BDF8),
                  onChanged: (v) => setState(() => _showTeeth = v),
                ),
                SwitchListTile(
                  key: const Key('landscape_layer_caries'),
                  dense: true,
                  title: const Text(
                    'Lesiones de Caries',
                    style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text('YOLO11-Caries: Cajas ámbar', style: TextStyle(fontSize: 10, color: Colors.white70)),
                  value: _showCaries,
                  activeThumbColor: const Color(0xFFF59E0B),
                  onChanged: (v) => setState(() => _showCaries = v),
                ),
                SwitchListTile(
                  key: const Key('landscape_layer_masks'),
                  dense: true,
                  title: const Text('Mapa U-Net (O-142)', style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Attention U-Net: Polígonos magenta', style: TextStyle(fontSize: 10, color: Colors.white70)),
                  value: _showHeatmapMasks,
                  activeThumbColor: const Color(0xFFEC4899),
                  onChanged: (v) => setState(() => _showHeatmapMasks = v),
                ),
                _buildOtrosHallazgosLayerSection(
                  otherFindings: otherFindings,
                  keyPrefix: 'landscape',
                  isDarkPanel: true,
                  onStateChanged: () => setState(() {}),
                ),
                SwitchListTile(
                  key: const Key('landscape_layer_severity'),
                  dense: true,
                  title: const Text('Severidad IA (EfficientNet-B0)', style: TextStyle(fontSize: 12, color: Colors.white, fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    _buildSeverityAiLayerSubtitle(),
                    style: const TextStyle(fontSize: 10, color: Color(0xFFFBBF24)),
                  ),
                  value: _showSeverityAi,
                  activeThumbColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _showSeverityAi = v),
                ),
                const Divider(color: Color(0xFF334155)),
                SwitchListTile(
                  key: const Key('landscape_layer_hide_all'),
                  dense: true,
                  title: const Text('Ocultar todas las anotaciones (O-144)', style: TextStyle(fontSize: 12, color: Colors.white)),
                  subtitle: const Text('Visualizar exclusivamente la placa pura', style: TextStyle(fontSize: 10, color: Colors.white70)),
                  value: _hideAllAnnotations,
                  activeThumbColor: const Color(0xFF0284C7),
                  onChanged: (v) => setState(() => _hideAllAnnotations = v),
                ),
                SwitchListTile(
                  key: const Key('landscape_layer_pure_heatmap'),
                  dense: true,
                  title: const Text('Mapa U-Net puro (O-161)', style: TextStyle(fontSize: 12, color: Colors.white)),
                  subtitle: const Text('Muestra polígonos sin cajas ni textos', style: TextStyle(fontSize: 10, color: Colors.white70)),
                  value: _pureHeatmapMode,
                  activeThumbColor: const Color(0xFFEC4899),
                  onChanged: (v) {
                    setState(() {
                      _pureHeatmapMode = v;
                      if (v) {
                        _showHeatmapMasks = true;
                        _showTeeth = false;
                        _showCaries = false;
                      }
                    });
                  },
                ),
                const Divider(color: Color(0xFF334155)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Filtro Confianza (O-140)', style: TextStyle(fontSize: 11, color: Colors.white70)),
                          Text('${(_confidenceThreshold * 100).toInt()}%', style: const TextStyle(fontSize: 11, color: Color(0xFF38BDF8), fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Slider(
                        value: _confidenceThreshold.clamp(0.15, 0.95),
                        min: 0.15,
                        max: 0.95,
                        divisions: 16,
                        onChanged: (val) => setState(() => _confidenceThreshold = val),
                      ),
                    ],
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

  Widget _buildRadiographImage() {
    final rawUrl = _effectiveImageUrl;
    if (rawUrl.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.broken_image_outlined, color: Colors.amber, size: 48),
              const SizedBox(height: 12),
              const Text(
                'No se pudo cargar la radiografía original de este estudio. Verifica la disponibilidad del archivo.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007A8C)),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                onPressed: _loadAnalysis,
              ),
            ],
          ),
        ),
      );
    }

    if (rawUrl.startsWith('assets/')) {
      return Image.asset(rawUrl, fit: BoxFit.contain);
    }

    final fullUrl = ApiConfig.fullMediaUrl(rawUrl);

    return Image.network(
      fullUrl,
      headers: buildMediaAuthHeaders(fullUrl),
      fit: BoxFit.contain,
      loadingBuilder: (ctx, child, progress) {
        if (progress == null) return child;
        return Center(
          child: CircularProgressIndicator(
            color: const Color(0xFF007A8C),
            value: progress.expectedTotalBytes != null
                ? progress.cumulativeBytesLoaded / progress.expectedTotalBytes!
                : null,
          ),
        );
      },
      errorBuilder: (ctx, error, stack) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.broken_image_outlined, color: Colors.amber, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'No se pudo cargar la radiografía original de este estudio. Verifica la disponibilidad del archivo.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007A8C)),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                  onPressed: _loadAnalysis,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Pintor Vectorial de Overlays Clínicos con Zoom Semántico (Semantic Zoom / Level of Detail)
/// Implementa comportamiento progresivo tipo Google Maps:
/// - Nivel 1 (< 1.35x): Vista general despejada, contornos a 2.0 px, sin saturar con etiquetas.
/// - Nivel 2 (1.35x - 2.2x): Grosor fino a 1.5 px, etiquetas compactas FDI («11», «12», «36») con anti-colisión.
/// - Nivel 3 (2.2x - 3.5x): Grosor sutil a 1.0 px, etiquetas «Pieza 36» y hallazgos («Posible caries (32,9 %)").
/// - Nivel 4 (>= 3.5x): Inspección focal ultra-fina (0.85 px), tarjetas anatómicas completas en español.
enum PillAlignment {
  above,
  below,
  center,
  toLeft,
  toRight,
}

class _LabelPlacementCandidate {
  final double anchorCanvasX;
  final double anchorCanvasY;
  final PillAlignment alignment;
  final bool needsConnector;
  final String toothEdge;

  const _LabelPlacementCandidate({
    required this.anchorCanvasX,
    required this.anchorCanvasY,
    required this.alignment,
    this.needsConnector = false,
    this.toothEdge = 'top',
  });
}

class _LabelStyleCandidate {
  final String title;
  final String? subtitle;
  final double fontSize;
  final double? subtitleFontSize;
  final double paddingH;
  final double paddingV;

  const _LabelStyleCandidate({
    required this.title,
    this.subtitle,
    required this.fontSize,
    this.subtitleFontSize,
    required this.paddingH,
    required this.paddingV,
  });
}

/// Pintor ligero de sombra interior superior (inset shadow / efecto hundido)
class InnerTopShadowPainter extends CustomPainter {
  final Color shadowColor;
  final double radius;
  final double shadowHeight;

  const InnerTopShadowPainter({
    required this.shadowColor,
    this.radius = 12.0,
    this.shadowHeight = 12.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final clipRRect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.save();
    canvas.clipRRect(clipRRect);

    final rect = Rect.fromLTWH(0, 0, size.width, shadowHeight);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          shadowColor,
          shadowColor.withValues(alpha: 0.0),
        ],
      ).createShader(rect);

    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant InnerTopShadowPainter oldDelegate) =>
      oldDelegate.shadowColor != shadowColor ||
      oldDelegate.radius != radius ||
      oldDelegate.shadowHeight != shadowHeight;
}

class PanoramicOverlayPainter extends CustomPainter {
  final List<dynamic> teeth;
  final List<dynamic> caries;
  final List<dynamic> cariesForMasks;
  final bool showMasks;
  final bool pureHeatmapMode;
  final List<dynamic> otherFindings;
  final List<dynamic> manualLesions;
  final String? selectedFindingId;
  final int? selectedToothFdi;
  final double imageWidth;
  final double imageHeight;
  final TransformationController transformationController;

  PanoramicOverlayPainter({
    required this.teeth,
    required this.caries,
    this.cariesForMasks = const [],
    required this.showMasks,
    this.pureHeatmapMode = false,
    required this.otherFindings,
    this.manualLesions = const [],
    this.selectedFindingId,
    this.selectedToothFdi,
    this.imageWidth = 0.0,
    this.imageHeight = 0.0,
    required this.transformationController,
  }) : super(repaint: transformationController);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Calcular escala y offset para ajuste fiel sin distorsión anatómica (BoxFit.contain)
    double dispW = w;
    double dispH = h;
    double offsetX = 0.0;
    double offsetY = 0.0;

    if (imageWidth > 0 && imageHeight > 0) {
      final double scale = (w / imageWidth < h / imageHeight) ? (w / imageWidth) : (h / imageHeight);
      dispW = imageWidth * scale;
      dispH = imageHeight * scale;
      offsetX = (w - dispW) / 2.0;
      offsetY = (h - dispH) / 2.0;
    }

    double toX(double normX) => offsetX + (normX * dispW);
    double toY(double normY) => offsetY + (normY * dispH);

    // 2. Extraer matriz actual y factor de zoom dinámico
    final matrix = transformationController.value;
    final double zoom = matrix.getMaxScaleOnAxis().clamp(0.5, 10.0);

    // 3. Grosor visual continuo en píxeles de pantalla (invarianza de grosor al zoom)
    // Nivel 1 (~1.0x): 2.0 px
    // Nivel 2 (~1.5x): 1.5 px
    // Nivel 3 (~2.5x): 1.0 px
    // Nivel 4 (>= 3.5x): ~0.85 px
    double targetStrokePx;
    if (zoom <= 1.0) {
      targetStrokePx = 2.0;
    } else if (zoom <= 1.5) {
      final t = (zoom - 1.0) / 0.5;
      targetStrokePx = 2.0 - 0.5 * t;
    } else if (zoom <= 2.5) {
      final t = (zoom - 1.5) / 1.0;
      targetStrokePx = 1.5 - 0.5 * t;
    } else {
      final t = ((zoom - 2.5) / 1.5).clamp(0.0, 1.0);
      targetStrokePx = 1.0 - 0.15 * t;
    }

    final strokeTeeth = targetStrokePx / zoom;
    final strokeCaries = (targetStrokePx * 1.35) / zoom;
    final strokeFindings = (targetStrokePx * 1.2) / zoom;

    // 4. Frustum Culling: Determinar el rectángulo visible en coordenadas del canvas
    final tx = matrix.storage[12];
    final ty = matrix.storage[13];
    const marginPx = 40.0;
    final visibleMinX = (-tx - marginPx) / zoom;
    final visibleMinY = (-ty - marginPx) / zoom;
    final visibleMaxX = (-tx + w + marginPx) / zoom;
    final visibleMaxY = (-ty + h + marginPx) / zoom;
    final visibleCanvasRect = Rect.fromLTRB(visibleMinX, visibleMinY, visibleMaxX, visibleMaxY);

    // 5. Dibujar Contornos y Cajas FDI (Celeste #38BDF8)
    final toothPaint = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeTeeth;
    final toothPolyFill = Paint()
      ..color = const Color(0xFF38BDF8).withValues(alpha: 0.10)
      ..style = PaintingStyle.fill;

    final List<Map<String, dynamic>> visibleTeeth = [];
    for (var t in teeth) {
      final polyPts = (t['polygon_normalized'] ?? t['polygon_pixel']) as List<dynamic>?;
      final polyIsPixel = t['polygon_normalized'] == null && t['polygon_pixel'] != null;
      if (polyPts != null && polyPts.length >= 3) {
        final toothPath = Path();
        for (int i = 0; i < polyPts.length; i++) {
          final pt = polyPts[i];
          if (pt is List && pt.length >= 2) {
            final rx = (pt[0] as num).toDouble();
            final ry = (pt[1] as num).toDouble();
            final px = (polyIsPixel && imageWidth > 0) ? toX(rx / imageWidth) : toX(rx);
            final py = (polyIsPixel && imageHeight > 0) ? toY(ry / imageHeight) : toY(ry);
            if (i == 0) {
              toothPath.moveTo(px, py);
            } else {
              toothPath.lineTo(px, py);
            }
          }
        }
        toothPath.close();
        canvas.drawPath(toothPath, toothPolyFill);
        canvas.drawPath(toothPath, toothPaint);
      }

      final norm = t['box_normalized'];
      if (norm != null) {
        final x1 = toX((norm['x1_norm'] as num).toDouble());
        final y1 = toY((norm['y1_norm'] as num).toDouble());
        final x2 = toX((norm['x2_norm'] as num).toDouble());
        final y2 = toY((norm['y2_norm'] as num).toDouble());
        final rect = Rect.fromLTRB(x1, y1, x2, y2);
        canvas.drawRect(rect, toothPaint);

        if (rect.overlaps(visibleCanvasRect)) {
          visibleTeeth.add({'data': t, 'rect': rect});
        }
      }
    }

    // 6. Dibujar Máscaras de Segmentación Attention U-Net (Magenta #EC4899)
    if (showMasks) {
      final maskFill = Paint()
        ..color = const Color(0xFFEC4899).withValues(alpha: 0.30)
        ..style = PaintingStyle.fill;
      final maskBorder = Paint()
        ..color = const Color(0xFFEC4899)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / zoom;

      final masksList = cariesForMasks.isNotEmpty ? cariesForMasks : caries;
      for (var c in masksList) {
        final seg = c['segmentation_mask'];
        if (seg != null) {
          final vr = seg['visual_restricted'];
          List<dynamic>? polyList;
          bool isPixel = false;
          if (vr is Map) {
            if (vr['restriction_applied'] == true) {
              polyList = (vr['restricted_polygons_normalized'] ?? vr['restricted_polygons_pixel']) as List<dynamic>?;
              isPixel = vr['restricted_polygons_normalized'] == null && vr['restricted_polygons_pixel'] != null;
            } else {
              // V6: Si la restricción no aplicó (FDI no confirmado o sin polígono), nunca filtrar píxeles fuera del diente
              polyList = const [];
            }
          } else {
            if (pureHeatmapMode) {
              final assocSt = c['association_status']?.toString() ?? '';
              final hasConfFdi = c['associated_fdi'] != null &&
                  assocSt != 'AMBIGUOUS_INTERPROXIMAL' &&
                  assocSt != 'ORPHAN_UNASSOCIATED';
              if (!hasConfFdi) continue;
            }
            polyList = (seg['polygons_normalized'] ?? seg['polygons_pixel']) as List<dynamic>?;
            isPixel = seg['polygons_normalized'] == null && seg['polygons_pixel'] != null;
          }
          if (polyList != null) {
            for (var poly in polyList) {
              if (poly is List && poly.isNotEmpty) {
                final path = Path();
                for (int i = 0; i < poly.length; i++) {
                  final pt = poly[i];
                  double px = 0.0, py = 0.0;
                  if (pt is Map) {
                    px = toX((pt['x_norm'] as num).toDouble());
                    py = toY((pt['y_norm'] as num).toDouble());
                  } else if (pt is List && pt.length >= 2) {
                    final rawX = (pt[0] as num).toDouble();
                    final rawY = (pt[1] as num).toDouble();
                    if (isPixel && imageWidth > 0 && imageHeight > 0) {
                      px = toX(rawX / imageWidth);
                      py = toY(rawY / imageHeight);
                    } else {
                      px = toX(rawX);
                      py = toY(rawY);
                    }
                  }
                  if (i == 0) {
                    path.moveTo(px, py);
                  } else {
                    path.lineTo(px, py);
                  }
                }
                path.close();
                canvas.drawPath(path, maskFill);
                canvas.drawPath(path, maskBorder);
              }
            }
          }
        }
      }
    }

    // 7. Dibujar Cajas de Caries Primaria (Ámbar #F59E0B / Rojo #EF4444)
    final List<Map<String, dynamic>> visibleCaries = [];
    for (var c in caries) {
      final cid = c['caries_id']?.toString();
      final isSelected = cid == selectedFindingId;
      final cariesPaint = Paint()
        ..color = isSelected ? const Color(0xFFEF4444) : const Color(0xFFF59E0B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? (strokeCaries * 1.5) : strokeCaries;

      Map<String, dynamic>? norm = c['box_normalized'];
      if (norm == null && c['box'] != null && imageWidth > 0 && imageHeight > 0) {
        final b = c['box'] as List<dynamic>;
        norm = {
          'x1_norm': (b[0] as num).toDouble() / imageWidth,
          'y1_norm': (b[1] as num).toDouble() / imageHeight,
          'x2_norm': (b[2] as num).toDouble() / imageWidth,
          'y2_norm': (b[3] as num).toDouble() / imageHeight,
        };
      }
      if (norm != null) {
        final rect = Rect.fromLTRB(
          toX((norm['x1_norm'] as num).toDouble()),
          toY((norm['y1_norm'] as num).toDouble()),
          toX((norm['x2_norm'] as num).toDouble()),
          toY((norm['y2_norm'] as num).toDouble()),
        );
        canvas.drawRect(rect, cariesPaint);

        if (rect.overlaps(visibleCanvasRect)) {
          visibleCaries.add({'data': c, 'rect': rect, 'isSelected': isSelected});
        }
      }
    }

    // 8. Dibujar Otros Hallazgos YOLO11-Findings (Violeta #8B5CF6: polígono + caja)
    final List<Map<String, dynamic>> visibleOtherFindings = [];
    final findingPaint = Paint()
      ..color = const Color(0xFF8B5CF6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeFindings;
    final findingPolyFill = Paint()
      ..color = const Color(0xFF8B5CF6).withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;

    for (var f in otherFindings) {
      final fPolyPts = (f['polygon_normalized'] ?? f['polygon_pixel']) as List<dynamic>?;
      final fPolyIsPixel = f['polygon_normalized'] == null && f['polygon_pixel'] != null;
      if (fPolyPts != null && fPolyPts.length >= 3) {
        final fPath = Path();
        for (int i = 0; i < fPolyPts.length; i++) {
          final pt = fPolyPts[i];
          if (pt is List && pt.length >= 2) {
            final rx = (pt[0] as num).toDouble();
            final ry = (pt[1] as num).toDouble();
            final px = (fPolyIsPixel && imageWidth > 0) ? toX(rx / imageWidth) : toX(rx);
            final py = (fPolyIsPixel && imageHeight > 0) ? toY(ry / imageHeight) : toY(ry);
            if (i == 0) {
              fPath.moveTo(px, py);
            } else {
              fPath.lineTo(px, py);
            }
          }
        }
        fPath.close();
        canvas.drawPath(fPath, findingPolyFill);
        canvas.drawPath(fPath, findingPaint);
      }

      final norm = f['box_normalized'];
      if (norm != null) {
        final rect = Rect.fromLTRB(
          toX((norm['x1_norm'] as num).toDouble()),
          toY((norm['y1_norm'] as num).toDouble()),
          toX((norm['x2_norm'] as num).toDouble()),
          toY((norm['y2_norm'] as num).toDouble()),
        );
        canvas.drawRect(rect, findingPaint);

        if (rect.overlaps(visibleCanvasRect)) {
          visibleOtherFindings.add({'data': f, 'rect': rect});
        }
      }
    }

    // 9. Dibujar Lesiones Manuales del Odontólogo (Verde Esmeralda #10B981)
    final manualPaint = Paint()
      ..color = const Color(0xFF10B981)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 / zoom;

    for (var _ in manualLesions) {
      canvas.drawCircle(Offset(toX(0.70), toY(0.58)), 16 / zoom, manualPaint);
    }

    // 10. ZOOM SEMÁNTICO Y ETIQUETAS INTELIGENTES TIPO GOOGLE MAPS
    // Nivel 1 (< 1.25x): Bounding boxes sin etiquetas para apreciar la radiografía completa
    final double labelOpacity = ((zoom - 1.15) / 0.15).clamp(0.0, 1.0);
    if (labelOpacity <= 0.01) {
      return;
    }

    final bool isLevel2 = zoom >= 1.25 && zoom < 2.2;
    final bool isLevel3 = zoom >= 2.2 && zoom < 3.5;

    // Registro de áreas ocupadas en pantalla para prevenir colisiones
    final List<Rect> placedScreenRects = [];

    // Registrar cajas de caries en pantalla para que las etiquetas dentales jamás las tapen
    for (var item in visibleCaries) {
      final rect = item['rect'] as Rect;
      final screenBox = Rect.fromLTRB(
        rect.left * zoom + tx,
        rect.top * zoom + ty,
        rect.right * zoom + tx,
        rect.bottom * zoom + ty,
      );
      placedScreenRects.add(screenBox);
    }

    // Prioridad 1: Sospechas de caries clínica (alta prioridad con despeje vertical)
    for (var item in visibleCaries) {
      final c = item['data'];
      final rect = item['rect'] as Rect;
      final isSelected = item['isSelected'] as bool;
      final conf = _parseConfidence(c['confidence']);
      final int? assocFdi = int.tryParse(c['associated_fdi']?.toString() ?? '');
      final bool isUpper = assocFdi != null
          ? DentalSpanishNomenclature.isUpperArch(assocFdi)
          : (rect.center.dy < h * 0.50);

      // Cota vertical extrema considerando la máscara U-Net
      double lesionAnchorY = isUpper ? rect.top : rect.bottom;
      final seg = c['segmentation_mask'];
      if (seg != null) {
        final polyList = (seg['polygons_normalized'] ?? seg['polygons_pixel']) as List<dynamic>?;
        final isPixel = seg['polygons_normalized'] == null && seg['polygons_pixel'] != null;
        if (polyList != null) {
          for (var poly in polyList) {
            if (poly is List) {
              for (var pt in poly) {
                double py = 0.0;
                if (pt is Map) {
                  py = toY((pt['y_norm'] as num).toDouble());
                } else if (pt is List && pt.length >= 2) {
                  final rawY = (pt[1] as num).toDouble();
                  py = (isPixel && imageHeight > 0) ? toY(rawY / imageHeight) : toY(rawY);
                }
                if (isUpper && py < lesionAnchorY) {
                  lesionAnchorY = py;
                } else if (!isUpper && py > lesionAnchorY) {
                  lesionAnchorY = py;
                }
              }
            }
          }
        }
      }

      final double clearance = 8.0 / zoom;
      final double finalAnchorY = isUpper ? (lesionAnchorY - clearance) : (lesionAnchorY + clearance);

      String titleText;
      String? subtitleText;

      if (isLevel2) {
        titleText = 'Caries';
      } else if (isLevel3) {
        titleText = 'Posible caries (${DentalSpanishNomenclature.formatConfidence(conf)})';
      } else {
        titleText = 'Posible lesión cariosa';
        final fdiLabel = assocFdi != null ? 'Pieza $assocFdi' : 'Pieza por confirmar';
        subtitleText = '$fdiLabel · ${DentalSpanishNomenclature.formatConfidenceFull(conf)} · Revisión requerida';
      }

      _drawSmartLabel(
        canvas: canvas,
        zoom: zoom,
        tx: tx,
        ty: ty,
        anchorCanvasX: rect.center.dx,
        anchorCanvasY: finalAnchorY,
        isUpper: isUpper,
        titleText: titleText,
        subtitleText: subtitleText,
        titleColor: const Color(0xFFFDE68A),
        subtitleColor: Colors.white,
        backgroundColor: const Color(0xF278350F),
        borderColor: isSelected ? const Color(0xFFFBBF24) : const Color(0xFFF59E0B),
        labelOpacity: labelOpacity,
        placedScreenRects: placedScreenRects,
        isHighPriority: true,
      );
    }

    // Prioridad 2: Otros hallazgos detectados (35 clases YOLO11-Findings V29)
    for (var item in visibleOtherFindings) {
      final f = item['data'];
      final rect = item['rect'] as Rect;
      final rawType = f['finding_type']?.toString() ?? f['label']?.toString() ?? 'Hallazgo';
      final spanType = (f['display_name_es']?.toString().isNotEmpty == true)
          ? f['display_name_es'].toString()
          : DentalSpanishNomenclature.translateFinding(rawType);
      final conf = (f['confidence'] as num?)?.toDouble();
      final optFdi = f['associated_fdi']?.toString();

      String titleText;
      String? subtitleText;
      if (isLevel2) {
        titleText = 'Hallazgo';
      } else if (isLevel3) {
        titleText = conf != null ? '$spanType (${DentalSpanishNomenclature.formatConfidence(conf)})' : spanType;
      } else {
        titleText = spanType;
        final confTxt = conf != null ? DentalSpanishNomenclature.formatConfidenceFull(conf) : '';
        subtitleText = (optFdi != null && optFdi.isNotEmpty)
            ? '$confTxt · Pieza $optFdi'.trim()
            : (confTxt.isNotEmpty ? confTxt : null);
      }

      _drawSmartLabel(
        canvas: canvas,
        zoom: zoom,
        tx: tx,
        ty: ty,
        anchorCanvasX: rect.center.dx,
        anchorCanvasY: rect.top,
        isUpper: true,
        titleText: titleText,
        subtitleText: subtitleText,
        titleColor: const Color(0xFFDDD6FE),
        subtitleColor: Colors.white,
        backgroundColor: const Color(0xF24C1D95),
        borderColor: const Color(0xFF8B5CF6),
        labelOpacity: labelOpacity,
        placedScreenRects: placedScreenRects,
        isHighPriority: true,
      );
    }

    // Determinar diente seleccionado o asociado
    int? effectiveSelectedFdi = selectedToothFdi;
    if (effectiveSelectedFdi == null && selectedFindingId != null) {
      for (var c in caries) {
        if (c['caries_id']?.toString() == selectedFindingId) {
          effectiveSelectedFdi = int.tryParse(c['associated_fdi']?.toString() ?? '');
          break;
        }
      }
    }

    // Identificar piezas con hallazgos para prioridad clínica
    final Set<int> teethWithFindings = {};
    for (var c in caries) {
      final afdi = int.tryParse(c['associated_fdi']?.toString() ?? '');
      if (afdi != null) teethWithFindings.add(afdi);
    }
    for (var f in otherFindings) {
      final afdi = int.tryParse(f['associated_fdi']?.toString() ?? f['tooth_fdi']?.toString() ?? '');
      if (afdi != null) teethWithFindings.add(afdi);
    }

    // Ordenamiento determinista de dientes visibles:
    // 1. Diente seleccionado
    // 2. Dientes con hallazgos
    // 3. Orden numérico FDI estable (11..48)
    visibleTeeth.sort((a, b) {
      final fdiA = int.tryParse((a['data']['fdi'] ?? a['data']['tooth_fdi'] ?? a['data']['label'] ?? '0').toString()) ?? 0;
      final fdiB = int.tryParse((b['data']['fdi'] ?? b['data']['tooth_fdi'] ?? b['data']['label'] ?? '0').toString()) ?? 0;

      final isSelA = fdiA == effectiveSelectedFdi;
      final isSelB = fdiB == effectiveSelectedFdi;
      if (isSelA && !isSelB) return -1;
      if (!isSelA && isSelB) return 1;

      final hasFindA = teethWithFindings.contains(fdiA);
      final hasFindB = teethWithFindings.contains(fdiB);
      if (hasFindA && !hasFindB) return -1;
      if (!hasFindA && hasFindB) return 1;

      return fdiA.compareTo(fdiB);
    });

    // Prioridad 3: Piezas dentales FDI con motor anticolisión inteligente y líneas conectoras
    for (var item in visibleTeeth) {
      final t = item['data'];
      final rect = item['rect'] as Rect;
      final rawFdi = t['fdi'] ?? t['tooth_fdi'] ?? t['label'];
      final fdi = int.tryParse(rawFdi?.toString() ?? '');
      if (fdi == null) continue;
      final isUpper = DentalSpanishNomenclature.isUpperArch(fdi);
      final isSelectedTooth = (effectiveSelectedFdi != null && fdi == effectiveSelectedFdi);

      _drawToothSmartLabel(
        canvas: canvas,
        viewportW: size.width,
        viewportH: size.height,
        zoom: zoom,
        tx: tx,
        ty: ty,
        toothRect: rect,
        fdi: fdi,
        isUpper: isUpper,
        isSelected: isSelectedTooth,
        labelOpacity: labelOpacity,
        placedScreenRects: placedScreenRects,
      );
    }
  }

  void _drawToothSmartLabel({
    required Canvas canvas,
    required double viewportW,
    required double viewportH,
    required double zoom,
    required double tx,
    required double ty,
    required Rect toothRect,
    required int fdi,
    required bool isUpper,
    required bool isSelected,
    required double labelOpacity,
    required List<Rect> placedScreenRects,
  }) {
    final cx = toothRect.center.dx;
    final ch = toothRect.height;
    final bool isQ1or4 = (fdi >= 11 && fdi <= 18) || (fdi >= 41 && fdi <= 48);
    final bool isOdd = (fdi % 2 != 0);

    // 1. Definir candidatos de ubicación espacial alrededor del bounding box
    final List<_LabelPlacementCandidate> candidates = [];

    if (isUpper) {
      final tier0 = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.top - (2.5 / zoom),
        alignment: PillAlignment.above,
        needsConnector: false,
        toothEdge: 'top',
      );
      final tier1 = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.top - (20.0 / zoom),
        alignment: PillAlignment.above,
        needsConnector: true,
        toothEdge: 'top',
      );
      final tier2 = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.top - (38.0 / zoom),
        alignment: PillAlignment.above,
        needsConnector: true,
        toothEdge: 'top',
      );
      final latOut = _LabelPlacementCandidate(
        anchorCanvasX: isQ1or4 ? toothRect.left - (3.0 / zoom) : toothRect.right + (3.0 / zoom),
        anchorCanvasY: toothRect.top + (ch * 0.25),
        alignment: isQ1or4 ? PillAlignment.toLeft : PillAlignment.toRight,
        needsConnector: false,
        toothEdge: isQ1or4 ? 'left' : 'right',
      );
      final latIn = _LabelPlacementCandidate(
        anchorCanvasX: isQ1or4 ? toothRect.right + (3.0 / zoom) : toothRect.left - (3.0 / zoom),
        anchorCanvasY: toothRect.top + (ch * 0.25),
        alignment: isQ1or4 ? PillAlignment.toRight : PillAlignment.toLeft,
        needsConnector: false,
        toothEdge: isQ1or4 ? 'right' : 'left',
      );
      final inside = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.top + (ch * 0.22),
        alignment: PillAlignment.center,
        needsConnector: false,
        toothEdge: 'top',
      );
      final occlusal = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.bottom + (4.0 / zoom),
        alignment: PillAlignment.below,
        needsConnector: false,
        toothEdge: 'bottom',
      );

      if (isOdd) {
        candidates.addAll([tier0, tier1, tier2, latOut, latIn, inside, occlusal]);
      } else {
        candidates.addAll([tier1, tier0, tier2, latOut, latIn, inside, occlusal]);
      }
    } else {
      final tier0 = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.bottom + (2.5 / zoom),
        alignment: PillAlignment.below,
        needsConnector: false,
        toothEdge: 'bottom',
      );
      final tier1 = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.bottom + (20.0 / zoom),
        alignment: PillAlignment.below,
        needsConnector: true,
        toothEdge: 'bottom',
      );
      final tier2 = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.bottom + (38.0 / zoom),
        alignment: PillAlignment.below,
        needsConnector: true,
        toothEdge: 'bottom',
      );
      final latOut = _LabelPlacementCandidate(
        anchorCanvasX: isQ1or4 ? toothRect.left - (3.0 / zoom) : toothRect.right + (3.0 / zoom),
        anchorCanvasY: toothRect.bottom - (ch * 0.25),
        alignment: isQ1or4 ? PillAlignment.toLeft : PillAlignment.toRight,
        needsConnector: false,
        toothEdge: isQ1or4 ? 'left' : 'right',
      );
      final latIn = _LabelPlacementCandidate(
        anchorCanvasX: isQ1or4 ? toothRect.right + (3.0 / zoom) : toothRect.left - (3.0 / zoom),
        anchorCanvasY: toothRect.bottom - (ch * 0.25),
        alignment: isQ1or4 ? PillAlignment.toRight : PillAlignment.toLeft,
        needsConnector: false,
        toothEdge: isQ1or4 ? 'right' : 'left',
      );
      final inside = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.bottom - (ch * 0.22),
        alignment: PillAlignment.center,
        needsConnector: false,
        toothEdge: 'bottom',
      );
      final occlusal = _LabelPlacementCandidate(
        anchorCanvasX: cx,
        anchorCanvasY: toothRect.top - (4.0 / zoom),
        alignment: PillAlignment.above,
        needsConnector: false,
        toothEdge: 'top',
      );

      if (isOdd) {
        candidates.addAll([tier0, tier1, tier2, latOut, latIn, inside, occlusal]);
      } else {
        candidates.addAll([tier1, tier0, tier2, latOut, latIn, inside, occlusal]);
      }
    }

    // 2. Definir estilos tipográficos según zoom y selección
    final List<_LabelStyleCandidate> styles = [];
    final String compactName = DentalSpanishNomenclature.getCompactToothName(fdi);

    if (isSelected) {
      styles.add(_LabelStyleCandidate(
        title: 'Pieza $fdi',
        subtitle: compactName,
        fontSize: 10.5,
        subtitleFontSize: 8.5,
        paddingH: 7.0,
        paddingV: 3.5,
      ));
      styles.add(_LabelStyleCandidate(
        title: 'Pieza $fdi',
        subtitle: null,
        fontSize: 10.0,
        paddingH: 6.0,
        paddingV: 2.5,
      ));
      styles.add(_LabelStyleCandidate(
        title: '$fdi',
        subtitle: null,
        fontSize: 9.5,
        paddingH: 4.5,
        paddingV: 2.0,
      ));
    } else if (zoom >= 3.2) {
      styles.add(_LabelStyleCandidate(
        title: 'Pieza $fdi',
        subtitle: compactName,
        fontSize: 10.5,
        subtitleFontSize: 8.5,
        paddingH: 7.0,
        paddingV: 3.5,
      ));
      styles.add(_LabelStyleCandidate(
        title: 'Pieza $fdi',
        subtitle: null,
        fontSize: 10.0,
        paddingH: 6.0,
        paddingV: 2.5,
      ));
      styles.add(_LabelStyleCandidate(
        title: '$fdi',
        subtitle: null,
        fontSize: 9.5,
        paddingH: 4.5,
        paddingV: 2.0,
      ));
    } else if (zoom >= 2.0) {
      styles.add(_LabelStyleCandidate(
        title: 'Pieza $fdi',
        subtitle: null,
        fontSize: 10.0,
        paddingH: 6.0,
        paddingV: 2.5,
      ));
      styles.add(_LabelStyleCandidate(
        title: '$fdi',
        subtitle: null,
        fontSize: 9.5,
        paddingH: 4.5,
        paddingV: 2.0,
      ));
    } else {
      styles.add(_LabelStyleCandidate(
        title: '$fdi',
        subtitle: null,
        fontSize: 9.5,
        paddingH: 4.5,
        paddingV: 2.0,
      ));
      styles.add(_LabelStyleCandidate(
        title: '$fdi',
        subtitle: null,
        fontSize: 8.5,
        paddingH: 3.0,
        paddingV: 1.5,
      ));
    }

    final Color titleColor = isSelected ? const Color(0xFFFDE68A) : Colors.white;
    final Color subtitleColor = isSelected ? const Color(0xFFFEF9C3) : const Color(0xFFBAE6FD);
    final Color backgroundColor = isSelected ? const Color(0xF21E293B) : const Color(0xF20F172A);
    final Color borderColor = isSelected ? const Color(0xFFFEF08A) : const Color(0xFF38BDF8);

    // 3. Probar combinaciones de estilo y posición libre de colisiones
    for (final style in styles) {
      final List<TextSpan> spans = [
        TextSpan(
          text: style.title,
          style: TextStyle(
            color: titleColor.withValues(alpha: titleColor.a * labelOpacity),
            fontSize: style.fontSize,
            fontWeight: FontWeight.bold,
            fontFamily: 'Roboto',
          ),
        ),
      ];

      if (style.subtitle != null && style.subtitle!.isNotEmpty) {
        spans.add(
          TextSpan(
            text: '\n${style.subtitle}',
            style: TextStyle(
              color: subtitleColor.withValues(alpha: subtitleColor.a * labelOpacity * 0.9),
              fontSize: style.subtitleFontSize ?? 8.5,
              fontWeight: FontWeight.w400,
              fontFamily: 'Roboto',
            ),
          ),
        );
      }

      final tp = TextPainter(
        text: TextSpan(children: spans),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 2,
      );
      tp.layout();

      final double pillW = tp.width + (style.paddingH * 2);
      final double pillH = tp.height + (style.paddingV * 2);

      for (final cand in candidates) {
        final double screenAnchorX = cand.anchorCanvasX * zoom + tx;
        final double screenAnchorY = cand.anchorCanvasY * zoom + ty;

        double screenLeft;
        double screenTop;
        double localLeft;
        double localTop;

        switch (cand.alignment) {
          case PillAlignment.above:
            screenLeft = screenAnchorX - (pillW / 2);
            screenTop = screenAnchorY - pillH;
            localLeft = -pillW / 2;
            localTop = -pillH;
            break;
          case PillAlignment.below:
            screenLeft = screenAnchorX - (pillW / 2);
            screenTop = screenAnchorY;
            localLeft = -pillW / 2;
            localTop = 0.0;
            break;
          case PillAlignment.center:
            screenLeft = screenAnchorX - (pillW / 2);
            screenTop = screenAnchorY - (pillH / 2);
            localLeft = -pillW / 2;
            localTop = -pillH / 2;
            break;
          case PillAlignment.toLeft:
            screenLeft = screenAnchorX - pillW;
            screenTop = screenAnchorY - (pillH / 2);
            localLeft = -pillW;
            localTop = -pillH / 2;
            break;
          case PillAlignment.toRight:
            screenLeft = screenAnchorX;
            screenTop = screenAnchorY - (pillH / 2);
            localLeft = 0.0;
            localTop = -pillH / 2;
            break;
        }

        final candidateScreenRect = Rect.fromLTWH(screenLeft, screenTop, pillW, pillH);

        // Clamping respecto al viewport de pantalla
        const double margin = 4.0;
        double shiftX = 0.0;
        if (candidateScreenRect.left < margin) {
          shiftX = margin - candidateScreenRect.left;
        } else if (candidateScreenRect.right > viewportW - margin) {
          shiftX = (viewportW - margin) - candidateScreenRect.right;
        }

        double shiftY = 0.0;
        if (candidateScreenRect.top < margin) {
          shiftY = margin - candidateScreenRect.top;
        } else if (candidateScreenRect.bottom > viewportH - margin) {
          shiftY = (viewportH - margin) - candidateScreenRect.bottom;
        }

        if (shiftX.abs() > pillW * 0.75 || shiftY.abs() > pillH * 0.75) {
          continue;
        }

        final Rect clampedScreenRect = candidateScreenRect.shift(Offset(shiftX, shiftY));

        bool collides = false;
        for (final placed in placedScreenRects) {
          if (placed.overlaps(clampedScreenRect.inflate(1.5))) {
            collides = true;
            break;
          }
        }

        if (!collides) {
          placedScreenRects.add(clampedScreenRect);

          final double finalCanvasX = cand.anchorCanvasX + (shiftX / zoom);
          final double finalCanvasY = cand.anchorCanvasY + (shiftY / zoom);

          if (cand.needsConnector) {
            final double pillCanvasLeft = finalCanvasX + (localLeft / zoom);
            final double pillCanvasTop = finalCanvasY + (localTop / zoom);
            final Rect pillCanvasRect = Rect.fromLTWH(pillCanvasLeft, pillCanvasTop, pillW / zoom, pillH / zoom);

            Offset toothPt;
            Offset pillPt;
            if (cand.toothEdge == 'top') {
              toothPt = Offset(pillCanvasRect.center.dx.clamp(toothRect.left + (2.0 / zoom), toothRect.right - (2.0 / zoom)), toothRect.top);
              pillPt = Offset(pillCanvasRect.center.dx, pillCanvasRect.bottom);
            } else if (cand.toothEdge == 'bottom') {
              toothPt = Offset(pillCanvasRect.center.dx.clamp(toothRect.left + (2.0 / zoom), toothRect.right - (2.0 / zoom)), toothRect.bottom);
              pillPt = Offset(pillCanvasRect.center.dx, pillCanvasRect.top);
            } else if (cand.toothEdge == 'left') {
              toothPt = Offset(toothRect.left, pillCanvasRect.center.dy.clamp(toothRect.top + (2.0 / zoom), toothRect.bottom - (2.0 / zoom)));
              pillPt = Offset(pillCanvasRect.right, pillCanvasRect.center.dy);
            } else {
              toothPt = Offset(toothRect.right, pillCanvasRect.center.dy.clamp(toothRect.top + (2.0 / zoom), toothRect.bottom - (2.0 / zoom)));
              pillPt = Offset(pillCanvasRect.left, pillCanvasRect.center.dy);
            }

            if ((toothPt - pillPt).distance > (5.0 / zoom)) {
              _drawConnectorLine(
                canvas: canvas,
                zoom: zoom,
                toothPt: toothPt,
                pillPt: pillPt,
                labelOpacity: labelOpacity,
                lineColor: borderColor.withValues(alpha: 0.50 * labelOpacity),
              );
            }
          }

          _paintPillAt(
            canvas: canvas,
            zoom: zoom,
            anchorCanvasX: finalCanvasX,
            anchorCanvasY: finalCanvasY,
            alignment: cand.alignment,
            pillW: pillW,
            pillH: pillH,
            paddingH: style.paddingH,
            paddingV: style.paddingV,
            radius: 4.0,
            backgroundColor: backgroundColor,
            borderColor: borderColor,
            labelOpacity: labelOpacity,
            tp: tp,
            hasGlow: isSelected,
          );

          return;
        }
      }
    }

    // Fallback asegurado: colocar número FDI compacto en Tier 1 con conector
    final fallbackStyle = styles.last;
    final fallbackCand = candidates.length > 1 ? candidates[1] : candidates[0];

    final tp = TextPainter(
      text: TextSpan(
        text: fallbackStyle.title,
        style: TextStyle(
          color: titleColor.withValues(alpha: titleColor.a * labelOpacity),
          fontSize: fallbackStyle.fontSize,
          fontWeight: FontWeight.bold,
          fontFamily: 'Roboto',
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    );
    tp.layout();

    final double pillW = tp.width + (fallbackStyle.paddingH * 2);
    final double pillH = tp.height + (fallbackStyle.paddingV * 2);

    final double screenAnchorX = fallbackCand.anchorCanvasX * zoom + tx;
    final double screenAnchorY = fallbackCand.anchorCanvasY * zoom + ty;
    final double screenLeft = screenAnchorX - (pillW / 2);
    final double screenTop = fallbackCand.alignment == PillAlignment.above ? (screenAnchorY - pillH) : screenAnchorY;
    final Rect screenRect = Rect.fromLTWH(screenLeft, screenTop, pillW, pillH);

    placedScreenRects.add(screenRect);

    if (fallbackCand.needsConnector) {
      final double pillCanvasTop = fallbackCand.alignment == PillAlignment.above ? fallbackCand.anchorCanvasY - (pillH / zoom) : fallbackCand.anchorCanvasY;
      final Rect pillCanvasRect = Rect.fromLTWH(fallbackCand.anchorCanvasX - (pillW / (2 * zoom)), pillCanvasTop, pillW / zoom, pillH / zoom);

      final toothPt = fallbackCand.toothEdge == 'top'
          ? Offset(pillCanvasRect.center.dx.clamp(toothRect.left + (2.0 / zoom), toothRect.right - (2.0 / zoom)), toothRect.top)
          : Offset(pillCanvasRect.center.dx.clamp(toothRect.left + (2.0 / zoom), toothRect.right - (2.0 / zoom)), toothRect.bottom);
      final pillPt = fallbackCand.toothEdge == 'top'
          ? Offset(pillCanvasRect.center.dx, pillCanvasRect.bottom)
          : Offset(pillCanvasRect.center.dx, pillCanvasRect.top);

      _drawConnectorLine(
        canvas: canvas,
        zoom: zoom,
        toothPt: toothPt,
        pillPt: pillPt,
        labelOpacity: labelOpacity,
        lineColor: borderColor.withValues(alpha: 0.50 * labelOpacity),
      );
    }

    _paintPillAt(
      canvas: canvas,
      zoom: zoom,
      anchorCanvasX: fallbackCand.anchorCanvasX,
      anchorCanvasY: fallbackCand.anchorCanvasY,
      alignment: fallbackCand.alignment,
      pillW: pillW,
      pillH: pillH,
      paddingH: fallbackStyle.paddingH,
      paddingV: fallbackStyle.paddingV,
      radius: 4.0,
      backgroundColor: backgroundColor,
      borderColor: borderColor,
      labelOpacity: labelOpacity,
      tp: tp,
      hasGlow: isSelected,
    );
  }

  void _drawConnectorLine({
    required Canvas canvas,
    required double zoom,
    required Offset toothPt,
    required Offset pillPt,
    required double labelOpacity,
    required Color lineColor,
  }) {
    final linePaint = Paint()
      ..color = lineColor
      ..strokeWidth = (1.0 / zoom).clamp(0.6, 1.4)
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = lineColor.withValues(alpha: (lineColor.a * 1.3).clamp(0.0, 1.0))
      ..style = PaintingStyle.fill;

    canvas.drawLine(toothPt, pillPt, linePaint);
    canvas.drawCircle(toothPt, (1.8 / zoom).clamp(1.0, 2.2), dotPaint);
  }

  void _drawSmartLabel({
    required Canvas canvas,
    required double zoom,
    required double tx,
    required double ty,
    required double anchorCanvasX,
    required double anchorCanvasY,
    required bool isUpper,
    required String titleText,
    String? subtitleText,
    required Color titleColor,
    required Color subtitleColor,
    required Color backgroundColor,
    required Color borderColor,
    required double labelOpacity,
    required List<Rect> placedScreenRects,
    required bool isHighPriority,
  }) {
    final List<TextSpan> spans = [
      TextSpan(
        text: titleText,
        style: TextStyle(
          color: titleColor.withValues(alpha: titleColor.a * labelOpacity),
          fontSize: (subtitleText != null) ? 10.0 : 10.5,
          fontWeight: FontWeight.bold,
          fontFamily: 'Roboto',
        ),
      ),
    ];

    if (subtitleText != null && subtitleText.isNotEmpty) {
      spans.add(
        TextSpan(
          text: '\n$subtitleText',
          style: TextStyle(
            color: subtitleColor.withValues(alpha: subtitleColor.a * labelOpacity * 0.9),
            fontSize: 8.5,
            fontWeight: FontWeight.w400,
            fontFamily: 'Roboto',
          ),
        ),
      );
    }

    final tp = TextPainter(
      text: TextSpan(children: spans),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
    );
    tp.layout();

    final double paddingH = (subtitleText != null) ? 7.0 : 5.5;
    final double paddingV = (subtitleText != null) ? 3.5 : 2.0;
    final double pillW = tp.width + (paddingH * 2);
    final double pillH = tp.height + (paddingV * 2);
    const double radius = 4.0;

    final double screenAnchorX = anchorCanvasX * zoom + tx;
    final double screenAnchorY = anchorCanvasY * zoom + ty;

    final double screenTop = isUpper ? (screenAnchorY - pillH) : screenAnchorY;
    final Rect screenRect = Rect.fromLTWH(screenAnchorX - (pillW / 2), screenTop, pillW, pillH);

    bool collides = false;
    for (final placed in placedScreenRects) {
      if (placed.overlaps(screenRect.inflate(2.0))) {
        collides = true;
        break;
      }
    }

    if (collides && isHighPriority) {
      final double altScreenTop = isUpper ? screenAnchorY : (screenAnchorY - pillH);
      final Rect altScreenRect = Rect.fromLTWH(screenAnchorX - (pillW / 2), altScreenTop, pillW, pillH);
      bool altCollides = false;
      for (final placed in placedScreenRects) {
        if (placed.overlaps(altScreenRect.inflate(2.0))) {
          altCollides = true;
          break;
        }
      }
      if (!altCollides) {
        placedScreenRects.add(altScreenRect);
        _paintPillAt(
          canvas: canvas,
          zoom: zoom,
          anchorCanvasX: anchorCanvasX,
          anchorCanvasY: anchorCanvasY,
          alignment: isUpper ? PillAlignment.below : PillAlignment.above,
          pillW: pillW,
          pillH: pillH,
          paddingH: paddingH,
          paddingV: paddingV,
          radius: radius,
          backgroundColor: backgroundColor,
          borderColor: borderColor,
          labelOpacity: labelOpacity,
          tp: tp,
        );
        return;
      }
    }

    placedScreenRects.add(screenRect);
    _paintPillAt(
      canvas: canvas,
      zoom: zoom,
      anchorCanvasX: anchorCanvasX,
      anchorCanvasY: anchorCanvasY,
      alignment: isUpper ? PillAlignment.above : PillAlignment.below,
      pillW: pillW,
      pillH: pillH,
      paddingH: paddingH,
      paddingV: paddingV,
      radius: radius,
      backgroundColor: backgroundColor,
      borderColor: borderColor,
      labelOpacity: labelOpacity,
      tp: tp,
    );
  }

  void _paintPillAt({
    required Canvas canvas,
    required double zoom,
    required double anchorCanvasX,
    required double anchorCanvasY,
    required PillAlignment alignment,
    required double pillW,
    required double pillH,
    required double paddingH,
    required double paddingV,
    required double radius,
    required Color backgroundColor,
    required Color borderColor,
    required double labelOpacity,
    required TextPainter tp,
    bool hasGlow = false,
  }) {
    canvas.save();
    canvas.translate(anchorCanvasX, anchorCanvasY);
    canvas.scale(1.0 / zoom, 1.0 / zoom);

    final double localLeft;
    final double localTop;
    switch (alignment) {
      case PillAlignment.above:
        localLeft = -pillW / 2;
        localTop = -pillH;
        break;
      case PillAlignment.below:
        localLeft = -pillW / 2;
        localTop = 0.0;
        break;
      case PillAlignment.center:
        localLeft = -pillW / 2;
        localTop = -pillH / 2;
        break;
      case PillAlignment.toLeft:
        localLeft = -pillW;
        localTop = -pillH / 2;
        break;
      case PillAlignment.toRight:
        localLeft = 0.0;
        localTop = -pillH / 2;
        break;
    }

    final localPillRect = Rect.fromLTWH(localLeft, localTop, pillW, pillH);

    if (hasGlow) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(localPillRect.inflate(1.8), Radius.circular(radius + 1)),
        Paint()
          ..color = const Color(0xFFFEF08A).withValues(alpha: 0.60 * labelOpacity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
      );
    }

    // Sombra suave de contraste sobre la placa radiográfica
    canvas.drawRRect(
      RRect.fromRectAndRadius(localPillRect.shift(const Offset(0, 1.2)), Radius.circular(radius)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45 * labelOpacity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
    );

    // Fondo de la píldora
    canvas.drawRRect(
      RRect.fromRectAndRadius(localPillRect, Radius.circular(radius)),
      Paint()
        ..color = backgroundColor.withValues(alpha: backgroundColor.a * labelOpacity)
        ..style = PaintingStyle.fill,
    );

    // Borde delimitador nítido
    canvas.drawRRect(
      RRect.fromRectAndRadius(localPillRect, Radius.circular(radius)),
      Paint()
        ..color = borderColor.withValues(alpha: borderColor.a * labelOpacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = hasGlow ? 1.5 : 1.0,
    );

    // Texto renderizado
    tp.paint(canvas, Offset(localPillRect.left + paddingH, localPillRect.top + paddingV));

    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant PanoramicOverlayPainter oldDelegate) => true;
}

/// Fondo Anatómico Radiográfico en Escala de Grises
class RadiographPlatePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final bonePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;

    // Arcada mandibular inferior
    final jawPath = Path();
    jawPath.moveTo(w * 0.15, h * 0.35);
    jawPath.cubicTo(w * 0.25, h * 0.85, w * 0.75, h * 0.85, w * 0.85, h * 0.35);
    canvas.drawPath(jawPath, bonePaint);

    // Arcada maxilar superior
    final maxillaPath = Path();
    maxillaPath.moveTo(w * 0.20, h * 0.45);
    maxillaPath.cubicTo(w * 0.35, h * 0.25, w * 0.65, h * 0.25, w * 0.80, h * 0.45);
    canvas.drawPath(maxillaPath, bonePaint);

    final toothPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.25)
      ..style = PaintingStyle.fill;

    // Arcada superior (16 piezas)
    for (int i = 0; i < 16; i++) {
      final t = i / 15.0;
      final x = w * (0.22 + t * 0.56);
      final y = h * (0.42 - 0.12 * (1.0 - (2 * (t - 0.5)).abs()));
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y), width: w * 0.024, height: h * 0.10),
        const Radius.circular(3),
      );
      canvas.drawRRect(rect, toothPaint);
    }

    // Arcada inferior (16 piezas)
    for (int i = 0; i < 16; i++) {
      final t = i / 15.0;
      final x = w * (0.20 + t * 0.60);
      final y = h * (0.55 + 0.15 * (1.0 - (2 * (t - 0.5)).abs()));
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, y), width: w * 0.026, height: h * 0.12),
        const Radius.circular(3),
      );
      canvas.drawRRect(rect, toothPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}


// =============================================================================
// WIDGET FLOTANTE: SELECCIÓN DE TRATAMIENTO DEL CATÁLOGO REAL (O-006 / O-010)
// =============================================================================
class _SelectTreatmentSheet extends StatefulWidget {
  final String cariesId;
  final int toothFdi;
  final String findingTitle;
  final TreatmentRepository treatmentRepository;
  final Function(Map<String, dynamic> procedure) onProcedureSelected;

  const _SelectTreatmentSheet({
    required this.cariesId,
    required this.toothFdi,
    required this.findingTitle,
    required this.treatmentRepository,
    required this.onProcedureSelected,
  });

  @override
  State<_SelectTreatmentSheet> createState() => _SelectTreatmentSheetState();
}

class _SelectTreatmentSheetState extends State<_SelectTreatmentSheet> {
  late final TextEditingController _searchCtrl;
  List<Map<String, dynamic>> _allProcedures = [];
  List<Map<String, dynamic>> _filteredProcedures = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
    _loadProcedures();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _normalize(String s) {
    var text = s.toLowerCase().trim();
    text = text.replaceAll(RegExp(r'[áàäâ]'), 'a');
    text = text.replaceAll(RegExp(r'[éèëê]'), 'e');
    text = text.replaceAll(RegExp(r'[íìïî]'), 'i');
    text = text.replaceAll(RegExp(r'[óòöô]'), 'o');
    text = text.replaceAll(RegExp(r'[úùüû]'), 'u');
    return text;
  }

  Future<void> _loadProcedures() async {
    setState(() => _isLoading = true);
    try {
      final list = await widget.treatmentRepository.getProcedures(activeOnly: true);
      if (mounted) {
        setState(() {
          _allProcedures = list;
          _applyFilter(_searchCtrl.text);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyFilter(String query) {
    final q = _normalize(query);
    if (q.isEmpty) {
      _filteredProcedures = List.from(_allProcedures);
    } else {
      _filteredProcedures = _allProcedures.where((p) {
        final name = _normalize(p['name']?.toString() ?? '');
        final cat = _normalize(p['category']?.toString() ?? '');
        return name.contains(q) || cat.contains(q);
      }).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.82,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Seleccionar tratamiento',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Pieza ${widget.toothFdi} · ${widget.findingTitle}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context, null),
                ),
              ],
            ),
          ),

          // Campo: Buscar en catálogo
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            child: TextField(
              key: const Key('o006_search_catalog_input'),
              controller: _searchCtrl,
              onChanged: (val) => setState(() => _applyFilter(val)),
              decoration: InputDecoration(
                hintText: 'Buscar en catálogo...',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _applyFilter(''));
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                filled: true,
                fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // Acción: + Agregar procedimiento (O-080)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Catálogo oficial (${_filteredProcedures.length})',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton.icon(
                  key: const Key('o006_add_procedure_btn'),
                  icon: const Icon(Icons.add_circle_outline, size: 16),
                  label: const Text('+ Agregar'),
                  onPressed: () async {
                    final newProc = await showModalBottomSheet<Map<String, dynamic>>(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (ctx) => O080ProcedureModal(
                        initialProcedure: {
                          'name': _searchCtrl.text.trim(),
                          'price': 100.0,
                          'estimated_duration_minutes': 45,
                          'category': 'GENERAL',
                        },
                        onSave: (data) async {
                          final created = await widget.treatmentRepository.createProcedure(
                            name: data['name']?.toString() ?? 'Nuevo Procedimiento',
                            category: data['category'] ?? 'GENERAL',
                            price: (data['price'] as num).toDouble(),
                            duration: (data['estimated_duration_minutes'] as num?)?.toInt() ?? 45,
                            durationValue: data['duration_value'] as int?,
                            durationUnit: (data['duration_unit'] as String?) ?? 'minutos',
                            description: data['description'] as String?,
                          );
                          if (ctx.mounted) {
                            Navigator.pop(ctx, created);
                          }
                        },
                      ),
                    );
                    if (newProc != null) {
                      await _loadProcedures();
                      widget.onProcedureSelected(newProc);
                    }
                  },
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Lista de procedimientos
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredProcedures.isEmpty
                    ? Center(
                        child: Text(
                          'No se encontraron procedimientos en el catálogo.',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: _filteredProcedures.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (ctx, i) {
                          final proc = _filteredProcedures[i];
                          final id = proc['id']?.toString() ?? 'p$i';
                          final name = proc['name']?.toString() ?? 'Procedimiento';
                          final price = (proc['price'] as num?)?.toDouble() ?? 0.0;
                          final durVal = proc['duration_value'] ?? 45;
                          final durUnit = proc['duration_unit']?.toString() ?? 'minutos';

                          return InkWell(
                            key: Key('select_proc_$id'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => widget.onProcedureSelected(proc),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.schedule,
                                              size: 12,
                                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              'Duración: $durVal $durUnit',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        'S/ ${price.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF0284C7),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE0F2FE),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text(
                                          'Seleccionar',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0284C7),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
