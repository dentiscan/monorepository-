import 'package:flutter/material.dart';
import '../../radiographs/utils/dental_spanish_nomenclature.dart';

/// Niveles de severidad diagnóstica clínica D1-D4 para el Modelo 3D Evolutivo
enum ToothSeverity3D { none, d1, d2, d3, d4 }

/// Entrada clínica correspondiente a un plan específico para una pieza FDI
class ToothPlanEntry {
  final String planId;
  final String planShortId;
  final String budgetId;
  final int planVersion;
  final String planTitle;
  final ToothSeverity3D severity;
  final String priority; // 'ALTA', 'MEDIA', 'BAJA'
  final String condition;
  final String? treatmentName;
  final String dentistNotes;
  final String clinicalStatus;
  final int procedureDurationMinutes;
  final double price;
  final String? evaluationDate;
  final List<Map<String, dynamic>> allTreatments;

  ToothPlanEntry({
    required this.planId,
    required this.planShortId,
    required this.budgetId,
    required this.planVersion,
    required this.planTitle,
    required this.severity,
    required this.priority,
    required this.condition,
    this.treatmentName,
    this.dentistNotes = 'Sin anotaciones clínicas adicionales',
    this.clinicalStatus = 'PLANNED',
    this.procedureDurationMinutes = 30,
    this.price = 0.0,
    this.evaluationDate,
    List<Map<String, dynamic>>? allTreatments,
  }) : allTreatments = allTreatments ?? [];

  Color getPriorityColor() {
    switch (priority.toUpperCase()) {
      case 'ALTA':
      case 'HIGH':
      case 'URGENTE':
        return const Color(0xFFEF4444); // Rojo
      case 'MEDIA':
      case 'MEDIUM':
        return const Color(0xFFF59E0B); // Naranja / Ámbar
      case 'BAJA':
      case 'LOW':
      default:
        return const Color(0xFF10B981); // Verde esmeralda
    }
  }

  String get severityLabel {
    switch (severity) {
      case ToothSeverity3D.d1:
        return 'D1';
      case ToothSeverity3D.d2:
        return 'D2';
      case ToothSeverity3D.d3:
        return 'D3';
      case ToothSeverity3D.d4:
        return 'D4';
      case ToothSeverity3D.none:
        return 'Sano';
    }
  }

  factory ToothPlanEntry.fromJson(Map<String, dynamic> json) {
    final sevStr = (json['severity']?.toString() ?? 'NONE').toUpperCase();
    ToothSeverity3D sev = ToothSeverity3D.none;
    if (sevStr == 'D1') sev = ToothSeverity3D.d1;
    if (sevStr == 'D2') sev = ToothSeverity3D.d2;
    if (sevStr == 'D3') sev = ToothSeverity3D.d3;
    if (sevStr == 'D4') sev = ToothSeverity3D.d4;

    return ToothPlanEntry(
      planId: json['plan_id']?.toString() ?? '',
      planShortId: json['plan_short_id']?.toString() ?? (json['plan_id']?.toString().substring(0, 8).toUpperCase() ?? ''),
      budgetId: json['budget_id']?.toString() ?? '',
      planVersion: (json['plan_version'] as num?)?.toInt() ?? 1,
      planTitle: json['plan_title']?.toString() ?? 'Plan Clínico',
      severity: sev,
      priority: json['priority']?.toString() ?? 'BAJA',
      condition: json['condition']?.toString() ?? 'Hallazgo clínico',
      treatmentName: json['treatment_name']?.toString(),
      dentistNotes: json['dentist_notes']?.toString() ?? 'Sin anotaciones clínicas',
      clinicalStatus: json['clinical_status']?.toString() ?? 'PLANNED',
      procedureDurationMinutes: (json['procedure_duration_minutes'] as num?)?.toInt() ?? 30,
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      evaluationDate: json['evaluation_date']?.toString(),
      allTreatments: (json['all_treatments'] as List?)?.map((t) => Map<String, dynamic>.from(t)).toList() ?? [],
    );
  }
}

