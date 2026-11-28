import 'dart:math' as math;

/// Modelo de elegibilidad de cuotas para financiamiento de tratamientos
class TreatmentInstallmentEligibility {
  final bool canConfigureCuotas;
  final String reason;
  final bool allow3;
  final bool allow6;
  final bool allow9;
  final double? durationInMonths;

  const TreatmentInstallmentEligibility({
    required this.canConfigureCuotas,
    required this.reason,
    required this.allow3,
    required this.allow6,
    required this.allow9,
    this.durationInMonths,
  });

  List<int> get allowedInstallments => [
    if (allow3) 3,
    if (allow6) 6,
    if (allow9) 9,
  ];

  String get reasonMessage => reason;
}

/// Resultado del desglose y cálculo de un plan de cuotas
class InstallmentCalculationResult {
  final int count;
  final double baseAmount;
  final double interestRatePercentage; // 0.0 para 3 y 6; tasa TEA prorrateada para 9 si aplica
  final double totalAmount;
  final double firstInstallmentAmount;
  final double regularInstallmentAmount;
  final List<double> installmentAmounts;

  const InstallmentCalculationResult({
    required this.count,
    required this.baseAmount,
    this.interestRatePercentage = 0.0,
    required this.totalAmount,
    required this.firstInstallmentAmount,
    required this.regularInstallmentAmount,
    required this.installmentAmounts,
  });

  List<double> get schedule => installmentAmounts;
}

/// Helper para determinar la duración clínica longitudinal y la elegibilidad de cuotas
/// Cumple estrictamente con las Reglas A, B, C y D de DentiScan.
class ClinicalTreatmentDurationHelper {
  /// Obtiene la duración estimada en meses a partir del valor y unidad registrados por el odontólogo.
  /// NO suma minutos de procedimientos individuales como si fueran meses.
  static double? getDurationInMonths({
    required int? value,
    required String? unit,
  }) {
    if (value == null || value <= 0 || unit == null || unit.trim().isEmpty) {
      return null;
    }
    final norm = unit.trim().toLowerCase();
    switch (norm) {
      case 'meses':
      case 'mes':
        return value.toDouble();
      case 'semanas':
      case 'semana':
        return value / 4.33; // 4.33 semanas por mes
      case 'días':
      case 'dias':
      case 'día':
      case 'dia':
        return value / 30.0;
      case 'horas':
      case 'hora':
        return value / (24.0 * 30.0);
      case 'minutos':
      case 'minuto':
      case 'min':
        return value / (60.0 * 24.0 * 30.0);
      default:
        return null;
    }
  }

  /// Evalúa la disponibilidad de cuotas según la duración clínica y el método de pago:
  /// - Método Yape: Cuotas deshabilitadas.
  /// - Tarjeta de Crédito:
  ///   - Duración desconocida: Sin cuotas.
  ///   - Regla A: Duración ≤ 3 meses -> Sin cuotas (Pago al contado).
  ///   - Regla B: 3 meses < Duración ≤ 6 meses -> Solo 3 cuotas.
  ///   - Regla C: 6 meses < Duración ≤ 9 meses -> 3 y 6 cuotas.
  ///   - Regla D: Duración > 9 meses -> 3, 6 y 9 cuotas.
  static TreatmentInstallmentEligibility evaluateEligibility({
    required int? durationValue,
    required String? durationUnit,
    required bool isCreditCard,
  }) {
    if (!isCreditCard) {
      return const TreatmentInstallmentEligibility(
        canConfigureCuotas: false,
        reason: 'Yape no admite financiamiento en cuotas. Exclusivo para Tarjeta de Crédito.',
        allow3: false,
        allow6: false,
        allow9: false,
      );
    }

    final months = getDurationInMonths(value: durationValue, unit: durationUnit);
    if (months == null) {
      return const TreatmentInstallmentEligibility(
        canConfigureCuotas: false,
        reason: 'Este tratamiento no tiene una duración clínica estimada registrada. Debe cancelarse al contado.',
        allow3: false,
        allow6: false,
        allow9: false,
      );
    }

    // Regla A: Tratamientos de 3 meses o menos
    if (months <= 3.0) {
      return TreatmentInstallmentEligibility(
        canConfigureCuotas: false,
        reason: 'Planes con duración clínica menor o igual a 3 meses se cancelan al contado.',
        allow3: false,
        allow6: false,
        allow9: false,
        durationInMonths: months,
      );
    }

    // Regla B: Más de 3 meses hasta 6 meses -> Solo 3 cuotas
    // Regla C: Más de 6 meses hasta 9 meses -> 3 y 6 cuotas
    // Regla D: Más de 9 meses -> 3, 6 y 9 cuotas
    final allow3 = true;
    final allow6 = months > 6.0;
    final allow9 = months > 9.0;

    String description;
    if (allow9) {
      description = 'Hasta 9 cuotas disponibles según duración clínica';
    } else if (allow6) {
      description = 'Hasta 6 cuotas disponibles según duración clínica';
    } else {
      description = '3 cuotas sin intereses disponibles según duración clínica';
    }

    return TreatmentInstallmentEligibility(
      canConfigureCuotas: true,
      reason: description,
      allow3: allow3,
      allow6: allow6,
      allow9: allow9,
      durationInMonths: months,
    );
  }

  /// Calcula las cuotas de forma exacta, repartiendo centavos indivisibles sin errores de coma flotante.
  /// Para 3 y 6 cuotas: 0% intereses (Total financiado = baseAmount).
  /// Para 9 cuotas: Tasa Efectiva Anual (TEA) de 10%, prorrateada a 9 meses:
  ///   Tasa efectiva a 9 meses = (1 + 0.10)^(9/12) - 1 ≈ 7.41%
  static InstallmentCalculationResult calculateInstallments({
    double? baseAmount,
    double? totalAmount,
    int? count,
    int? installmentCount,
    bool applyTeaFor9 = true,
  }) {
    final effectiveBase = baseAmount ?? totalAmount ?? 0.0;
    final effectiveCount = count ?? installmentCount ?? 1;
    assert(effectiveCount > 0, 'El número de cuotas debe ser mayor a 0');

    double interestRate = 0.0;
    double finalTotalAmount = effectiveBase;

    if (effectiveCount == 9 && applyTeaFor9) {
      // 10% TEA prorrateada a 9 meses
      final tea = 0.10;
      final factor = math.pow(1.0 + tea, 9.0 / 12.0) - 1.0;
      interestRate = factor * 100.0; // porcentaje
      finalTotalAmount = effectiveBase * (1.0 + factor);
    }

    // Manejo de centavos enteros para evitar errores IEEE 754
    final totalCents = (finalTotalAmount * 100).round();
    final baseCents = totalCents ~/ effectiveCount;
    final remainderCents = totalCents % effectiveCount;

    final amounts = <double>[];
    for (int i = 0; i < effectiveCount; i++) {
      // Si hay residuo de centavos, se asigna 1 centavo extra a las primeras cuotas
      final cents = baseCents + (i < remainderCents ? 1 : 0);
      amounts.add(cents / 100.0);
    }

    final firstInstallment = amounts.isNotEmpty ? amounts.first : finalTotalAmount;
    final regularInstallment = amounts.length > 1 ? amounts[1] : firstInstallment;

    return InstallmentCalculationResult(
      count: effectiveCount,
      baseAmount: effectiveBase,
      interestRatePercentage: interestRate,
      totalAmount: totalCents / 100.0,
      firstInstallmentAmount: firstInstallment,
      regularInstallmentAmount: regularInstallment,
      installmentAmounts: amounts,
    );
  }
}
