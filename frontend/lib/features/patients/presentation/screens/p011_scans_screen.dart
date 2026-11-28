import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';
import 'package:frontend/features/patients/data/patient_3d_repository.dart';
import 'package:frontend/features/patients/data/patient_3d_model.dart';
import 'package:frontend/features/patients/presentation/screens/p018_intraoral_detail_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p019_patient_radiograph_screen.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';

enum P011ScanFilter { todos, enClinica, enCasa }

enum P017SortOrder { newestFirst, oldestFirst }

enum P017TypeFilter { all, intraoral, radiographs, models3d }

enum P017DateFilter { all, last30Days, last6Months }

enum P017StatusFilter { all, reviewed, pending, draft }

enum ScanItemType { intraoral, radiograph, model3d }

enum ScanItemOrigin { enCasa, enClinica, derivado3d }

class PatientScanItem {
  final String id;
  final ScanItemType type;
  final ScanItemOrigin origin;
  final String title;
  final String shortId;
  final DateTime date;
  final String summary;
  final String statusLabel;
  final Color statusBg;
  final Color statusColor;
  final IntraoralEvaluationModel? rawEvaluation;
  final Map<String, dynamic>? rawRadiograph;

  PatientScanItem({
    required this.id,
    required this.type,
    required this.origin,
    required this.title,
    required this.shortId,
    required this.date,
    required this.summary,
    required this.statusLabel,
    required this.statusBg,
    required this.statusColor,
    this.rawEvaluation,
    this.rawRadiograph,
  });
}

/// P-011 · Mis Escaneos (Figma Node 1984:1336 / 1984:24617)
/// Historial central consolidado del paciente: Evaluaciones Intraorales (En Casa),
/// Radiografías Panorámicas (En Clínica) y Modelo 3D Evolutivo (Visualización derivada conjunta).
/// Filtros P-011 (Todos, En Clínica, En Casa) y P-017 (Modal de filtros avanzados).
class P011ScansScreen extends ConsumerStatefulWidget {
  final String? patientId;
  final PatientDashboardState dashboardState;
  final VoidCallback? onBack;
  final VoidCallback? onNavigateTo3D;
  final IntraoralRepository? intraoralRepository;
  final Patient3DRepository? patient3dRepository;
  final RadiographRepository? radiographRepository;

  const P011ScansScreen({
    super.key,
    this.patientId,
    required this.dashboardState,
    this.onBack,
    this.onNavigateTo3D,
    this.intraoralRepository,
    this.patient3dRepository,
    this.radiographRepository,
  });

  @override
  ConsumerState<P011ScansScreen> createState() => _P011ScansScreenState();
}

class _P011ScansScreenState extends ConsumerState<P011ScansScreen> {
  P011ScanFilter _currentFilter = P011ScanFilter.todos;

  // Filtros P-017
  P017SortOrder _sortOrder = P017SortOrder.newestFirst;
  P017TypeFilter _typeFilter = P017TypeFilter.all;
  P017DateFilter _dateFilter = P017DateFilter.all;

  String? _patientId;
  String? _patientName;
  late final Patient3DRepository _patient3dRepo;
  Map<String, dynamic>? _model3dData;

  @override
  void initState() {
    super.initState();
    _patient3dRepo = widget.patient3dRepository ?? Patient3DRepository();
    _patientId = widget.patientId;
    if (_patientId != null && _patientId!.isNotEmpty) {
      _load3DModel();
    } else {
      _loadPatientId();
    }
  }

  Future<void> _loadPatientId() async {
    try {
      final details = await TokenStorage().getPatientDetailsLocal();
      if (mounted) {
        final pid = details['id'] ?? details['patient_id'];
        final pName = details['first_name'] != null
            ? '${details['first_name']} ${details['last_name'] ?? ''}'.trim()
            : details['name']?.toString();
        setState(() {
          _patientId = pid;
          _patientName = pName;
        });
        if (pid != null && pid.toString().isNotEmpty) {
          _load3DModel();
        }
      }
    } catch (_) {}
  }

  Future<void> _load3DModel() async {
    final pid = _patientId;
    if (pid == null || pid.isEmpty) return;
    try {
      final res = await _patient3dRepo.fetchEvolutionary3DModel(patientId: pid);
      if (mounted) {
        setState(() {
          _model3dData = res;
        });
      }
    } catch (_) {}
  }