/// Datos anatómicos y clínicos de una pieza dental individual dentro del Modelo 3D
class ToothEvolutionItem {
  final int fdi;
  final String anatomicalName;
  final String maxilla; // 'S' para Superior, 'I' para Inferior
  ToothSeverity3D severity;
  String priority; // 'ALTA', 'MEDIA', 'BAJA', 'NINGUNA'
  final List<String> priorities; // Prioridades combinadas de todos los planes
  final List<String> severityTags; // Etiquetas compuestas tipo 'D1 · Plan A (v1)'
  final String condition;
  final String? treatmentName;
  final String dentistNotes;
  final String clinicalStatus; // 'PLANNED', 'IN_PROGRESS', 'COMPLETED'
  final int procedureDurationMinutes;
  final bool hasFindings;
  final List<Map<String, dynamic>> allTreatments;
  final List<ToothPlanEntry> planEntries;

  ToothEvolutionItem({
    required this.fdi,
    required this.anatomicalName,
    required this.maxilla,
    this.severity = ToothSeverity3D.none,
    this.priority = 'BAJA',
    List<String>? priorities,
    List<String>? severityTags,
    required this.condition,
    this.treatmentName,
    this.dentistNotes = 'Sin anotaciones clínicas adicionales',
    this.clinicalStatus = 'PLANNED',
    this.procedureDurationMinutes = 30,
    this.hasFindings = false,
    List<Map<String, dynamic>>? allTreatments,
    List<ToothPlanEntry>? planEntries,
  })  : priorities = priorities ?? (hasFindings ? [priority] : ['BAJA']),
        severityTags = severityTags ?? [],
        allTreatments = allTreatments ?? [],
        planEntries = planEntries ?? [];

  /// Retorna el color oficial de severidad clínica (D1 Verde, D2 Amarillo, D3 Naranja, D4 Rojo)
  Color getSeverityColor(bool isDark) {
    switch (severity) {
      case ToothSeverity3D.d1:
        return const Color(0xFF16A34A); // D1 - Leve: Verde
      case ToothSeverity3D.d2:
        return const Color(0xFFEAB308); // D2 - Moderado: Amarillo
      case ToothSeverity3D.d3:
        return const Color(0xFFEA580C); // D3 - Severo: Naranja
      case ToothSeverity3D.d4:
        return const Color(0xFFDC2626); // D4 - Crítico: Rojo
      case ToothSeverity3D.none:
        return isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    }
  }

  /// Retorna el color de borde indicativo de la prioridad clínica
  /// (Alta: Rojo acentuado, Media: Ámbar, Baja: Verde esmeralda o neutro)
  Color getPriorityBorderColor(bool isDark) {
    if (!hasFindings) {
      return isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    }
    switch (priority.toUpperCase()) {
      case 'ALTA':
      case 'HIGH':
      case 'URGENTE':
        return const Color(0xFFEF4444); // Marco Rojo
      case 'MEDIA':
      case 'MEDIUM':
        return const Color(0xFFF59E0B); // Marco Ámbar
      case 'BAJA':
      case 'LOW':
      default:
        return const Color(0xFF10B981); // Marco Verde o Slate
    }
  }

