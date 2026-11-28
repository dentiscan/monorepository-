/// Modelo de Criterios de Filtro para Directorio de Pacientes (Figma O-017 / O-120)
class PatientFilterCriteria {
  /// Estado del paciente: 'ALL', 'EN_TRATAMIENTO', 'REQUIERE_RADIOGRAFIA', 'COMPLETADO', 'INACTIVO'
  final String treatmentStatus;

  /// Prioridad administrativa: 'ALL', 'ALTA', 'MEDIA', 'NORMAL'
  final String priority;

  /// Severidad diagnóstica: 'ALL', 'D1', 'D2', 'D3', 'NO_CLASIFICADA'
  final String severity;

  /// Última visita: 'ALL', 'LAST_MONTH', 'LAST_3_MONTHS', 'LAST_6_MONTHS', 'MORE_THAN_YEAR'
  final String lastVisit;

  /// Estado de cuenta: 'ALL', 'DEUDA', 'AL_DIA'
  final String paymentStatus;

  const PatientFilterCriteria({
    this.treatmentStatus = 'ALL',
    this.priority = 'ALL',
    this.severity = 'ALL',
    this.lastVisit = 'ALL',
    this.paymentStatus = 'ALL',
  });

  static const empty = PatientFilterCriteria();

  bool get isActive =>
      treatmentStatus != 'ALL' ||
      (priority != 'ALL' && areUrgencyFiltersApplicable) ||
      (severity != 'ALL' && areUrgencyFiltersApplicable) ||
      lastVisit != 'ALL' ||
      paymentStatus != 'ALL';

  bool get hasActiveFilters => isActive;

  int get activeFilterCount {
    int count = 0;
    if (treatmentStatus != 'ALL') count++;
    if (priority != 'ALL' && areUrgencyFiltersApplicable) count++;
    if (severity != 'ALL' && areUrgencyFiltersApplicable) count++;
    if (lastVisit != 'ALL') count++;
    if (paymentStatus != 'ALL') count++;
    return count;
  }

  /// Condición Figma O-017 (1984:52709 y variante 1984:52844):
  /// Los filtros de prioridad y gravedad se habilitan en Tratamiento en Curso
  bool get areUrgencyFiltersApplicable => treatmentStatus == 'EN_TRATAMIENTO';

  PatientFilterCriteria copyWith({
    String? treatmentStatus,
    String? priority,
    String? severity,
    String? lastVisit,
    String? paymentStatus,
  }) {
    return PatientFilterCriteria(
      treatmentStatus: treatmentStatus ?? this.treatmentStatus,
      priority: priority ?? this.priority,
      severity: severity ?? this.severity,
      lastVisit: lastVisit ?? this.lastVisit,
      paymentStatus: paymentStatus ?? this.paymentStatus,
    );
  }

  /// Genera una lista descriptiva de chips para la visualización en O-120
  List<ActiveFilterChipData> get activeChips {
    final chips = <ActiveFilterChipData>[];

    if (treatmentStatus != 'ALL') {
      String label;
      switch (treatmentStatus) {
        case 'EN_TRATAMIENTO':
          label = 'Tratamiento en curso';
          break;
        case 'REQUIERE_RADIOGRAFIA':
          label = 'Requiere radiografía';
          break;
        case 'COMPLETADO':
          label = 'Tratamiento completado';
          break;
        case 'INACTIVO':
          label = 'Inactivos';
          break;
        case 'EN_EVALUACION':
          label = 'En evaluación';
          break;
        default:
          label = treatmentStatus;
      }
      chips.add(ActiveFilterChipData(
        type: FilterType.treatmentStatus,
        label: label,
      ));
    }

    if (priority != 'ALL' && areUrgencyFiltersApplicable) {
      String label;
      switch (priority) {
        case 'ALTA':
          label = 'Prioridad: Alta';
          break;
        case 'MEDIA':
          label = 'Prioridad: Media';
          break;
        case 'NORMAL':
          label = 'Prioridad: Normal';
          break;
        case 'BAJA':
          label = 'Prioridad: Baja';
          break;
        default:
          label = 'Prioridad: $priority';
      }
      chips.add(ActiveFilterChipData(
        type: FilterType.priority,
        label: label,
      ));
    }

    if (severity != 'ALL' && areUrgencyFiltersApplicable) {
      String label;
      switch (severity) {
        case 'D1':
          label = 'D1 Inicial';
          break;
        case 'D2':
          label = 'D2 Moderada';
          break;
        case 'D3':
          label = 'D3 Avanzada';
          break;
        case 'D4':
          label = 'D4';
          break;
        case 'NO_CLASIFICADA':
          label = 'No clasificada';
          break;
        default:
          label = severity;
      }
      chips.add(ActiveFilterChipData(
        type: FilterType.severity,
        label: label,
      ));
    }

    if (lastVisit != 'ALL') {
      String label;
      switch (lastVisit) {
        case 'LAST_MONTH':
          label = 'Último mes';
          break;
        case 'LAST_3_MONTHS':
          label = 'Últimos 3 meses';
          break;
        case 'LAST_6_MONTHS':
          label = 'Últimos 6 meses';
          break;
        case 'MORE_THAN_YEAR':
          label = 'Más de 1 año';
          break;
        default:
          label = lastVisit;
      }
      chips.add(ActiveFilterChipData(
        type: FilterType.lastVisit,
        label: label,
      ));
    }

    if (paymentStatus != 'ALL') {
      chips.add(ActiveFilterChipData(
        type: FilterType.paymentStatus,
        label: paymentStatus == 'DEUDA' ? 'Deuda pendiente' : 'Pagos al día',
      ));
    }

    return chips;
  }
}

enum FilterType {
  treatmentStatus,
  priority,
  severity,
  lastVisit,
  paymentStatus,
}

class ActiveFilterChipData {
  final FilterType type;
  final String label;

  const ActiveFilterChipData({
    required this.type,
    required this.label,
  });
}