  Future<void> _refreshData() async {
    final pid = _patientId;
    if (pid != null && pid.isNotEmpty) {
      await ref.read(patientDashboardControllerProvider.notifier).loadDashboardData(pid);
    }
    await _load3DModel();
  }

  void _handleNewScan() async {
    await context.push('/patient/evaluation/capture-frontal', extra: {'origin': 'scans'});
    if (mounted) {
      _refreshData();
    }
  }

  List<PatientScanItem> _buildRawScanItems() {
    final List<PatientScanItem> items = [];
    final Set<String> seenIds = {};

    // 1. Evaluaciones Intraorales (Origen: En Casa siempre, hayan sido enviadas o no)
    for (final eval in widget.dashboardState.intraoralEvaluations) {
      if (seenIds.contains(eval.evaluationId)) continue;
      seenIds.add(eval.evaluationId);

      final isReviewed = eval.reviewStatus == 'REVIEWED';
      final isPending = eval.reviewStatus == 'PENDING_REVIEW';

      String statusText;
      Color statusBg;
      Color statusCol;
      if (isReviewed) {
        statusText = 'Revisada por odontólogo';
        statusBg = const Color(0xFFDCFCE7);
        statusCol = const Color(0xFF16A34A);
      } else if (isPending) {
        statusText = 'Enviada a clínica';
        statusBg = const Color(0xFFFEF3C7);
        statusCol = const Color(0xFFD97706);
      } else {
        statusText = 'Guardada (Privada)';
        statusBg = const Color(0xFFE0F2FE);
        statusCol = const Color(0xFF0284C7);
      }

      int totalFindings = 0;
      for (final v in eval.views.values) {
        totalFindings += v.findings.length;
      }

      final extData = eval.summary['caries_extension'];
      final bool hasExt = extData is Map && extData['is_calculable'] == true && extData['percentage'] != null;
      String summaryText;
      if (totalFindings > 0) {
        summaryText = hasExt
            ? '$totalFindings hallazgo(s) detectados • ${(extData['percentage'] as num).toDouble().toStringAsFixed(0)}% extensión'
            : '$totalFindings hallazgo(s) preliminares';
      } else {
        summaryText = 'Sin hallazgos patológicos detectados';
      }

      final rawDate = DateTime.tryParse(eval.createdAt) ?? DateTime.now();

      items.add(
        PatientScanItem(
          id: eval.evaluationId,
          type: ScanItemType.intraoral,
          origin: ScanItemOrigin.enCasa,
          title: 'Evaluación Preliminar (Intraoral)',
          shortId: 'EVAL-${eval.evaluationId.length >= 8 ? eval.evaluationId.substring(0, 8).toUpperCase() : eval.evaluationId.toUpperCase()}',
          date: rawDate,
          summary: summaryText,
          statusLabel: statusText,
          statusBg: statusBg,
          statusColor: statusCol,
          rawEvaluation: eval,
        ),
      );
    }

    // 2. Radiografías Panorámicas (Origen: En Clínica)
    for (final rad in widget.dashboardState.radiographs) {
      final radId = rad['id']?.toString() ?? 'rad-0';
      if (seenIds.contains(radId)) continue;
      seenIds.add(radId);

      final notes = rad['notes']?.toString() ?? 'Estudio radiográfico maxilofacial';
      final createdAtStr = rad['created_at']?.toString() ?? '';
      final radDate = DateTime.tryParse(createdAtStr) ?? DateTime.now();

      items.add(
        PatientScanItem(
          id: radId,
          type: ScanItemType.radiograph,
          origin: ScanItemOrigin.enClinica,
          title: 'Radiografía Panorámica',
          shortId: 'RAD-${radId.length >= 8 ? radId.substring(0, 8).toUpperCase() : radId.toUpperCase()}',
          date: radDate,
          summary: notes.isNotEmpty ? notes : 'Estudio radiográfico de diagnóstico clínico',
          statusLabel: 'Registrada en clínica',
          statusBg: const Color(0xFFF1F5F9),
          statusColor: const Color(0xFF475569),
          rawRadiograph: rad,
        ),
      );
    }

    // 3. Modelo 3D Evolutivo (Visualización Derivada Conjunta Multi-Plan)
    PatientScanItem? model3dItem;

    if (_patientId != null && _patientId!.isNotEmpty) {
      if (_model3dData != null && _model3dData!['unlocked'] == true) {
        final rawPlans = _model3dData!['plans'];
        final List<PatientUnlockedPlanModel> plans = [];
        if (rawPlans is List) {
          for (final p in rawPlans) {
            if (p is PatientUnlockedPlanModel) {
              plans.add(p);
            } else if (p is Map) {
              plans.add(PatientUnlockedPlanModel.fromJson(Map<String, dynamic>.from(p)));
            }
          }
        }

        if (plans.isNotEmpty) {
          final firstPlan = plans.first;
          final cleanId = firstPlan.planId.replaceAll('-', '');
          final short = cleanId.length >= 8 ? cleanId.substring(0, 8).toUpperCase() : cleanId.toUpperCase();
          final modelShortId = 'MOD-3D-$short';
          final modelDate = firstPlan.createdAt ?? DateTime.now();
          final plansCount = plans.length;
          final summaryText = plansCount == 1
              ? '1 plan clínico habilitado'
              : '$plansCount planes clínicos habilitados';

          model3dItem = PatientScanItem(
            id: 'model-3d-${firstPlan.id}',
            type: ScanItemType.model3d,
            origin: ScanItemOrigin.derivado3d,
            title: 'Modelo 3D Evolutivo',
            shortId: modelShortId,
            date: modelDate,
            summary: summaryText,
            statusLabel: 'Modelo disponible',
            statusBg: const Color(0xFFDCFCE7),
            statusColor: const Color(0xFF16A34A),
          );
        }
      } else if (widget.dashboardState.budgets.isNotEmpty) {
        // Respaldo de resiliencia con presupuestos aprobados o pagados
        final eligibleBudgets = widget.dashboardState.budgets.where((b) {
          final st = (b['status']?.toString() ?? '').toUpperCase();
          return st == 'PAID' || st == 'APPROVED' || st == 'ACCEPTED';
        }).toList();

        if (eligibleBudgets.isNotEmpty) {
          final firstB = eligibleBudgets.first;
          final rawPlanId = (firstB['plan_id'] ?? firstB['id'] ?? 'TX3D').toString().replaceAll('-', '');
          final short = rawPlanId.length >= 8 ? rawPlanId.substring(0, 8).toUpperCase() : rawPlanId.toUpperCase();
          final modelShortId = 'MOD-3D-$short';
          final rawDate = DateTime.tryParse(firstB['created_at']?.toString() ?? '') ?? DateTime.now();

          final uniqueSeries = eligibleBudgets.map((b) => (b['plan_id'] ?? b['id']).toString()).toSet();
          final count = uniqueSeries.length;
          final summaryText = count == 1 ? '1 plan clínico habilitado' : '$count planes clínicos habilitados';

          model3dItem = PatientScanItem(
            id: 'model-3d-${firstB['id']}',
            type: ScanItemType.model3d,
            origin: ScanItemOrigin.derivado3d,
            title: 'Modelo 3D Evolutivo',
            shortId: modelShortId,
            date: rawDate,
            summary: summaryText,
            statusLabel: 'Modelo disponible',
            statusBg: const Color(0xFFDCFCE7),
            statusColor: const Color(0xFF16A34A),
          );
        }
      }
    }

    if (model3dItem != null && !seenIds.contains(model3dItem.id)) {
      seenIds.add(model3dItem.id);
      items.add(model3dItem);
    }

    return items;
  }

