import 'package:flutter/material.dart';
import 'p015_patient_recovery_screen.dart';
import '../../data/budget_repository.dart';
import '../../../dashboard_patient/data/patient_dashboard_repository.dart';

/// Pantalla Oficial O-027: Tratamiento Dental (Figma Node ID: 1984:72905)
/// Reutiliza el módulo de seguimiento clínico de P-015 adaptado al rol odontólogo.
class O027DentalTreatmentScreen extends StatelessWidget {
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

  const O027DentalTreatmentScreen({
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
  });

  @override
  Widget build(BuildContext context) {
    return P015PatientRecoveryScreen(
      key: const Key('o027_dental_treatment_screen'),
      patientId: patientId,
      patientName: patientName,
      planId: planId,
      version: version,
      totalAmount: totalAmount,
      items: items,
      clinicName: clinicName,
      upcomingAppointment: upcomingAppointment,
      reviewedFindings: reviewedFindings,
      treatments: treatments,
      budgetId: budgetId,
      treatmentDurationValue: treatmentDurationValue,
      treatmentDurationUnit: treatmentDurationUnit,
      treatmentDurationFormatted: treatmentDurationFormatted,
      budgetRepository: budgetRepository,
      patientDashboardRepository: patientDashboardRepository,
      isDentistView: true,
    );
  }
}
