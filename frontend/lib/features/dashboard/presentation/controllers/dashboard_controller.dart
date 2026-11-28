import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/data/dashboard_repository.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return DashboardRepository(apiClient: client);
});

class DashboardState {
  final bool isLoading;
  final String searchQuery;
  final String selectedPriority; // 'ALL', 'HIGH', 'MEDIUM', 'LOW_STABLE'
  final Set<String> selectedPlanStates; // 'POR_REVISAR', 'PRE_EVALUADOS', 'PLANES_ENVIADOS', 'CONFIRMADOS'
  final String selectedTimeRange; // 'ALL', 'TODAY', 'LAST_WEEK', 'LAST_MONTH', 'LAST_3_MONTHS'
  final String selectedTreatmentStatus;
  final String selectedPaymentStatus;
  final String selectedOrderBy;
  final Map<String, dynamic> metrics;
  final List<Map<String, dynamic>> rawCases;
  final List<Map<String, dynamic>> cases;
  final String? errorMessage;

  const DashboardState({
    this.isLoading = false,
    this.searchQuery = '',
    this.selectedPriority = 'ALL',
    this.selectedPlanStates = const {},
    this.selectedTimeRange = 'ALL',
    this.selectedTreatmentStatus = 'ALL',
    this.selectedPaymentStatus = 'ALL',
    this.selectedOrderBy = 'priority_desc',
    this.metrics = const {
      'total_patients': 0,
      'pending_reviews': 0,
      'active_treatments': 0,
      'high_priority_cases': 0,
    },
    this.rawCases = const [],
    this.cases = const [],
    this.errorMessage,
  });

  bool get hasActiveFilters =>
      searchQuery.trim().isNotEmpty ||
      selectedPriority != 'ALL' ||
      selectedPlanStates.isNotEmpty ||
      selectedTimeRange != 'ALL' ||
      selectedTreatmentStatus != 'ALL' ||
      selectedPaymentStatus != 'ALL' ||
      selectedOrderBy != 'priority_desc';

  int get activeFiltersCount {
    int count = 0;
    if (selectedPriority != 'ALL') count++;
    count += selectedPlanStates.length;
    if (selectedTimeRange != 'ALL') count++;
    return count;
  }

  DashboardState copyWith({
    bool? isLoading,
    String? searchQuery,
    String? selectedPriority,
    Set<String>? selectedPlanStates,
    String? selectedTimeRange,
    String? selectedTreatmentStatus,
    String? selectedPaymentStatus,
    String? selectedOrderBy,
    Map<String, dynamic>? metrics,
    List<Map<String, dynamic>>? rawCases,
    List<Map<String, dynamic>>? cases,
    String? errorMessage,
  }) {
    return DashboardState(
      isLoading: isLoading ?? this.isLoading,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedPriority: selectedPriority ?? this.selectedPriority,
      selectedPlanStates: selectedPlanStates ?? this.selectedPlanStates,
      selectedTimeRange: selectedTimeRange ?? this.selectedTimeRange,
      selectedTreatmentStatus: selectedTreatmentStatus ?? this.selectedTreatmentStatus,
      selectedPaymentStatus: selectedPaymentStatus ?? this.selectedPaymentStatus,
      selectedOrderBy: selectedOrderBy ?? this.selectedOrderBy,
      metrics: metrics ?? this.metrics,
      rawCases: rawCases ?? this.rawCases,
      cases: cases ?? this.cases,
      errorMessage: errorMessage,
    );
  }
}

final dashboardControllerProvider =
    NotifierProvider<DashboardController, DashboardState>(DashboardController.new);

class DashboardController extends Notifier<DashboardState> {
  DashboardRepository get _repository => ref.read(dashboardRepositoryProvider);

  @override
  DashboardState build() {
    return const DashboardState();
  }