  int _calculateMatchingCount({
    required List<PatientScanItem> allItems,
    required P011ScanFilter quickFilter,
    required P017TypeFilter typeFilter,
    required P017DateFilter dateFilter,
  }) {
    List<PatientScanItem> filtered = List.of(allItems);

    // Quick filter: En Clínica includes radiograph and model3d; En Casa includes intraoral
    if (quickFilter == P011ScanFilter.enClinica) {
      filtered = filtered.where((item) =>
        item.type == ScanItemType.radiograph || item.type == ScanItemType.model3d
      ).toList();
    } else if (quickFilter == P011ScanFilter.enCasa) {
      filtered = filtered.where((item) => item.type == ScanItemType.intraoral).toList();
    }

    // Type filter
    if (typeFilter == P017TypeFilter.intraoral) {
      filtered = filtered.where((item) => item.type == ScanItemType.intraoral).toList();
    } else if (typeFilter == P017TypeFilter.radiographs) {
      filtered = filtered.where((item) => item.type == ScanItemType.radiograph).toList();
    } else if (typeFilter == P017TypeFilter.models3d) {
      filtered = filtered.where((item) => item.type == ScanItemType.model3d).toList();
    }

    // Date filter
    final now = DateTime.now();
    if (dateFilter == P017DateFilter.last30Days) {
      final cutoff = now.subtract(const Duration(days: 30));
      filtered = filtered.where((item) => item.date.isAfter(cutoff)).toList();
    } else if (dateFilter == P017DateFilter.last6Months) {
      final cutoff = DateTime(now.year, now.month - 6, now.day);
      filtered = filtered.where((item) => item.date.isAfter(cutoff)).toList();
    }

    return filtered.length;
  }

