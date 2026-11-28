import 'package:flutter/material.dart';
import 'package:frontend/features/radiographs/data/radiograph_repository.dart';

/// O-065: Pantalla de Historial Clínico de Solo Lectura y Auditoría Médica
/// Cumple estrictamente con el diseño Figma de DentiScan:
/// - Fondo claro, AppBar blanco con botón volver y título centrado
/// - Encabezado «DENTISCAN · GESTIÓN CLÍNICA» / «Validación del odontólogo»
/// - Tarjetas de información clínica con 4 secciones obligatorias:
///   A. Pieza dental
///   B. Predicción de IA
///   C. Corrección profesional
///   D. Motivo clínico registrado (o «Sin motivo registrado»)
///   E. Historial de versiones y auditoría
/// - Banner inferior amarillo «VALIDACIÓN PROFESIONAL»
/// - PANTALLA ESTRICTAMENTE DE SOLO LECTURA (sin creación, edición, borrado ni confirmación)
class O065FindingsReviewScreen extends StatefulWidget {
  final String radiographId;
  final String patientId;
  final String patientName;
  final Map<String, dynamic>? analysisData;
  final Map<String, Map<String, dynamic>> reviewedActions;
  final Map<String, String> manualSeverity;
  final Map<String, String> severityStatus;
  final Map<String, String?> manualPriority;
  final Map<String, String> customDescriptions;
  final List<Map<String, dynamic>> manualLesions;
  final List<Map<String, dynamic>> additionalTreatments;
  final RadiographRepository? repository;
  final Map<String, dynamic>? initialSavedReview;

  const O065FindingsReviewScreen({
    super.key,
    required this.radiographId,
    required this.patientId,
    required this.patientName,
    this.analysisData,
    this.reviewedActions = const {},
    this.manualSeverity = const {},
    this.severityStatus = const {},
    this.manualPriority = const {},
    this.customDescriptions = const {},
    this.manualLesions = const [],
    this.additionalTreatments = const [],
    this.repository,
    this.initialSavedReview,
  });

  @override
  State<O065FindingsReviewScreen> createState() =>
      _O065FindingsReviewScreenState();
}

class _O065FindingsReviewScreenState extends State<O065FindingsReviewScreen> {
  Map<String, dynamic>? _savedReview;

  @override
  void initState() {
    super.initState();
    _savedReview = widget.initialSavedReview;
    _fetchPersistedReview();
  }

  Future<void> _fetchPersistedReview() async {
    if (widget.repository == null || widget.radiographId.isEmpty) return;
    try {
      final rev = await widget.repository!.getRadiographReview(
        widget.radiographId,
      );
      if (rev != null && mounted) {
        setState(() {
          _savedReview = rev;
        });
      }
    } catch (_) {
      // Si no hay validación guardada en backend, se utilizan los datos locales en memoria
    }
  }

  double _parseConfidence(dynamic val) {
    if (val == null) return 0.0;
    if (val is num) return val.toDouble();
    if (val is String) {
      final cleaned = val.replaceAll('%', '').replaceAll(',', '.').trim();
      final parsed = double.tryParse(cleaned);
      if (parsed != null) {
        return parsed > 1.0 ? parsed / 100.0 : parsed;
      }
    }
    return 0.0;
  }

  Color _severityColor(String? sev) {
    switch ((sev ?? '').toUpperCase()) {
      case 'D1':
        return const Color(0xFF10B981); // Verde esmalte
      case 'D2':
        return const Color(0xFFF59E0B); // Ámbar dentina superficial
      case 'D3':
        return const Color(0xFFF97316); // Naranja dentina profunda
      case 'D4':
        return const Color(0xFFEF4444); // Rojo compromiso pulpar
      default:
        return const Color(0xFF64748B);
    }
  }

