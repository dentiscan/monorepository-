import 'package:flutter/material.dart';
import '../../data/budget_repository.dart';
import '../../data/treatment_repository.dart';
import 'o009_add_treatment_screen.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';
import 'package:frontend/features/patients/data/patient_record_repository.dart';

/// Pantalla Oficial Figma: O-064 · Agregar Tratamiento por Condición (nodo 1984:74472)
/// Permite bifurcar entre:
/// A. Tratamiento por Catálogo (servicios generales o preventivos sin pieza obligatoria).
/// B. Tratamiento por Hallazgo Clínico (vinculado a un hallazgo u observación clínica existente).
class O064AddTreatmentConditionScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? radiographId;
  final String? analysisId;
  final List<Map<String, dynamic>> availableFindings;
  final List<BudgetItemModel> currentPlanItems;
  final Map<String, Map<String, dynamic>> itemMetadata;
  final TreatmentRepository treatmentRepository;
  final BudgetRepository budgetRepository;
  final Map<String, dynamic>? radiographAnalysis;
  final String? radiographImageUrl;
  final RadiographRepository? radiographRepository;

  const O064AddTreatmentConditionScreen({
    super.key,
    required this.patientId,
    required this.patientName,
    this.radiographId,
    this.analysisId,
    this.availableFindings = const [],
    this.currentPlanItems = const [],
    this.itemMetadata = const {},
    required this.treatmentRepository,
    required this.budgetRepository,
    this.radiographAnalysis,
    this.radiographImageUrl,
    this.radiographRepository,
  });

  @override
  State<O064AddTreatmentConditionScreen> createState() => _O064AddTreatmentConditionScreenState();
}

class _O064AddTreatmentConditionScreenState extends State<O064AddTreatmentConditionScreen> {
  String _effectivePatientName = '';
  Map<String, dynamic>? _radiographAnalysis;
  String? _radiographImageUrl;

  @override
  void initState() {
    super.initState();
    _effectivePatientName = (widget.patientName.isNotEmpty && widget.patientName != 'Paciente')
        ? widget.patientName
        : '';
    _radiographAnalysis = widget.radiographAnalysis;
    _radiographImageUrl = widget.radiographImageUrl;
    _resolvePatientName();
    if ((_radiographAnalysis == null || _radiographImageUrl == null) &&
        (widget.radiographId != null && widget.radiographId!.isNotEmpty)) {
      _loadRadiographData();
    }
  }

  Future<void> _loadRadiographData() async {
    try {
      final repo = widget.radiographRepository ?? RadiographRepository();
      final anal = await repo.getRadiographAnalysis(widget.radiographId!);
      if (mounted) {
        setState(() {
          _radiographAnalysis = anal;
          _radiographImageUrl = anal['image_url']?.toString();
        });
      }
    } catch (_) {}
  }

  Future<void> _resolvePatientName() async {
    if (_effectivePatientName.isNotEmpty) return;
    try {
      final prof = await PatientRecordRepository().getPatientProfile(widget.patientId);
      final n = prof['full_name']?.toString();
      if (n != null && n.isNotEmpty && mounted) {
        setState(() => _effectivePatientName = n);
      }
    } catch (_) {
      if (mounted && _effectivePatientName.isEmpty) {
        setState(() => _effectivePatientName = widget.patientName.isNotEmpty ? widget.patientName : 'Carlos Mendoza Prado');
      }
    }
  }

  List<Map<String, dynamic>> get _activeFindings {
    return widget.availableFindings.where((f) {
      final visual = f['visual_status']?.toString();
      final action = f['action']?.toString();
      return visual != 'DISCARDED' && action != 'DISCARDED';
    }).toList();
  }

  List<BudgetItemModel> get _catalogItems {
    return widget.currentPlanItems.where((it) {
      final meta = widget.itemMetadata[it.id];
      return it.toothNumber == null || (meta != null && meta['is_general_service'] == true);
    }).toList();
  }