  List<PatientScanItem> _buildUnifiedItems() {
    final rawItems = _buildRawScanItems();
    List<PatientScanItem> filtered = List.of(rawItems);

    // 1. Filtrado Horizontal P-011:
    // "Todos" -> 3 categorías (Intraoral, Radiografía, Modelo 3D)
    // "En Clínica" -> Radiografía Panorámica y Modelo 3D Evolutivo
    // "En Casa" -> Exclusivamente Evaluación Preliminar (Intraoral)
    if (_currentFilter == P011ScanFilter.enClinica) {
      filtered = filtered.where((item) =>
        item.type == ScanItemType.radiograph || item.type == ScanItemType.model3d
      ).toList();
    } else if (_currentFilter == P011ScanFilter.enCasa) {
      filtered = filtered.where((item) => item.type == ScanItemType.intraoral).toList();
    }

    // 2. Filtros Avanzados P-017: Tipo de Escaneo
    if (_typeFilter == P017TypeFilter.intraoral) {
      filtered = filtered.where((item) => item.type == ScanItemType.intraoral).toList();
    } else if (_typeFilter == P017TypeFilter.radiographs) {
      filtered = filtered.where((item) => item.type == ScanItemType.radiograph).toList();
    } else if (_typeFilter == P017TypeFilter.models3d) {
      filtered = filtered.where((item) => item.type == ScanItemType.model3d).toList();
    }

    // 3. Filtros Avanzados P-017: Fecha
    final now = DateTime.now();
    if (_dateFilter == P017DateFilter.last30Days) {
      final cutoff = now.subtract(const Duration(days: 30));
      filtered = filtered.where((item) => item.date.isAfter(cutoff)).toList();
    } else if (_dateFilter == P017DateFilter.last6Months) {
      final cutoff = DateTime(now.year, now.month - 6, now.day);
      filtered = filtered.where((item) => item.date.isAfter(cutoff)).toList();
    }

    // 4. Ordenación P-017: Ordenar por Fecha
    if (_sortOrder == P017SortOrder.newestFirst) {
      filtered.sort((a, b) => b.date.compareTo(a.date));
    } else {
      filtered.sort((a, b) => a.date.compareTo(b.date));
    }

    return filtered;
  }

