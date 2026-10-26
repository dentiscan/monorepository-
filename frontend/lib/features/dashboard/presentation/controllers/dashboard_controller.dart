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
  final String selectedPriority;
  final String selectedTreatmentStatus;
  final String selectedPaymentStatus;
  final String selectedOrderBy;
  final Map<String, dynamic> metrics;
  final List<Map<String, dynamic>> cases;
  final String? errorMessage;

  const DashboardState({
    this.isLoading = false,
    this.searchQuery = '',
    this.selectedPriority = 'ALL',
    this.selectedTreatmentStatus = 'ALL',
    this.selectedPaymentStatus = 'ALL',
    this.selectedOrderBy = 'priority_desc',
    this.metrics = const {
      'total_patients': 0,
      'pending_reviews': 0,
      'active_treatments': 0,
      'high_priority_cases': 0,
    },
    this.cases = const [],
    this.errorMessage,
  });

  bool get hasActiveFilters =>
      searchQuery.isNotEmpty ||
      selectedPriority != 'ALL' ||
      selectedTreatmentStatus != 'ALL' ||
      selectedPaymentStatus != 'ALL' ||
      selectedOrderBy != 'priority_desc';

  DashboardState copyWith({
    bool? isLoading,
    String? searchQuery,
    String? selectedPriority,
    String? selectedTreatmentStatus,
    String? selectedPaymentStatus,
    String? selectedOrderBy,
    Map<String, dynamic>? metrics,
    List<Map<String, dynamic>>? cases,
    String? errorMessage,
  }) {
    return DashboardState(
      isLoading: isLoading ?? this.isLoading,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedPriority: selectedPriority ?? this.selectedPriority,
      selectedTreatmentStatus: selectedTreatmentStatus ?? this.selectedTreatmentStatus,
      selectedPaymentStatus: selectedPaymentStatus ?? this.selectedPaymentStatus,
      selectedOrderBy: selectedOrderBy ?? this.selectedOrderBy,
      metrics: metrics ?? this.metrics,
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

  Future<void> loadDashboard() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final data = await _repository.getClinicDashboard(
        search: state.searchQuery,
        priority: state.selectedPriority,
        treatmentStatus: state.selectedTreatmentStatus,
        paymentStatus: state.selectedPaymentStatus,
        orderBy: state.selectedOrderBy,
      );

      final metricsData = Map<String, dynamic>.from(data['metrics'] as Map? ?? {});
      final casesRaw = data['cases'] as List? ?? [];
      final casesList = casesRaw.map((e) => Map<String, dynamic>.from(e as Map)).toList();

      state = state.copyWith(
        isLoading: false,
        metrics: metricsData,
        cases: casesList,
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
    state = state.copyWith(searchQuery: query);
    loadDashboard();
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
    state = state.copyWith(
      searchQuery: '',
      selectedPriority: 'ALL',
      selectedTreatmentStatus: 'ALL',
      selectedPaymentStatus: 'ALL',
      selectedOrderBy: 'priority_desc',
    );
    loadDashboard();
  }
}