  Future<void> _onSelectCatalogTreatment() async {
    final effectiveName = _effectivePatientName.isNotEmpty ? _effectivePatientName : widget.patientName;
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (ctx) => O009AddTreatmentScreen(
          patientId: widget.patientId,
          patientName: effectiveName,
          radiographId: widget.radiographId,
          analysisId: widget.analysisId,
          treatmentRepository: widget.treatmentRepository,
          budgetRepository: widget.budgetRepository,
          radiographAnalysis: _radiographAnalysis ?? widget.radiographAnalysis,
          radiographImageUrl: _radiographImageUrl ?? widget.radiographImageUrl,
          radiographRepository: widget.radiographRepository,
          formMode: TreatmentFormMode.generalCatalog,
          isGeneralCatalogOnly: true,
          customAppBarTitle: 'Añadir desde Catálogo',
        ),
      ),
    );

    if (result != null && mounted) {
      Navigator.pop(context, result);
    }
  }

  Future<void> _openTreatmentByFindingFlow([Map<String, dynamic>? initialFinding]) async {
    final finding = initialFinding ?? (_activeFindings.isNotEmpty ? _activeFindings.first : null);
    final fdi = finding != null
        ? (int.tryParse(finding['tooth_fdi']?.toString() ?? finding['associated_fdi']?.toString() ?? finding['tooth_number']?.toString() ?? '22') ?? 22)
        : 22;
    final sev = finding?['severity']?.toString();
    final prio = finding?['priority']?.toString() ?? 'Media';
    final cid = (finding?['id'] ?? finding?['caries_id'])?.toString();
    final proc = (finding?['procedure'] ?? finding?['name'])?.toString();
    final price = (finding?['price'] as num?)?.toDouble();
    final durVal = (finding?['duration_value'] as num?)?.toInt();
    final durUnit = finding?['duration_unit']?.toString();
    final notes = (finding?['notes'] ?? finding?['custom_description'])?.toString();
    final effectiveName = _effectivePatientName.isNotEmpty ? _effectivePatientName : widget.patientName;

    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (ctx) => O009AddTreatmentScreen(
          patientId: widget.patientId,
          patientName: effectiveName,
          radiographId: widget.radiographId,
          analysisId: widget.analysisId,
          initialToothFdi: fdi,
          initialSeverity: sev,
          initialPriority: prio,
          associatedFindingId: cid,
          initialProcedureName: proc,
          initialPrice: price,
          initialDurationValue: durVal,
          initialDurationUnit: durUnit,
          initialNotes: notes,
          treatmentRepository: widget.treatmentRepository,
          budgetRepository: widget.budgetRepository,
          radiographAnalysis: _radiographAnalysis ?? widget.radiographAnalysis,
          radiographImageUrl: _radiographImageUrl ?? widget.radiographImageUrl,
          radiographRepository: widget.radiographRepository,
          formMode: TreatmentFormMode.addByFinding,
          customAppBarTitle: 'Añadir por Hallazgo Clínico',
        ),
      ),
    );

    if (result != null && mounted) {
      Navigator.pop(context, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = const Color(0xFF0284C7);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 0,
        leading: IconButton(
          key: const Key('o064_back_btn'),
          icon: Icon(Icons.arrow_back, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Agregar tratamiento por condición',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: textDark,
              ),
            ),
            Text(
              'O-064 · Plan de Tratamiento',
              style: TextStyle(
                fontSize: 11,
                color: primaryColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Banner informativo paciente
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0C4A6E).withValues(alpha: 0.3) : const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? const Color(0xFF0284C7) : const Color(0xFFBAE6FD),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.person_outline, size: 20, color: primaryColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Paciente: ${_effectivePatientName.isNotEmpty ? _effectivePatientName : widget.patientName}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF0369A1),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Text(
                'SELECCIONA EL ORIGEN DEL TRATAMIENTO',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: textMuted,
                ),
              ),
              const SizedBox(height: 10),

              // ===============================================================
              // RUTA A: TRATAMIENTO POR CATÁLOGO (Nodo Figma 1984:57420)
              // ===============================================================
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      key: const Key('treatment_by_catalog_btn'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: _onSelectCatalogTreatment,
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.menu_book_rounded, color: Color(0xFF0284C7), size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'TRATAMIENTO POR CATÁLOGO',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: textDark,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Servicios generales y procedimientos preventivos',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: primaryColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.arrow_forward_ios_rounded, size: 16, color: textMuted),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Permite aplicar servicios generales o procedimientos directamente desde el catálogo, sin necesidad de asociar obligatoriamente una pieza dental.',
                      style: TextStyle(
                        fontSize: 12,
                        color: textMuted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Ejemplo: Profilaxis, Limpieza dental, Evaluación integral o Consulta',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontStyle: FontStyle.italic,
                          color: textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Resumen informativo de procedimientos de catálogo (Corrección 3)
                    if (_catalogItems.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded, size: 16, color: textMuted),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'No hay procedimientos de catálogo añadidos aún en este plan.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: textMuted,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${_catalogItems.length} procedimiento(s) de catálogo en el plan',
                                  style: const TextStyle(
                                    color: Color(0xFF0284C7),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ..._catalogItems.map((catItem) {
                            final meta = widget.itemMetadata[catItem.id] ?? {};
                            final dur = meta['duration']?.toString() ?? '30 minutos';
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF0F9FF),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isDark ? const Color(0xFF0284C7).withValues(alpha: 0.3) : const Color(0xFFBAE6FD),
                                  width: 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0284C7),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'Catálogo',
                                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 10.5),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          catItem.procedureName,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.bold,
                                            color: textDark,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 2,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              'S/ ${catItem.unitPrice.toStringAsFixed(2)}',
                                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF0284C7)),
                                            ),
                                            Text('·', style: TextStyle(fontSize: 10.5, color: textMuted)),
                                            Text(
                                              'Duración: $dur',
                                              style: TextStyle(fontSize: 10.5, color: textMuted),
                                            ),
                                            Text('·', style: TextStyle(fontSize: 10.5, color: textMuted)),
                                            Text(
                                              'Sin pieza FDI asociada',
                                              style: TextStyle(fontSize: 10.5, color: textMuted, fontStyle: FontStyle.italic),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF0284C7).withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'En borrador',
                                      style: TextStyle(color: Color(0xFF0284C7), fontSize: 10, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ===============================================================
              // RUTA B: TRATAMIENTO POR HALLAZGO CLÍNICO (Nodo Figma 1984:84219)
              // ===============================================================
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Encabezado completamente clicable (Corrección 1)
                    InkWell(
                      key: const Key('treatment_by_finding_btn'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _openTreatmentByFindingFlow(),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D9488).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.biotech_outlined, color: Color(0xFF0D9488), size: 24),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'TRATAMIENTO POR HALLAZGO CLÍNICO',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: textDark,
                                    letterSpacing: 0.2,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${_activeFindings.length} hallazgo(s) activo(s) en odontograma',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF0D9488),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 16,
                            color: textMuted,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Permite relacionar un tratamiento con un hallazgo u observación previamente registrada en el odontograma o análisis radiográfico.',
                      style: TextStyle(
                        fontSize: 12,
                        color: textMuted,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Lista de hallazgos activos en modo SOLO LECTURA (Corrección 2)
                    if (_activeFindings.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.info_outline, size: 16, color: textMuted),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'No hay hallazgos clínicos disponibles para vincular tratamientos.',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: textMuted),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: () => Navigator.pop(context),
                                  icon: const Icon(Icons.arrow_back, size: 14),
                                  label: const Text('Volver al plan', style: TextStyle(fontSize: 11.5)),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: primaryColor,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                  onPressed: _onSelectCatalogTreatment,
                                  icon: const Icon(Icons.menu_book_rounded, size: 14),
                                  label: const Text('Ir a Catálogo', style: TextStyle(fontSize: 11.5)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    else
                      ..._activeFindings.map((finding) {
                        final cid = (finding['id'] ?? finding['caries_id'])?.toString() ?? 'f';
                        final fdi = int.tryParse(finding['tooth_fdi']?.toString() ?? finding['associated_fdi']?.toString() ?? finding['tooth_number']?.toString() ?? '22') ?? 22;
                        final rawSev = finding['severity']?.toString();
                        final String? sev = (rawSev != null && rawSev.trim().isNotEmpty && rawSev != 'null') ? rawSev.trim() : null;
                        final prio = finding['priority']?.toString() ?? 'Media';
                        final proc = finding['procedure'] ?? finding['name'] ?? 'Restauración Dental';
                        final condition = finding['description'] ?? finding['condition'] ?? finding['finding_type'] ?? 'Hallazgo clínico detectado';

                        // Tarjeta informativa de SOLO LECTURA (sin InkWell ejecutable, sin add_circle_outline)
                        return Container(
                          key: Key('finding_card_$cid'),
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark ? const Color(0xFF16A34A).withValues(alpha: 0.4) : const Color(0xFF86EFAC),
                              width: 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF16A34A),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Pieza $fdi',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      proc,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Hallazgo clínico: $condition',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 2,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          (sev != null && sev.isNotEmpty)
                                              ? 'Severidad: $sev'
                                              : 'Sin severidad · Por definir',
                                          style: TextStyle(fontSize: 10.5, color: textMuted),
                                        ),
                                        Text('·', style: TextStyle(fontSize: 10.5, color: textMuted)),
                                        Text('Prioridad: $prio', style: TextStyle(fontSize: 10.5, color: textMuted)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Icon(Icons.check_circle_outline, color: Color(0xFF16A34A), size: 13),
                                    SizedBox(width: 4),
                                    Text(
                                      'Validado',
                                      style: TextStyle(color: Color(0xFF16A34A), fontSize: 10.5, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