  void _showP017FilterModal() {
    final rawItems = _buildRawScanItems();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      barrierColor: Colors.black54,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        P017TypeFilter tempType = _typeFilter;
        P017DateFilter tempDate = _dateFilter;
        P017SortOrder tempSort = _sortOrder;

        return StatefulBuilder(
          builder: (context, setModalState) {
            final matchCount = _calculateMatchingCount(
              allItems: rawItems,
              quickFilter: _currentFilter,
              typeFilter: tempType,
              dateFilter: tempDate,
            );

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Tirador de arrastre superior
                  Center(
                    child: Container(
                      key: const Key('p017_modal_drag_handle'),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Encabezado: «Filtros» y botón «Restablecer»
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Filtros',
                        key: Key('p017_modal_title'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      TextButton(
                        key: const Key('p017_reset_filters_btn'),
                        onPressed: () {
                          setModalState(() {
                            tempType = P017TypeFilter.all;
                            tempDate = P017DateFilter.all;
                            tempSort = P017SortOrder.newestFirst;
                          });
                        },
                        child: const Text(
                          'Restablecer',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),

                  // SECCIÓN 1: TIPO DE ESCANEO
                  const Text(
                    'TIPO DE ESCANEO',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF64748B),
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildModalChip(
                        key: const Key('p017_chip_type_todos'),
                        label: 'Todos',
                        selected: tempType == P017TypeFilter.all,
                        onSelected: () => setModalState(() => tempType = P017TypeFilter.all),
                      ),
                      _buildModalChip(
                        key: const Key('p017_chip_type_intraoral'),
                        label: 'Intraoral',
                        selected: tempType == P017TypeFilter.intraoral,
                        onSelected: () => setModalState(() => tempType = P017TypeFilter.intraoral),
                      ),
                      _buildModalChip(
                        key: const Key('p017_chip_type_panoramica'),
                        label: 'Panorámica',
                        selected: tempType == P017TypeFilter.radiographs,
                        onSelected: () => setModalState(() => tempType = P017TypeFilter.radiographs),
                      ),
                      _buildModalChip(
                        key: const Key('p017_chip_type_model3d'),
                        label: 'Modelo 3D Evolutivo',
                        selected: tempType == P017TypeFilter.models3d,
                        onSelected: () => setModalState(() => tempType = P017TypeFilter.models3d),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // SECCIÓN 2: FECHA
                  const Text(
                    'FECHA',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF64748B),
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildModalChip(
                        key: const Key('p017_chip_date_todos'),
                        label: 'Todos',
                        selected: tempDate == P017DateFilter.all,
                        onSelected: () => setModalState(() => tempDate = P017DateFilter.all),
                      ),
                      _buildModalChip(
                        key: const Key('p017_chip_date_last30days'),
                        label: 'Últimos 30 días',
                        selected: tempDate == P017DateFilter.last30Days,
                        onSelected: () => setModalState(() => tempDate = P017DateFilter.last30Days),
                      ),
                      _buildModalChip(
                        key: const Key('p017_chip_date_last6months'),
                        label: 'Últimos 6 meses',
                        selected: tempDate == P017DateFilter.last6Months,
                        onSelected: () => setModalState(() => tempDate = P017DateFilter.last6Months),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // SECCIÓN 3: ORDENAR POR FECHA
                  const Text(
                    'ORDENAR POR FECHA',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF64748B),
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildModalChip(
                        key: const Key('p017_chip_sort_newest'),
                        label: 'Más recientes primero',
                        selected: tempSort == P017SortOrder.newestFirst,
                        onSelected: () => setModalState(() => tempSort = P017SortOrder.newestFirst),
                      ),
                      _buildModalChip(
                        key: const Key('p017_chip_sort_oldest'),
                        label: 'Más antiguos primero',
                        selected: tempSort == P017SortOrder.oldestFirst,
                        onSelected: () => setModalState(() => tempSort = P017SortOrder.oldestFirst),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // BOTÓN INFERIOR DINÁMICO
                  ElevatedButton(
                    key: const Key('p017_apply_filters_btn'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      setState(() {
                        _typeFilter = tempType;
                        _dateFilter = tempDate;
                        _sortOrder = tempSort;
                      });
                      Navigator.pop(ctx);
                    },
                    child: Text(
                      'Mostrar $matchCount ${matchCount == 1 ? "resultado" : "resultados"}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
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

  Widget _buildModalChip({
    Key? key,
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    return InkWell(
      key: key,
      onTap: onSelected,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected ? Colors.white : const Color(0xFF334155),
          ),
        ),
      ),
    );
  }

  void _openItemDetail(PatientScanItem item) {
    if (item.type == ScanItemType.intraoral && item.rawEvaluation != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => P018IntraoralDetailScreen(
            evaluation: item.rawEvaluation!,
            repository: widget.intraoralRepository,
          ),
        ),
      );
    } else if (item.type == ScanItemType.radiograph && item.rawRadiograph != null) {
      final rad = item.rawRadiograph!;
      final radUrl = rad['radiograph_url'] as String? ?? rad['image_url'] as String? ?? '';
      final fullUrl = ApiConfig.fullMediaUrl(radUrl);
      final dentistName = rad['dentist_name'] as String? ??
          rad['professional_name'] as String? ??
          'Dr. Carlos Valdivia QA';
      final studyDate = _formatDateShort(item.date);
      final studyStatus = rad['review_status'] as String? ?? rad['status'] as String? ?? 'Registrada en clínica';
      final patientName = _patientName ??
          (rad['patient_name'] as String?) ??
          'Paciente DentiScan';

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => P019PatientRadiographScreen(
            radiographId: item.id,
            patientId: _patientId ?? '',
            patientName: patientName,
            imageUrl: fullUrl,
            dentistName: dentistName,
            studyDate: studyDate,
            studyStatus: studyStatus,
            repository: widget.radiographRepository,
          ),
        ),
      );
    } else if (item.type == ScanItemType.model3d) {
      if (widget.onNavigateTo3D != null) {
        widget.onNavigateTo3D!();
      } else {
        context.push('/patient/3d', extra: {'patient_id': _patientId});
      }
    }
  }

  String _formatDateShort(DateTime dt) {
    const months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
    final d = dt.day.toString().padLeft(2, '0');
    final m = months[dt.month - 1];
    final y = dt.year;
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d $m $y, $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);

    final unifiedItems = _buildUnifiedItems();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refreshData,
            color: AppColors.patientBluePrimary,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), // Margen inferior para que el FAB no tape items
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. ENCABEZADO SEGÚN P-011
                  Row(
                    children: [
                      IconButton(
                        key: const Key('p011_back_btn'),
                        icon: const Icon(Icons.arrow_back_rounded, color: Color(0xFF1E293B)),
                        onPressed: widget.onBack ?? () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/patient/dashboard');
                          }
                        },
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Mis Escaneos',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('p011_filter_icon_btn'),
                        icon: const Icon(Icons.tune_rounded, color: Color(0xFF334155)),
                        tooltip: 'Filtros avanzados (P-017)',
                        onPressed: _showP017FilterModal,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // 2. TRES FILTROS HORIZONTALES (P-011)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterChip(
                          filterKey: const Key('p011_filter_todos'),
                          label: 'Todos',
                          filter: P011ScanFilter.todos,
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          filterKey: const Key('p011_filter_en_clinica'),
                          label: 'En Clínica',
                          filter: P011ScanFilter.enClinica,
                        ),
                        const SizedBox(width: 8),
                        _buildFilterChip(
                          filterKey: const Key('p011_filter_en_casa'),
                          label: 'En Casa',
                          filter: P011ScanFilter.enCasa,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // 3. LISTADO O ESTADO VACÍO (P-048)
                  if (unifiedItems.isEmpty)
                    _buildEmptyState(textPrimary, textSecondary)
                  else
                    ...unifiedItems.map((item) => _buildScanCard(item, textPrimary, textSecondary)),
                ],
              ),
            ),
          ),

          // 4. BOTÓN «+ NUEVO ESCANEO» EN POSICIÓN INFERIOR DERECHA (FIGMA P-011)
          Positioned(
            right: 16,
            bottom: 20,
            child: FloatingActionButton.extended(
              key: const Key('p011_new_scan_btn'),
              backgroundColor: AppColors.patientBluePrimary,
              foregroundColor: Colors.white,
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              icon: const Icon(Icons.add_rounded, size: 22),
              label: const Text(
                'Nuevo Escaneo',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              onPressed: _handleNewScan,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required Key filterKey,
    required String label,
    required P011ScanFilter filter,
  }) {
    final isSelected = _currentFilter == filter;
    return InkWell(
      key: filterKey,
      onTap: () => setState(() => _currentFilter = filter),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF0F172A) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? Colors.white : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }

  Widget _buildScanCard(
    PatientScanItem item,
    Color textPrimary,
    Color textSecondary,
  ) {
    IconData icon;
    Color iconColor;
    Color iconBg;

    if (item.type == ScanItemType.intraoral) {
      icon = Icons.camera_alt_rounded;
      iconColor = AppColors.patientBluePrimary;
      iconBg = const Color(0xFFE0F2FE);
    } else if (item.type == ScanItemType.radiograph) {
      icon = Icons.medical_information_rounded;
      iconColor = const Color(0xFF0D9488);
      iconBg = const Color(0xFFCCFBF1);
    } else {
      icon = Icons.view_in_ar_rounded;
      iconColor = const Color(0xFF7C3AED);
      iconBg = const Color(0xFFEDE9FE);
    }

    final isHome = item.origin == ScanItemOrigin.enCasa;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        key: Key('p011_card_view_${item.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openItemDetail(item),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icono por tipo
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 12),

              // Contenido Central
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Fila: Título + Badge de Origen (En Casa / En Clínica)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: item.type == ScanItemType.model3d
                                ? const Color(0xFFF5F3FF)
                                : isHome
                                    ? const Color(0xFFF0FDF4)
                                    : const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: item.type == ScanItemType.model3d
                                  ? const Color(0xFFDDD6FE)
                                  : isHome
                                      ? const Color(0xFFBBF7D0)
                                      : const Color(0xFFBFDBFE),
                            ),
                          ),
                          child: Text(
                            item.type == ScanItemType.model3d
                                ? 'Modelo 3D'
                                : isHome
                                    ? 'En Casa'
                                    : 'En Clínica',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: item.type == ScanItemType.model3d
                                  ? const Color(0xFF7C3AED)
                                  : isHome
                                      ? const Color(0xFF15803D)
                                      : const Color(0xFF1D4ED8),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),

                    // Identificador corto + Fecha real
                    Text(
                      '${item.shortId} • ${_formatDateShort(item.date)}',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    ),
                    const SizedBox(height: 4),

                    // Resumen clínico real
                    Text(
                      item.summary,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF334155), height: 1.3),
                    ),
                    const SizedBox(height: 6),