  /// Retorna lista de colores por prioridad (para bordes y anillos segmentados de 2 o 3 planes)
  List<Color> getMultiPriorityColors(bool isDark) {
    if (!hasFindings) {
      return [isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)];
    }
    if (planEntries.isNotEmpty) {
      final cols = planEntries.map((e) => e.getPriorityColor()).toList();
      return cols.isNotEmpty ? cols : [getPriorityBorderColor(isDark)];
    }
    if (priorities.isNotEmpty) {
      return priorities.map((p) {
        switch (p.toUpperCase()) {
          case 'ALTA':
            return const Color(0xFFEF4444);
          case 'MEDIA':
            return const Color(0xFFF59E0B);
          case 'BAJA':
          default:
            return const Color(0xFF10B981);
        }
      }).toList();
    }
    return [getPriorityBorderColor(isDark)];
  }

  String get severityLabel {
    switch (severity) {
      case ToothSeverity3D.d1:
        return 'D1 · Leve';
      case ToothSeverity3D.d2:
        return 'D2 · Moderado';
      case ToothSeverity3D.d3:
        return 'D3 · Severo';
      case ToothSeverity3D.d4:
        return 'D4 · Crítico';
      case ToothSeverity3D.none:
        return 'D0 · Sin hallazgo activo';
    }
  }

  String get compoundSeverityLabel {
    if (severityTags.isNotEmpty) {
      return severityTags.join(' • ');
    }
    return severityLabel;
  }

  String get priorityLabel {
    if (planEntries.length > 1) {
      final prioNames = planEntries.map((e) => e.priority).toSet().join(' / ');
      return 'Prioridad $prioNames (${planEntries.length} planes)';
    }
    switch (priority.toUpperCase()) {
      case 'ALTA':
      case 'HIGH':
      case 'URGENTE':
        return 'Prioridad Alta';
      case 'MEDIA':
      case 'MEDIUM':
        return 'Prioridad Media';
      case 'BAJA':
      case 'LOW':
      default:
        return 'Prioridad Baja';
    }
  }

  factory ToothEvolutionItem.fromJson(Map<String, dynamic> json) {
    final fdiVal = int.tryParse(json['fdi']?.toString() ?? '11') ?? 11;
    final sevStr = (json['severity']?.toString() ?? 'NONE').toUpperCase();
    ToothSeverity3D sev = ToothSeverity3D.none;
    if (sevStr == 'D1') sev = ToothSeverity3D.d1;
    if (sevStr == 'D2') sev = ToothSeverity3D.d2;
    if (sevStr == 'D3') sev = ToothSeverity3D.d3;
    if (sevStr == 'D4') sev = ToothSeverity3D.d4;

    final prios = (json['priorities'] as List?)?.map((p) => p.toString()).toList() ??
        [(json['priority']?.toString() ?? 'BAJA')];
    final sevTags = (json['severity_tags'] as List?)?.map((s) => s.toString()).toList() ?? [];

    List<ToothPlanEntry> entries = [];
    if (json['plan_entries'] is List) {
      entries = (json['plan_entries'] as List)
          .map((e) => ToothPlanEntry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return ToothEvolutionItem(
      fdi: fdiVal,
      anatomicalName: json['anatomical_name']?.toString() ?? DentalSpanishNomenclature.getToothName(fdiVal),
      maxilla: json['maxilla']?.toString() ?? (fdiVal < 30 ? 'S' : 'I'),
      severity: sev,
      priority: json['priority']?.toString() ?? 'BAJA',
      priorities: prios,
      severityTags: sevTags,
      condition: json['condition']?.toString() ?? (sev != ToothSeverity3D.none ? 'Hallazgo clínico activo' : 'Sin hallazgos activos registrados'),
      treatmentName: json['treatment_name']?.toString(),
      dentistNotes: json['dentist_notes']?.toString() ?? 'Sin anotaciones clínicas adicionales',
      clinicalStatus: json['clinical_status']?.toString() ?? 'PLANNED',
      procedureDurationMinutes: (json['procedure_duration_minutes'] as num?)?.toInt() ?? 30,
      hasFindings: json['has_findings'] == true,
      allTreatments: (json['all_treatments'] as List?)?.map((t) => Map<String, dynamic>.from(t)).toList() ?? [],
      planEntries: entries,
    );
  }
}

/// Representa un plan de tratamiento clínico desbloqueado para el Modelo 3D Evolutivo
class PatientUnlockedPlanModel {
  final String id;
  final String planId;
  final int version;
  final String title;
  final String paymentStatus; // 'PAID', 'ACTIVE_INSTALLMENTS', 'PENDING_PAYMENT'
  final double totalAmount;
  final double paidAmount;
  final int paidInstallments;
  final int totalInstallments;
  final int durationValue;
  final String durationUnit;
  final String durationFormatted;
  final int totalMonths;
  final int elapsedMonths;
  final double temporalRatio;
  final String temporalStatusLabel;
  final int completedProceduresCount;
  final int totalProceduresCount;
  final String radiographId;
  final String clinicName;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final Map<int, ToothEvolutionItem> teeth;
  final List<Map<String, dynamic>> generalProcedures;

  PatientUnlockedPlanModel({
    required this.id,
    required this.planId,
    required this.version,
    required this.title,
    required this.paymentStatus,
    required this.totalAmount,
    required this.paidAmount,
    this.paidInstallments = 0,
    this.totalInstallments = 1,
    this.durationValue = 12,
    this.durationUnit = 'meses',
    required this.durationFormatted,
    this.totalMonths = 12,
    this.elapsedMonths = 0,
    this.temporalRatio = 0.0,
    this.temporalStatusLabel = 'Pendiente de inicio',
    this.completedProceduresCount = 0,
    this.totalProceduresCount = 1,
    this.radiographId = '',
    this.clinicName = 'Clínica Dental DentiScan',
    this.createdAt,
    this.updatedAt,
    required this.teeth,
    this.generalProcedures = const [],
  });

  bool get isPaidInFull => paymentStatus == 'PAID' || paidAmount >= totalAmount;
  bool get hasActiveInstallments => paymentStatus == 'ACTIVE_INSTALLMENTS';

  String get receiptLabel {
    final cleanId = planId.replaceAll('-', '');
    final short = cleanId.length >= 8 ? cleanId.substring(0, 8).toUpperCase() : cleanId.toUpperCase();
    return 'Plan #$short · Versión $version';
  }

  String get statusBadgeLabel => hasActiveInstallments ? 'CUOTAS ACTIVAS' : 'PAGADO';

  factory PatientUnlockedPlanModel.fromJson(Map<String, dynamic> json) {
    final Map<int, ToothEvolutionItem> teethMap = {};
    if (json['teeth_data'] is Map) {
      final rawMap = json['teeth_data'] as Map;
      rawMap.forEach((key, val) {
        final fdi = int.tryParse(key.toString());
        if (fdi != null && val is Map) {
          teethMap[fdi] = ToothEvolutionItem.fromJson(Map<String, dynamic>.from(val));
        }
      });
    }

    return PatientUnlockedPlanModel(
      id: json['id']?.toString() ?? json['budget_id']?.toString() ?? '',
      planId: json['plan_id']?.toString() ?? 'TX-01',
      version: (json['version'] as num?)?.toInt() ?? 1,
      title: json['title']?.toString() ?? 'Plan de Tratamiento',
      paymentStatus: json['payment_status']?.toString() ?? 'PAID',
      totalAmount: (json['total_amount'] as num?)?.toDouble() ?? 0.0,
      paidAmount: (json['paid_amount'] as num?)?.toDouble() ?? 0.0,
      paidInstallments: (json['paid_installments'] as num?)?.toInt() ?? 0,
      totalInstallments: (json['total_installments'] as num?)?.toInt() ?? 1,
      durationValue: (json['duration_value'] as num?)?.toInt() ?? 12,
      durationUnit: json['duration_unit']?.toString() ?? 'meses',
      durationFormatted: json['duration_formatted']?.toString() ?? '${json['duration_value'] ?? 12} meses',
      totalMonths: (json['total_months'] as num?)?.toInt() ?? 12,
      elapsedMonths: (json['elapsed_months'] as num?)?.toInt() ?? 0,
      temporalRatio: (json['temporal_ratio'] as num?)?.toDouble() ?? 0.0,
      temporalStatusLabel: json['temporal_status_label']?.toString() ?? 'Pendiente de inicio',
      completedProceduresCount: (json['completed_procedures_count'] as num?)?.toInt() ?? 0,
      totalProceduresCount: (json['total_procedures_count'] as num?)?.toInt() ?? 1,
      radiographId: json['radiograph_id']?.toString() ?? '',
      clinicName: json['clinic_name']?.toString() ?? 'Clínica Dental DentiScan',
      createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      updatedAt: json['updated_at'] != null ? DateTime.tryParse(json['updated_at'].toString()) : null,
      teeth: teethMap,
      generalProcedures: (json['general_procedures'] as List?)?.map((p) => Map<String, dynamic>.from(p)).toList() ?? [],
    );
  }
}

