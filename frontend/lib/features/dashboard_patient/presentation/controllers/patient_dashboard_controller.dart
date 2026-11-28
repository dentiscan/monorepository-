import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard_patient/data/patient_dashboard_repository.dart';
import 'package:frontend/features/patients/data/intraoral_repository.dart';

final patientDashboardRepositoryProvider =
    Provider<PatientDashboardRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return PatientDashboardRepository(apiClient: client);
});

class PatientDashboardState {
  final bool isLoading;
  final String? errorMessage;
  final List<Map<String, dynamic>> appointments;
  final List<Map<String, dynamic>> radiographs;
  final List<IntraoralEvaluationModel> intraoralEvaluations;
  final List<Map<String, dynamic>> budgets;
  final List<Map<String, dynamic>> treatments;
  final List<Map<String, dynamic>> payments;
  final List<Map<String, dynamic>> clinicalOrders;

  const PatientDashboardState({
    this.isLoading = false,
    this.errorMessage,
    this.appointments = const [],
    this.radiographs = const [],
    this.intraoralEvaluations = const [],
    this.budgets = const [],
    this.treatments = const [],
    this.payments = const [],
    this.clinicalOrders = const [],
  });

  PatientDashboardState copyWith({
    bool? isLoading,
    String? errorMessage,
    List<Map<String, dynamic>>? appointments,
    List<Map<String, dynamic>>? radiographs,
    List<IntraoralEvaluationModel>? intraoralEvaluations,
    List<Map<String, dynamic>>? budgets,
    List<Map<String, dynamic>>? treatments,
    List<Map<String, dynamic>>? payments,
    List<Map<String, dynamic>>? clinicalOrders,
  }) {
    return PatientDashboardState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      appointments: appointments ?? this.appointments,
      radiographs: radiographs ?? this.radiographs,
      intraoralEvaluations: intraoralEvaluations ?? this.intraoralEvaluations,
      budgets: budgets ?? this.budgets,
      treatments: treatments ?? this.treatments,
      payments: payments ?? this.payments,
      clinicalOrders: clinicalOrders ?? this.clinicalOrders,
    );
  }

  int get scansCount => radiographs.length + intraoralEvaluations.length;

  /// Retorna la orden clínica pendiente si existe
  Map<String, dynamic>? get pendingClinicalOrder {
    if (clinicalOrders.isEmpty) return null;
    final pending = clinicalOrders.where(
      (o) => (o['status'] as String? ?? '').toUpperCase() == 'PENDIENTE',
    ).toList();
    return pending.isNotEmpty ? pending.first : null;
  }

  /// Retorna la siguiente cita válida futura (PROGRAMADA / CONFIRMADA)
  Map<String, dynamic>? get upcomingAppointment {
    if (appointments.isEmpty) return null;
    final validStatuses = {
      'PROGRAMADA',
      'CONFIRMADA',
      'SCHEDULED',
      'CONFIRMED'
    };
    final now = DateTime.now();
    final validAppointments = appointments.where((a) {
      final status = (a['status'] as String? ?? '').toUpperCase();
      if (!validStatuses.contains(status)) return false;

      // Filtrar citas pasadas en tiempo real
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

    if (validAppointments.isEmpty) return null;

    validAppointments.sort((a, b) {
      final dateA = a['appointment_date'] as String? ?? '';
      final dateB = b['appointment_date'] as String? ?? '';
      final dateComp = dateA.compareTo(dateB);
      if (dateComp != 0) return dateComp;
      final timeA = a['start_time'] as String? ?? '';
      final timeB = b['start_time'] as String? ?? '';
      return timeA.compareTo(timeB);
    });

    return validAppointments.first;
  }

  /// Retorna información de progreso de tratamiento para los estados A, B o C
  Map<String, dynamic> get treatmentProgressInfo {
    // Si hay procedimientos de tratamiento o presupuesto aprobado -> Estado C
    final approvedBudget = budgets.firstWhere(
      (b) => (b['status'] as String? ?? '').toUpperCase() == 'APPROVED',
      orElse: () => <String, dynamic>{},
    );

    if (treatments.isNotEmpty || approvedBudget.isNotEmpty) {
      final total = treatments.isNotEmpty
          ? treatments.length
          : ((approvedBudget['items'] as List?)?.length ?? 1);
      final completed = treatments.where((t) {
        final st = (t['status'] as String? ?? '').toUpperCase();
        return st == 'COMPLETED' || st == 'REALIZADO' || st == 'FINALIZADO';
      }).length;

      final effectiveTotal = total > 0 ? total : 1;
      final double ratio = completed / effectiveTotal;
      final int pct = (ratio * 100).round();
      final planTitle = (approvedBudget['title'] as String?) ??
          (treatments.isNotEmpty ? 'Plan #TX-9021' : 'Plan Integral');

      return {
        'state': 'C',
        'planTitle': planTitle,
        'completed': completed,
        'total': effectiveTotal,
        'percentage': pct,
        'ratio': ratio,
        'budgetId': approvedBudget['id']?.toString(),
        'planId': approvedBudget['plan_id']?.toString() ?? approvedBudget['id']?.toString() ?? 'TX-9021',
        'version': (approvedBudget['version'] as num?)?.toInt() ?? 1,
        'totalAmount': (approvedBudget['total_amount'] as num?)?.toDouble() ?? 100.0,
        'items': approvedBudget['items'] ?? [],
      };
    }

    // Si hay un presupuesto en borrador o enviado -> Estado B
    final pendingBudget = budgets.firstWhere(
      (b) {
        final st = (b['status'] as String? ?? '').toUpperCase();
        return st == 'SENT' || st == 'DRAFT' || st == 'PENDING';
      },
      orElse: () => <String, dynamic>{},
    );

    if (pendingBudget.isNotEmpty) {
      final title = (pendingBudget['title'] as String?) ??
          'Evaluación Inicial (Paso 1)';
      final totalAmount = pendingBudget['total_amount'] != null
          ? (pendingBudget['total_amount'] as num).toDouble()
          : 150.0;
      final currency = pendingBudget['currency'] == 'USD' ? '\$' : 'S/';

      return {
        'state': 'B',
        'title': title,
        'amount': '$currency ${totalAmount.toStringAsFixed(totalAmount.truncateToDouble() == totalAmount ? 0 : 2)}',
        'budgetId': pendingBudget['id'],
      };
    }

    // Sin tratamientos ni propuestas activas -> Estado A
    return {
      'state': 'A',
    };
  }
}

class PatientDashboardController extends Notifier<PatientDashboardState> {
  PatientDashboardRepository get _repository =>
      ref.read(patientDashboardRepositoryProvider);

  @override
  PatientDashboardState build() {
    return const PatientDashboardState();
  }

  Future<void> loadDashboardData(String? patientId) async {
    state = state.copyWith(isLoading: true);
    try {
      final appointmentsFuture = _repository.getAppointments();
      final radiographsFuture = (patientId != null && patientId.isNotEmpty)
          ? _repository.getRadiographs(patientId)
          : Future.value(<Map<String, dynamic>>[]);
      final intraoralFuture = (patientId != null && patientId.isNotEmpty)
          ? _repository.getIntraoralEvaluations(patientId)
          : Future.value(<IntraoralEvaluationModel>[]);
      final budgetsFuture = (patientId != null && patientId.isNotEmpty)
          ? _repository.getBudgets(patientId)
          : Future.value(<Map<String, dynamic>>[]);
      final treatmentsFuture = (patientId != null && patientId.isNotEmpty)
          ? _repository.getTreatments(patientId)
          : Future.value(<Map<String, dynamic>>[]);
      final paymentsFuture = (patientId != null && patientId.isNotEmpty)
          ? _repository.getPayments(patientId)
          : Future.value(<Map<String, dynamic>>[]);
      final ordersFuture = (patientId != null && patientId.isNotEmpty)
          ? _repository.getClinicalOrders(patientId)
          : Future.value(<Map<String, dynamic>>[]);

      final results = await Future.wait([
        appointmentsFuture,
        radiographsFuture,
        intraoralFuture,
        budgetsFuture,
        treatmentsFuture,
        paymentsFuture,
        ordersFuture,
      ]);

      state = state.copyWith(
        isLoading: false,
        appointments: results[0] as List<Map<String, dynamic>>,
        radiographs: results[1] as List<Map<String, dynamic>>,
        intraoralEvaluations: results[2] as List<IntraoralEvaluationModel>,
        budgets: results[3] as List<Map<String, dynamic>>,
        treatments: results[4] as List<Map<String, dynamic>>,
        payments: results[5] as List<Map<String, dynamic>>,
        clinicalOrders: results[6] as List<Map<String, dynamic>>,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }
}

final patientDashboardControllerProvider =
    NotifierProvider<PatientDashboardController, PatientDashboardState>(
        PatientDashboardController.new);