                    // Badge de Estado real (Revisada, Enviada, Guardada)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: item.statusBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        item.statusLabel,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: item.statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Acción "Ver" + Flecha lateral
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 12),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Ver',
                        key: Key('p011_card_view_text_${item.id}'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.patientBluePrimary,
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.patientBluePrimary,
                        size: 18,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(Color textPrimary, Color textSecondary) {
    final bool hasAdvancedFilter =
        _typeFilter != P017TypeFilter.all || _dateFilter != P017DateFilter.all;

    IconData emptyIcon;
    String emptyTitle;
    String emptyDescription;

    if (hasAdvancedFilter) {
      emptyIcon = Icons.filter_alt_off_outlined;
      emptyTitle = 'No se encontraron escaneos';
      emptyDescription =
          'No hay resultados que coincidan con los filtros seleccionados. Puedes restablecerlos para ver más escaneos.';
    } else if (_currentFilter == P011ScanFilter.enClinica) {
      emptyIcon = Icons.medical_information_outlined;
      emptyTitle = 'Sin estudios clínicos aún';
      emptyDescription =
          'Tu odontólogo subirá tus placas radiográficas y modelos 3D aquí para tu seguimiento clínico.';
    } else if (_currentFilter == P011ScanFilter.enCasa) {
      emptyIcon = Icons.camera_alt_outlined;
      emptyTitle = 'Sin evaluaciones en casa';
      emptyDescription =
          'Aún no has registrado evaluaciones dentales con fotos intraorales. Pulsa "+ Nuevo Escaneo" para realizar tu primera captura.';
    } else {
      emptyIcon = Icons.photo_library_outlined;
      emptyTitle = 'Aún no tienes escaneos disponibles';
      emptyDescription =
          'Aquí encontrarás tus evaluaciones intraorales, radiografías y modelos 3D disponibles.';
    }

    return Container(
      key: const Key('p011_empty_scans_container'),
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Center(
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: Icon(emptyIcon, size: 32, color: const Color(0xFF94A3B8)),
            ),
            const SizedBox(height: 16),
            Text(
              emptyTitle,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              emptyDescription,
              style: TextStyle(
                fontSize: 13,
                color: textSecondary,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            if (hasAdvancedFilter)
              OutlinedButton.icon(
                key: const Key('p011_reset_incompatible_filters_btn'),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Restablecer Filtros Avanzados'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.patientBluePrimary,
                  side: const BorderSide(color: AppColors.patientBluePrimary),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  setState(() {
                    _typeFilter = P017TypeFilter.all;
                    _dateFilter = P017DateFilter.all;
                    _sortOrder = P017SortOrder.newestFirst;
                  });
                },
              )
            else
              OutlinedButton.icon(
                key: const Key('p011_empty_new_scan_btn'),
                icon: const Icon(Icons.camera_alt_outlined, size: 18),
                label: const Text('Iniciar Nuevo Escaneo'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.patientBluePrimary,
                  side: const BorderSide(color: AppColors.patientBluePrimary),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _handleNewScan,
              ),
          ],
        ),
      ),
    );
  }
}