  Future<void> loadDashboard({bool silent = false}) async {
    if (!silent) {
      state = state.copyWith(isLoading: true, errorMessage: null);
    }
    try {
      final data = await _repository.getClinicDashboard(
        search: state.searchQuery,
        priority: state.selectedPriority,
        treatmentStatus: state.selectedTreatmentStatus,
        paymentStatus: state.selectedPaymentStatus,
        orderBy: state.selectedOrderBy,
        planStates: state.selectedPlanStates,
        timeRange: state.selectedTimeRange,
      );

      final metricsData = Map<String, dynamic>.from(data['metrics'] as Map? ?? {});
      final casesRaw = data['cases'] as List? ?? [];
      final casesList = casesRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();

      final filtered = _computeFilteredCases(
        allCases: casesList,
        search: state.searchQuery,
        priority: state.selectedPriority,
        planStates: state.selectedPlanStates,
        timeRange: state.selectedTimeRange,
      );

      state = state.copyWith(
        isLoading: false,
        metrics: metricsData,
        rawCases: casesList,
        cases: filtered,
      );
    } on DioException catch (e) {
      String msg = 'Error al cargar panel clínico.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(isLoading: false, errorMessage: msg);
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  void setSearch(String query) {
    final filtered = _computeFilteredCases(
      allCases: state.rawCases,
      search: query,
      priority: state.selectedPriority,
      planStates: state.selectedPlanStates,
      timeRange: state.selectedTimeRange,
    );
    state = state.copyWith(searchQuery: query, cases: filtered);
    loadDashboard(silent: true);
  }

  void setAdvancedFilters({
    required String priority,
    required Set<String> planStates,
    required String timeRange,
  }) {
    final filtered = _computeFilteredCases(
      allCases: state.rawCases,
      search: state.searchQuery,
      priority: priority,
      planStates: planStates,
      timeRange: timeRange,
    );
    state = state.copyWith(
      selectedPriority: priority,
      selectedPlanStates: planStates,
      selectedTimeRange: timeRange,
      cases: filtered,
    );
    loadDashboard(silent: true);
  }

  void setFilters({
    String? priority,
    String? treatmentStatus,
    String? paymentStatus,
    String? orderBy,
  }) {
    state = state.copyWith(
      selectedPriority: priority ?? state.selectedPriority,
      selectedTreatmentStatus: treatmentStatus ?? state.selectedTreatmentStatus,
      selectedPaymentStatus: paymentStatus ?? state.selectedPaymentStatus,
      selectedOrderBy: orderBy ?? state.selectedOrderBy,
    );
    loadDashboard();
  }

  void clearFilters() {
    final filtered = _computeFilteredCases(
      allCases: state.rawCases,
      search: '',
      priority: 'ALL',
      planStates: const {},
      timeRange: 'ALL',
    );
    state = state.copyWith(
      searchQuery: '',
      selectedPriority: 'ALL',
      selectedPlanStates: const {},
      selectedTimeRange: 'ALL',
      selectedTreatmentStatus: 'ALL',
      selectedPaymentStatus: 'ALL',
      selectedOrderBy: 'priority_desc',
      cases: filtered,
    );
    loadDashboard();
  }

  List<Map<String, dynamic>> _computeFilteredCases({
    required List<Map<String, dynamic>> allCases,
    required String search,
    required String priority,
    required Set<String> planStates,
    required String timeRange,
  }) {
    return allCases.where((c) {
      // 1. Text Search
      if (search.trim().isNotEmpty) {
        final q = search.trim().toLowerCase();
        final name = (c['full_name'] ?? '').toString().toLowerCase();
        final email = (c['email'] ?? '').toString().toLowerCase();
        final id = (c['id'] ?? '').toString().toLowerCase();
        if (!name.contains(q) && !email.contains(q) && !id.contains(q)) {
          return false;
        }
      }

      // 2. Prioridad Operativa (Figma O-014)
      final stage = (c['clinical_stage'] ?? '').toString();
      final opPriority = (c['operational_priority'] ?? '').toString().toUpperCase();
      if (priority != 'ALL') {
        switch (priority) {
          case 'HIGH':
            if (opPriority.isNotEmpty && opPriority != 'NORMAL') {
              if (opPriority != 'HIGH') return false;
            } else {
              if (stage != 'DIAGNOSIS_CONFIRMATION') return false;
            }
            break;
          case 'MEDIUM':
            if (opPriority.isNotEmpty && opPriority != 'NORMAL') {
              if (opPriority != 'MEDIUM') return false;
            } else {
              if (stage != 'XRAY_PENDING' && stage != 'PRE_EVALUATED_AI') return false;
            }
            break;
          case 'LOW_STABLE':
            if (opPriority.isNotEmpty && opPriority != 'NORMAL') {
              if (opPriority != 'LOW_STABLE') return false;
            } else {
              const lowStages = {
                'ANALYZING_XRAY_AI',
                'TREATMENT_ACCEPTED',
                'XRAY_ORDER_SENT',
                'TREATMENT_PLAN_SENT',
                'NO_ACTIVE_PROCESS',
              };
              if (!lowStages.contains(stage)) return false;
            }
            break;
        }
      }

      // 3. Estado del Plan (OR entre estados seleccionados)
      if (planStates.isNotEmpty) {
        bool matchesAny = false;
        for (final pState in planStates) {
          switch (pState) {
            case 'POR_REVISAR':
              if (stage == 'DIAGNOSIS_CONFIRMATION' || stage == 'XRAY_PENDING') {
                matchesAny = true;
              }
              break;
            case 'PRE_EVALUADOS':
              if (stage == 'PRE_EVALUATED_AI') {
                matchesAny = true;
              }
              break;
            case 'PLANES_ENVIADOS':
              if (stage == 'TREATMENT_PLAN_SENT' || stage == 'XRAY_ORDER_SENT') {
                matchesAny = true;
              }
              break;
            case 'CONFIRMADOS':
              if (stage == 'TREATMENT_ACCEPTED' || stage == 'ANALYZING_XRAY_AI') {
                matchesAny = true;
              }
              break;
          }
          if (matchesAny) break;
        }
        if (!matchesAny) return false;
      }

      // 4. Ingreso de Paciente / Rango de Fechas (basado en last_activity_date en America/Lima)
      if (timeRange != 'ALL') {
        final lastActStr = c['last_activity_date']?.toString();
        if (lastActStr == null || lastActStr.isEmpty) {
          return false;
        }
        try {
          final actUtc = DateTime.tryParse(lastActStr)?.toUtc();
          if (actUtc == null) return false;

          // America/Lima es UTC-5 todo el año
          final nowLima = DateTime.now().toUtc().subtract(const Duration(hours: 5));
          final actLima = actUtc.subtract(const Duration(hours: 5));
          final todayLima = DateTime(nowLima.year, nowLima.month, nowLima.day);
          final actDateLima = DateTime(actLima.year, actLima.month, actLima.day);

          switch (timeRange) {
            case 'TODAY':
              if (actDateLima != todayLima) return false;
              break;
            case 'LAST_WEEK':
              final diffDays = todayLima.difference(actDateLima).inDays;
              if (diffDays < 0 || diffDays > 7) return false;
              break;
            case 'LAST_MONTH':
              final diffDays = todayLima.difference(actDateLima).inDays;
              if (diffDays < 0 || diffDays > 30) return false;
              break;
            case 'LAST_3_MONTHS':
              final diffDays = todayLima.difference(actDateLima).inDays;
              if (diffDays < 0 || diffDays > 90) return false;
              break;
          }
        } catch (_) {
          return false;
        }
      }

      return true;
    }).toList();
  }
}