  Color _priorityColor(String prio) {
    switch (prio.toUpperCase()) {
      case 'ALTA':
        return const Color(0xFFEF4444);
      case 'MEDIA':
        return const Color(0xFFF59E0B);
      case 'BAJA':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFF64748B);
    }
  }

  List<Map<String, dynamic>> _buildAuditItems() {
    final List<Map<String, dynamic>> items = [];
    final Set<String> seenIds = {};

    // 1. Hallazgos IA originales
    final rawCaries = List<dynamic>.from(
      widget.analysisData?['caries_suspicions'] ??
          widget.analysisData?['caries_detections'] ??
          widget.analysisData?['caries'] ??
          widget.analysisData?['caries_findings'] ??
          [],
    );

    for (int i = 0; i < rawCaries.length; i++) {
      final c = rawCaries[i];
      if (c is! Map) continue;
      final cid = (c['caries_id'] ?? c['id'] ?? 'c$i').toString();
      seenIds.add(cid);

      // Datos de revisión guardada o en memoria
      final reviewed =
          widget.reviewedActions[cid] ?? _findInSavedReview(cid) ?? {};
      final fdi =
          reviewed['tooth_fdi'] ??
          c['associated_fdi'] ??
          c['tooth_fdi'] ??
          c['fdi'] ??
          22;
      final conf = _parseConfidence(c['confidence']);
      final model = c['model']?.toString() ?? 'YOLO11-Caries';
      final type = c['type']?.toString() ?? 'Posible lesión cariosa';

      // Severidad de IA (solamente si el modelo la predijo y no está en MODEL_NOT_READY)
      final sevAssessment = c['severity_assessment'] as Map<String, dynamic>?;
      final aiStatus = sevAssessment?['status']?.toString();
      final aiPredSev = sevAssessment?['predicted_severity']?.toString();
      final String? validAiSeverity =
          (aiStatus == 'PREDICTED' && aiPredSev != null && aiPredSev.isNotEmpty)
          ? aiPredSev
          : null;

      Map<String, dynamic>? expDec;
      final expRoot = widget.analysisData?['experimental_dual_roi_5ia'];
      if (expRoot is Map && expRoot['lesion_dual_roi_decisions'] is List) {
        for (final d in expRoot['lesion_dual_roi_decisions'] as List) {
          if (d is Map && d['detection_id']?.toString() == cid) {
            expDec = Map<String, dynamic>.from(d);
            break;
          }
        }
      }
      final String? expSugSev = expDec?['suggested_severity']?.toString().trim();
      final String? validExpSug =
          (expSugSev != null && expSugSev.isNotEmpty && expSugSev != 'null')
          ? expSugSev
          : null;
      final expConfNum = expDec?['selected_confidence'] as num?;
      final expReason = expDec?['selection_reason']?.toString() ?? '';
      String expReasonText = '';
      if (expReason == 'HIGHER_CONFIDENCE_A') {
        expReasonText = 'mayor confianza ROI Dental';
      } else if (expReason == 'HIGHER_CONFIDENCE_B') {
        expReasonText = 'mayor confianza ROI Focal';
      } else if (expReason == 'EQUAL_CONFIDENCE_HIGHER_SEVERITY_A' ||
          expReason == 'EQUAL_CONFIDENCE_HIGHER_SEVERITY_B') {
        expReasonText = 'empate de confianza -> mayor severidad';
      } else if (expReason == 'EXACT_AGREEMENT') {
        expReasonText = 'acuerdo exacto';
      }
      final String expConfTag = expConfNum != null
          ? ' (conf. ${(expConfNum.toDouble() * 100).toStringAsFixed(1)}%${expReasonText.isNotEmpty ? ' · $expReasonText' : ''})'
          : (expReasonText.isNotEmpty ? ' ($expReasonText)' : '');
      final String defaultAiDesc =
          'Posible lesión cariosa detectada por $model con una confianza de ${(conf * 100).toStringAsFixed(1)}%. Delimitación generada por Attention U-Net.${expDec != null ? (validExpSug != null ? ' Sugerencia experimental QA (${expDec['policy_id'] ?? 'DUAL_ROI_MAX_CONFIDENCE_SEVERITY_TIE_V1'}): $validExpSug$expConfTag (ROI Dental: ${(expDec['roi_a']?['predicted_class'] ?? expDec['roi_a']?['inference']?['predicted_class']) ?? 'N/D'} · ROI Focal: ${(expDec['roi_b']?['predicted_class'] ?? expDec['roi_b']?['inference']?['predicted_class']) ?? 'N/D'}).' : ' Sugerencia experimental QA: abstención (${expDec['abstention_reason'] ?? 'ABSTAINED'}).') : ''} Requiere confirmación odontológica.';

      items.add({
        'id': cid,
        'tooth_fdi': int.tryParse(fdi.toString()) ?? 22,
        'is_ai': true,
        'is_manual': false,
        'is_treatment': false,
        'ai_type': type,
        'ai_model': model,
        'ai_confidence': conf,
        'ai_severity': validAiSeverity,
        'ai_severity_status': aiStatus ?? 'BLOCKED_PROVENANCE',
        'experimental_decision': expDec,
        'experimental_suggested_severity':
            validExpSug ?? reviewed['experimental_suggested_severity']?.toString(),
        'ai_description': c['description']?.toString() ?? defaultAiDesc,
        'reviewed': reviewed,
        'raw': c,
      });
    }

    // 2. Lesiones añadidas manualmente por odontólogo (O-160 / manual)
    for (int i = 0; i < widget.manualLesions.length; i++) {
      final m = widget.manualLesions[i];
      final mid = (m['id'] ?? m['caries_id'] ?? 'm$i').toString();
      seenIds.add(mid);
      final reviewed =
          widget.reviewedActions[mid] ?? _findInSavedReview(mid) ?? {};
      final fdi = reviewed['tooth_fdi'] ?? m['tooth_fdi'] ?? 22;

      items.add({
        'id': mid,
        'tooth_fdi': int.tryParse(fdi.toString()) ?? 22,
        'is_ai': false,
        'is_manual': true,
        'is_treatment': false,
        'ai_type': 'Lesión añadida manualmente',
        'ai_model': 'Odontólogo',
        'ai_confidence': 1.0,
        'ai_severity': null,
        'ai_description':
            'Registro añadido manualmente por el odontólogo tratante.',
        'reviewed': reviewed,
        'raw': m,
      });
    }

    // 3. Tratamientos adicionales añadidos por odontólogo (O-009 / O-010)
    for (int i = 0; i < widget.additionalTreatments.length; i++) {
      final t = widget.additionalTreatments[i];
      final tid = (t['id'] ?? 'tx_$i').toString();
      seenIds.add(tid);
      final reviewed =
          widget.reviewedActions[tid] ?? _findInSavedReview(tid) ?? {};
      final fdi = reviewed['tooth_fdi'] ?? t['tooth_fdi'] ?? 22;

      items.add({
        'id': tid,
        'tooth_fdi': int.tryParse(fdi.toString()) ?? 22,
        'is_ai': false,
        'is_manual': true,
        'is_treatment': true,
        'ai_type': 'Tratamiento adicional',
        'ai_model': 'Odontólogo',
        'ai_confidence': 1.0,
        'ai_severity': null,
        'ai_description':
            'Procedimiento incorporado al presupuesto por el odontólogo tratante.',
        'procedure':
            t['procedure'] ?? t['name'] ?? 'Procedimiento odontológico',
        'procedure_id': t['procedure_id'],
        'price': (t['price'] as num?)?.toDouble() ?? 0.0,
        'severity': t['severity'],
        'severity_status': t['severity_status'],
        'priority': t['priority'] ?? 'MEDIA',
        'reviewed': reviewed,
        'raw': t,
      });
    }

    // 4. Hallazgos adicionales guardados en backend que pudieran no estar en memoria
    final savedFindings =
        _savedReview?['findings_review'] as List<dynamic>? ??
        _savedReview?['reviewed_findings'] as List<dynamic>?;
    if (savedFindings != null) {
      for (var sf in savedFindings) {
        if (sf is! Map) continue;
        final sid = (sf['caries_id'] ?? sf['finding_id'] ?? sf['id'])
            ?.toString();
        if (sid != null && !seenIds.contains(sid)) {
          seenIds.add(sid);
          final fdi = sf['tooth_fdi'] ?? 22;
          items.add({
            'id': sid,
            'tooth_fdi': int.tryParse(fdi.toString()) ?? 22,
            'is_ai': sf['is_manual'] != true,
            'is_manual': sf['is_manual'] == true,
            'is_treatment': sf['procedure'] != null,
            'ai_type': sf['finding_type'] ?? 'Hallazgo clínico registrado',
            'ai_model': sf['model_name'] ?? 'YOLO11-Caries',
            'ai_confidence': (sf['confidence'] as num?)?.toDouble() ?? 0.36,
            'ai_severity': sf['ai_severity'],
            'ai_description':
                'Hallazgo auditado recuperado del expediente persistido.',
            'reviewed': Map<String, dynamic>.from(sf),
            'raw': sf,
          });
        }
      }
    }

    return items;
  }

  Map<String, dynamic>? _findInSavedReview(String id) {
    final list =
        _savedReview?['findings_review'] as List<dynamic>? ??
        _savedReview?['reviewed_findings'] as List<dynamic>?;
    if (list == null) return null;
    for (var item in list) {
      if (item is Map &&
          (item['caries_id']?.toString() == id ||
              item['finding_id']?.toString() == id)) {
        return Map<String, dynamic>.from(item);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final auditItems = _buildAuditItems();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          key: const Key('o065_back_btn'),
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Text(
              'Revisión de hallazgos',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0F172A),
              ),
            ),
            Text(
              'O-065 · Revisión de Hallazgos',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.normal,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('close_review_btn'),
            icon: const Icon(Icons.close, color: Color(0xFF0F172A)),
            tooltip: 'Cerrar',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildFigmaHeader(),
              if (auditItems.isEmpty)
                _buildEmptyState()
              else
                ...auditItems.map(_buildAuditCard),
              _buildProfessionalValidationBanner(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFigmaHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Text(
              'DENTISCAN · GESTIÓN CLÍNICA',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Color(0xFF475569),
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Validación del odontólogo',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Separación estricta entre la predicción original del modelo de Deep Learning y el dictamen clínico definitivo emitido por el odontólogo tratante para fines de auditoría y trazabilidad médica.',
            style: TextStyle(
              fontSize: 13,
              color: Color(0xFF64748B),
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: const Center(
        child: Text(
          'No se registran hallazgos ni anotaciones clínicas para auditar en esta radiografía.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
        ),
      ),
    );
  }

  Widget _buildAuditCard(Map<String, dynamic> item) {
    final cid = item['id'].toString();
    final fdi = item['tooth_fdi'] as int? ?? 22;
    final isAi = item['is_ai'] == true;
    final isTreatment = item['is_treatment'] == true;
    final isManual = item['is_manual'] == true;

    final reviewed = item['reviewed'] as Map<String, dynamic>? ?? {};
    final action =
        reviewed['action']?.toString() ??
        (isTreatment ? 'CONFIRMED' : 'PENDING');
    final visualStatus =
        reviewed['visual_status']?.toString() ??
        (action == 'CONFIRMED' ? 'ACCEPTED' : 'PENDING');

    // Severidad profesional (nunca autoadjudicar D1 si no existe dictamen o predicción válida)
    final rawProfSev =
        widget.manualSeverity[cid] ??
        reviewed['severity']?.toString() ??
        item['severity']?.toString();
    final String? profSev =
        (rawProfSev != null && rawProfSev.trim().isNotEmpty && rawProfSev != 'null')
        ? rawProfSev.trim()
        : null;
    final String? aiSeverity = item['ai_severity']?.toString();
    final String? expSuggestedForStatus =
        item['experimental_suggested_severity']?.toString();
    final String? validExpForStatus =
        (expSuggestedForStatus != null &&
                expSuggestedForStatus.trim().isNotEmpty &&
                expSuggestedForStatus != 'null')
            ? expSuggestedForStatus.trim()
            : null;
    final String? savedSevStatusRaw =
        widget.severityStatus[cid] ??
        reviewed['severity_status']?.toString() ??
        item['severity_status']?.toString();
    final String sevStatus =
        (profSev != null && aiSeverity == null && validExpForStatus != null)
            ? (profSev != validExpForStatus
                ? 'PROFESSIONAL_CORRECTED'
                : 'PROFESSIONAL_CONFIRMED')
            : (savedSevStatusRaw ??
                (profSev != null
                    ? (aiSeverity != null && profSev != aiSeverity
                        ? 'PROFESSIONAL_CORRECTED'
                        : 'PROFESSIONAL_CONFIRMED')
                    : (aiSeverity != null
                        ? 'AI_PREDICTED'
                        : (item['ai_severity_status']?.toString() ?? 'UNDETERMINED'))));
    final String? sevSource =
        reviewed['severity_source']?.toString() ??
        item['raw']?['severity_source']?.toString() ??
        (profSev != null
            ? ((sevStatus == 'AI_PREDICTED' &&
                    aiSeverity != null &&
                    profSev == aiSeverity)
                ? 'IA'
                : 'ODONTOLOGO')
            : null);

    // Prioridad profesional
    final profPrio =
        widget.manualPriority[cid] ??
        reviewed['priority']?.toString() ??
        item['priority']?.toString() ??
        'MEDIA';

    // Procedimiento vinculado
    final procName =
        reviewed['procedure']?.toString() ??
        item['procedure']?.toString() ??
        reviewed['procedure_name']?.toString();
    final price =
        (reviewed['price'] as num?)?.toDouble() ??
        (item['price'] as num?)?.toDouble() ??
        0.0;

    // Notas clínicas / corrección profesional
    final notes =
        widget.customDescriptions[cid] ??
        reviewed['custom_description']?.toString() ??
        reviewed['notes']?.toString() ??
        item['raw']?['notes']?.toString();

    // Razón / Justificación explícita de descarte o corrección
    final reason =
        reviewed['reason']?.toString() ??
        reviewed['discard_reason']?.toString() ??
        reviewed['justification']?.toString();

    // Historial de versiones (Caso E)
    final history = List<Map<String, dynamic>>.from(
      (reviewed['history'] as List<dynamic>?)?.map(
            (e) => Map<String, dynamic>.from(e as Map),
          ) ??
          [],
    );

    return Container(
      key: Key('o065_audit_card_$cid'),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ===================================================================
          // A. PIEZA DENTAL & ESTADO DE AUDITORÍA
          // ===================================================================
          _buildSectionA(fdi, action, visualStatus, isTreatment),
          const Divider(height: 24, thickness: 1, color: Color(0xFFF1F5F9)),

          // ===================================================================
          // B. PREDICCIÓN DE IA
          // ===================================================================
          _buildSectionB(item, isAi),
          const Divider(height: 24, thickness: 1, color: Color(0xFFF1F5F9)),

          // ===================================================================
          // C. CORRECCIÓN PROFESIONAL
          // ===================================================================
          _buildSectionC(
            action: action,
            visualStatus: visualStatus,
            isTreatment: isTreatment,
            isManual: isManual,
            isAi: isAi,
            procName: procName,
            price: price,
            aiSeverity: aiSeverity,
            profSev: profSev,
            sevStatus: sevStatus,
            sevSource: sevSource,
            profPrio: profPrio,
            notes: notes,
            expSuggested: item['experimental_suggested_severity']?.toString(),
            expAlignment: reviewed['experimental_dentist_alignment']?.toString(),
          ),
          const Divider(height: 24, thickness: 1, color: Color(0xFFF1F5F9)),

          // ===================================================================
          // D. MOTIVO
          // ===================================================================
          _buildSectionD(reason: reason, notes: notes, action: action),

          // ===================================================================
          // E. HISTORIAL DE VERSIONES (CASO E)
          // ===================================================================
          if (history.isNotEmpty) ...[
            const Divider(height: 24, thickness: 1, color: Color(0xFFF1F5F9)),
            _buildSectionE(history),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionA(
    int fdi,
    String action,
    String visualStatus,
    bool isTreatment,
  ) {
    String badgeText;
    Color badgeBg;
    Color badgeBorder;
    Color badgeTextColor;
    IconData badgeIcon;

    if (action == 'DISCARDED') {
      badgeText = 'Descartado';
      badgeBg = const Color(0xFFFEF2F2);
      badgeBorder = const Color(0xFFFECACA);
      badgeTextColor = const Color(0xFF991B1B);
      badgeIcon = Icons.cancel_rounded;
    } else if (visualStatus == 'EDITED' || action == 'CORRECTED') {
      badgeText = 'Editado';
      badgeBg = const Color(0xFFE0F2FE);
      badgeBorder = const Color(0xFF7DD3FC);
      badgeTextColor = const Color(0xFF075985);
      badgeIcon = Icons.edit_rounded;
    } else if (action == 'CONFIRMED') {
      badgeText = 'Confirmado';
      badgeBg = const Color(0xFFECFDF5);
      badgeBorder = const Color(0xFFA7F3D0);
      badgeTextColor = const Color(0xFF065F46);
      badgeIcon = Icons.check_circle_rounded;
    } else {
      badgeText = 'Pendiente';
      badgeBg = const Color(0xFFF1F5F9);
      badgeBorder = const Color(0xFFCBD5E1);
      badgeTextColor = const Color(0xFF475569);
      badgeIcon = Icons.schedule_rounded;
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'Pieza $fdi',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: badgeBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(badgeIcon, size: 13, color: badgeTextColor),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badgeTextColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionB(Map<String, dynamic> item, bool isAi) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(Icons.smart_toy_outlined, size: 14, color: Color(0xFF64748B)),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'B. PREDICCIÓN DE IA',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                  letterSpacing: 0.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (isAi) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item['ai_type']} · ${item['ai_model']} · Confianza ${((item['ai_confidence'] as double) * 100).toStringAsFixed(1)} %',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                if (item['ai_severity'] != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Severidad estimada IA: ${item['ai_severity']}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 4),
                  const Text(
                    'Severidad IA: Sin severidad IA · Por definir',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  item['ai_description']?.toString() ??
                      'Predicción de IA registrada.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF64748B),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: const [
                Icon(Icons.person_outline, size: 16, color: Color(0xFF475569)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Añadido por odontólogo',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSectionC({
    required String action,
    required String visualStatus,
    required bool isTreatment,
    required bool isManual,
    required bool isAi,
    required String? procName,
    required double price,
    required String? aiSeverity,
    required String? profSev,
    required String sevStatus,
    String? sevSource,
    required String profPrio,
    required String? notes,
    String? expSuggested,
    String? expAlignment,
  }) {
    final bool hasProfSev = profSev != null && profSev.isNotEmpty;
    final bool hasExpSug = expSuggested != null && expSuggested.trim().isNotEmpty && expSuggested != 'null';
    final bool isBlockedAi =
        !hasProfSev &&
        (sevStatus == 'BLOCKED_PROVENANCE' ||
            sevStatus == 'NOT_RUN' ||
            sevStatus == 'UNAVAILABLE' ||
            sevStatus == 'FAILED' ||
            sevStatus == 'ERROR' ||
            sevStatus == 'PROCESSING' ||
            isAi);
    final String sevBadgeText;
    final Color sevBadgeColor;
    if (!hasProfSev) {
      sevBadgeText = isBlockedAi
          ? (hasExpSug ? 'Severidad: Exp. $expSuggested · Por confirmar' : 'Severidad: Sin severidad IA · Por definir')
          : 'Severidad: Por definir';
      sevBadgeColor = isBlockedAi
          ? const Color(0xFFB45309)
          : const Color(0xFF64748B);
    } else if (sevSource == 'IA' ||
        (sevSource == null &&
            sevStatus == 'AI_PREDICTED' &&
            aiSeverity != null &&
            profSev == aiSeverity)) {
      sevBadgeText = 'Severidad: $profSev · IA';
      sevBadgeColor = _severityColor(profSev);
    } else if (expAlignment == 'CORRECTED_VS_EXPERIMENTAL_SUGGESTION' ||
        (aiSeverity == null && hasExpSug && profSev != expSuggested)) {
      sevBadgeText = 'Severidad: $profSev · Corregida (Odontólogo)';
      sevBadgeColor = _severityColor(profSev);
    } else if (expAlignment == 'CONFIRMED_EXPERIMENTAL_SUGGESTION' ||
        (aiSeverity == null && hasExpSug && profSev == expSuggested)) {
      sevBadgeText = 'Severidad: $profSev · Confirmada (Odontólogo)';
      sevBadgeColor = _severityColor(profSev);
    } else if (sevStatus == 'PROFESSIONAL_CORRECTED' ||
        (aiSeverity != null && profSev != aiSeverity)) {
      sevBadgeText = 'Severidad: $profSev · Corregida por odontólogo';
      sevBadgeColor = _severityColor(profSev);
    } else {
      sevBadgeText = 'Severidad: $profSev · Manual odontólogo';
      sevBadgeColor = _severityColor(profSev);
    }
    String decisionTitle;
    if (action == 'DISCARDED') {
      decisionTitle = 'Descartado por odontólogo';
    } else if (isTreatment || isManual) {
      decisionTitle = 'Añadido por odontólogo';
    } else if (visualStatus == 'EDITED' || action == 'CORRECTED') {
      decisionTitle = 'Editado por odontólogo';
    } else if (action == 'CONFIRMED') {
      decisionTitle = 'Confirmado por odontólogo';
    } else {
      decisionTitle = 'Sin revisión profesional registrada';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(
              Icons.verified_user_outlined,
              size: 14,
              color: Color(0xFF0284C7),
            ),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'C. CORRECCIÓN PROFESIONAL',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0284C7),
                  letterSpacing: 0.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F9FF),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFBAE6FD)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                decisionTitle,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0369A1),
                ),
              ),
              const SizedBox(height: 6),

              // Si es tratamiento adicional añadido
              if (isTreatment && procName != null && procName.isNotEmpty) ...[
                Text(
                  'Añadido: $procName · S/ ${price.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
              ] else if (procName != null && procName.isNotEmpty) ...[
                Text(
                  'Procedimiento vinculado: $procName · S/ ${price.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 4),
              ],

              // Badges de Severidad y Prioridad
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: sevBadgeColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: sevBadgeColor),
                    ),
                    child: Text(
                      sevBadgeText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: sevBadgeColor,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: _priorityColor(profPrio).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: _priorityColor(profPrio)),
                    ),
                    child: Text(
                      'Prioridad: $profPrio',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: _priorityColor(profPrio),
                      ),
                    ),
                  ),
                ],
              ),

              // Descripción profesional / Corrección profesional
              if (notes != null && notes.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Corrección profesional: $notes',
                  style: const TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: Color(0xFF0C4A6E),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSectionD({
    required String? reason,
    required String? notes,
    required String action,
  }) {
    final String motiveText = (reason != null && reason.trim().isNotEmpty)
        ? reason.trim()
        : (action == 'DISCARDED' && notes != null && notes.trim().isNotEmpty)
        ? notes.trim()
        : 'Sin motivo registrado';

    final bool hasExplicitMotive = motiveText != 'Sin motivo registrado';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: const [
            Icon(
              Icons.description_outlined,
              size: 14,
              color: Color(0xFF64748B),
            ),
            SizedBox(width: 6),
            Expanded(
              child: Text(
                'D. MOTIVO Y JUSTIFICACIÓN CLÍNICA',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                  letterSpacing: 0.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: hasExplicitMotive
                ? const Color(0xFFFFFBEB)
                : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: hasExplicitMotive
                  ? const Color(0xFFFDE68A)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Text(
            motiveText,
            style: TextStyle(
              fontSize: 12,
              fontWeight: hasExplicitMotive
                  ? FontWeight.w500
                  : FontWeight.normal,
              fontStyle: hasExplicitMotive
                  ? FontStyle.italic
                  : FontStyle.normal,
              color: hasExplicitMotive
                  ? const Color(0xFF92400E)
                  : const Color(0xFF94A3B8),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionE(List<Map<String, dynamic>> history) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.history_rounded,
              size: 14,
              color: Color(0xFF64748B),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'E. HISTORIAL DE VERSIONES (${history.length})',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                  letterSpacing: 0.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...history.asMap().entries.map((entry) {
          final idx = entry.key + 1;
          final evt = entry.value;
          final from = evt['from']?.toString() ?? 'INICIAL';
          final to = evt['to']?.toString() ?? 'ACTUAL';
          final ts = evt['timestamp']?.toString() ?? '';
          final dateStr = ts.length >= 16
              ? ts.substring(0, 16).replaceAll('T', ' ')
              : ts;
          final by = evt['by']?.toString() ?? 'odontólogo';

          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'v$idx',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$from ➔ $to · $by ${dateStr.isNotEmpty ? "($dateStr)" : ""}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildProfessionalValidationBanner() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFCD34D), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.amber.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(
                Icons.warning_amber_rounded,
                size: 20,
                color: Color(0xFFB45309),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'VALIDACIÓN PROFESIONAL',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Color(0xFF92400E),
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Cada registro de esta pantalla refleja la auditoría médica y la trazabilidad de las decisiones clínicas frente a los modelos de Inteligencia Artificial. Las discrepancias registradas forman parte del historial médico legal del paciente y no pueden ser alteradas sin supervisión profesional.',
            style: TextStyle(
              color: Color(0xFF78350F),
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
