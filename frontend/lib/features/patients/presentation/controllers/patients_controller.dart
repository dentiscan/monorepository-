import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/patients/data/models/patient_filter_model.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';

final patientsRepositoryProvider = Provider<PatientsRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return PatientsRepository(apiClient: client);
});

class PatientsState {
  final bool isLoading;
  final bool isGenerating;
  final bool isSharedLoading;
  final String? sharedError;
  final String searchQuery;
  final String selectedFilter;
  final PatientFilterCriteria filterCriteria;
  final List<Map<String, dynamic>> patients;
  final Map<String, dynamic>? sharedInvitation;
  final Map<String, dynamic>? latestIndividualInvitation;
  final List<Map<String, dynamic>> invitationsHistory;
  final String? errorMessage;

  const PatientsState({
    this.isLoading = false,
    this.isGenerating = false,
    this.isSharedLoading = false,
    this.sharedError,
    this.searchQuery = '',
    this.selectedFilter = 'ALL',
    this.filterCriteria = PatientFilterCriteria.empty,
    this.patients = const [],
    this.sharedInvitation,
    this.latestIndividualInvitation,
    this.invitationsHistory = const [],
    this.errorMessage,
  });

  PatientsState copyWith({
    bool? isLoading,
    bool? isGenerating,
    bool? isSharedLoading,
    String? sharedError,
    String? searchQuery,
    String? selectedFilter,
    PatientFilterCriteria? filterCriteria,
    List<Map<String, dynamic>>? patients,
    Map<String, dynamic>? sharedInvitation,
    Map<String, dynamic>? latestIndividualInvitation,
    List<Map<String, dynamic>>? invitationsHistory,
    String? errorMessage,
  }) {
    return PatientsState(
      isLoading: isLoading ?? this.isLoading,
      isGenerating: isGenerating ?? this.isGenerating,
      isSharedLoading: isSharedLoading ?? this.isSharedLoading,
      sharedError: sharedError ?? this.sharedError,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedFilter: selectedFilter ?? this.selectedFilter,
      filterCriteria: filterCriteria ?? this.filterCriteria,
      patients: patients ?? this.patients,
      sharedInvitation: sharedInvitation ?? this.sharedInvitation,
      latestIndividualInvitation: latestIndividualInvitation ?? this.latestIndividualInvitation,
      invitationsHistory: invitationsHistory ?? this.invitationsHistory,
      errorMessage: errorMessage,
    );
  }
}

final patientsControllerProvider =
    NotifierProvider<PatientsController, PatientsState>(PatientsController.new);

class PatientsController extends Notifier<PatientsState> {
  PatientsRepository get _repository => ref.read(patientsRepositoryProvider);

  @override
  PatientsState build() {
    return const PatientsState();
  }

  Future<void> loadDirectory({
    String? search,
    PatientFilterCriteria? criteria,
  }) async {
    final effectiveSearch = search ?? state.searchQuery;
    final effectiveCriteria = criteria ?? state.filterCriteria;

    state = state.copyWith(
      isLoading: true,
      errorMessage: null,
      searchQuery: effectiveSearch,
      filterCriteria: effectiveCriteria,
    );

    try {
      final list = await _repository.getPatientsDirectory(
        search: effectiveSearch,
        priority: effectiveCriteria.priority != 'ALL' ? effectiveCriteria.priority : null,
        treatmentStatus: effectiveCriteria.treatmentStatus != 'ALL'
            ? effectiveCriteria.treatmentStatus
            : null,
        paymentStatus: effectiveCriteria.paymentStatus != 'ALL'
            ? effectiveCriteria.paymentStatus
            : null,
      );

      // Filtrado exhaustivo y verificación en cliente (O-017 / O-120 / O-121)
      final filteredList = list.where((p) {
        // 1. Búsqueda reactiva por texto (nombre, apellido, teléfono o email)
        if (effectiveSearch.trim().isNotEmpty) {
          final query = effectiveSearch.trim().toLowerCase();
          final fullName = (p['full_name']?.toString() ?? '').toLowerCase();
          final phone = (p['phone']?.toString() ?? '').toLowerCase();
          final email = (p['email']?.toString() ?? '').toLowerCase();
          if (!fullName.contains(query) && !phone.contains(query) && !email.contains(query)) {
            return false;
          }
        }

        // 2. Filtro de Estado de Tratamiento
        if (effectiveCriteria.treatmentStatus != 'ALL') {
          final st = (p['treatment_status']?.toString() ?? '').toUpperCase();
          if (effectiveCriteria.treatmentStatus == 'EN_TRATAMIENTO' && st != 'EN_TRATAMIENTO') {
            return false;
          }
          if (effectiveCriteria.treatmentStatus == 'REQUIERE_RADIOGRAFIA' &&
              st != 'REQUIERE_RADIOGRAFIA' &&
              st != 'REQUIERE_RAYOS_X') {
            return false;
          }
          if (effectiveCriteria.treatmentStatus == 'COMPLETADO' &&
              st != 'COMPLETADO' &&
              st != 'FINALIZADO') {
            return false;
          }
          if (effectiveCriteria.treatmentStatus == 'INACTIVO' && st != 'INACTIVO') {
            return false;
          }
        }

        // 3. Filtro de Prioridad (habilitado en Tratamiento en Curso)
        if (effectiveCriteria.priority != 'ALL' && effectiveCriteria.areUrgencyFiltersApplicable) {
          final prio = (p['priority']?.toString() ?? '').toUpperCase();
          if (effectiveCriteria.priority == 'ALTA' && prio != 'ALTA') return false;
          if (effectiveCriteria.priority == 'MEDIA' && prio != 'MEDIA') return false;
          if (effectiveCriteria.priority == 'NORMAL' && prio != 'NORMAL') return false;
          if (effectiveCriteria.priority == 'BAJA' && prio != 'BAJA') return false;
        }

        // 4. Filtro de Severidad (habilitado en Tratamiento en Curso)
        if (effectiveCriteria.severity != 'ALL' && effectiveCriteria.areUrgencyFiltersApplicable) {
          final sev = (p['severity']?.toString() ?? p['caries_severity']?.toString() ?? '').toUpperCase();
          if (effectiveCriteria.severity == 'NO_CLASIFICADA') {
            if (sev.isNotEmpty && sev != 'NO_CLASIFICADA' && sev != 'SIN_EVALUACION') {
              return false;
            }
          } else {
            final target = effectiveCriteria.severity.toUpperCase();
            if (sev != target && !sev.startsWith(target) && sev != '${target}_INICIAL' &&
                sev != '${target}_MODERADA' && sev != '${target}_AVANZADA') {
              return false;
            }
          }
        }

        // 5. Filtro de Estado de Cuenta
        if (effectiveCriteria.paymentStatus != 'ALL') {
          final pay = (p['payment_status']?.toString() ?? '').toUpperCase();
          if (effectiveCriteria.paymentStatus == 'DEUDA') {
            if (pay != 'DEUDA' && pay != 'PENDIENTE' && pay != 'PENDIENTE_PAGO') return false;
          }
          if (effectiveCriteria.paymentStatus == 'AL_DIA') {
            if (pay != 'AL_DIA' && pay != 'PAGADO') return false;
          }
        }

        // 6. Filtro de Última Visita con fechas reales clínicas (Figma O-017)
        if (effectiveCriteria.lastVisit != 'ALL') {
          final dateStr = p['last_visit']?.toString();
          if (dateStr == null || dateStr.trim().isEmpty) {
            return false;
          }
          try {
            final date = DateTime.parse(dateStr);
            final now = DateTime.now();
            final diffDays = now.difference(date).inDays;

            switch (effectiveCriteria.lastVisit) {
              case 'LAST_MONTH':
                // Último mes (0 a 30 días)
                if (diffDays < 0 || diffDays > 30) return false;
                break;
              case 'LAST_3_MONTHS':
                // Últimos 3 meses (0 a 90 días)
                if (diffDays < 0 || diffDays > 90) return false;
                break;
              case 'LAST_6_MONTHS':
                // Últimos 6 meses (0 a 180 días)
                if (diffDays < 0 || diffDays > 180) return false;
                break;
              case 'MORE_THAN_YEAR':
                // Más de 1 año (> 365 días)
                if (diffDays <= 365) return false;
                break;
            }
          } catch (_) {
            return false;
          }
        }

        return true;
      }).toList();

      state = state.copyWith(isLoading: false, patients: filteredList);
    } on DioException catch (e) {
      debugPrint('[PATIENTS_CONTROLLER] DioException: ${e.response?.statusCode} - ${e.response?.data}');
      String msg = 'Error al cargar directorio de pacientes.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(isLoading: false, errorMessage: msg);
    } catch (e, st) {
      debugPrint('[PATIENTS_CONTROLLER] Exception: $e\n$st');
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  void setFilterCriteria(PatientFilterCriteria criteria) {
    loadDirectory(criteria: criteria);
  }

  void removeFilter(FilterType type) {
    PatientFilterCriteria newCriteria;
    switch (type) {
      case FilterType.treatmentStatus:
        newCriteria = state.filterCriteria.copyWith(treatmentStatus: 'ALL');
        break;
      case FilterType.priority:
        newCriteria = state.filterCriteria.copyWith(priority: 'ALL');
        break;
      case FilterType.severity:
        newCriteria = state.filterCriteria.copyWith(severity: 'ALL');
        break;
      case FilterType.lastVisit:
        newCriteria = state.filterCriteria.copyWith(lastVisit: 'ALL');
        break;
      case FilterType.paymentStatus:
        newCriteria = state.filterCriteria.copyWith(paymentStatus: 'ALL');
        break;
    }
    loadDirectory(criteria: newCriteria);
  }

  void clearFilters() {
    loadDirectory(criteria: PatientFilterCriteria.empty);
  }

  void setSearch(String query) {
    loadDirectory(search: query);
  }

  Future<void> loadSharedInvitation() async {
    state = state.copyWith(isSharedLoading: true, sharedError: null);
    try {
      final shared = await _repository.getSharedInvitation();
      state = state.copyWith(
        isSharedLoading: false,
        sharedInvitation: shared,
        sharedError: null,
      );
    } on DioException catch (e) {
      String msg = 'Error al verificar suscripción.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(
        isSharedLoading: false,
        sharedError: msg,
      );
    } catch (e) {
      state = state.copyWith(
        isSharedLoading: false,
        sharedError: e.toString(),
      );
    }
  }

  Future<bool> createIndividualInvitation(String? patientName) async {
    state = state.copyWith(isGenerating: true, errorMessage: null);
    try {
      final inv = await _repository.createIndividualInvitation(patientName: patientName);
      state = state.copyWith(
        isGenerating: false,
        latestIndividualInvitation: inv,
      );
      await loadHistory();
      return true;
    } on DioException catch (e) {
      String msg = 'Error al generar invitación individual.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(isGenerating: false, errorMessage: msg);
      return false;
    } catch (e) {
      state = state.copyWith(isGenerating: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> loadHistory() async {
    try {
      final history = await _repository.getInvitationsHistory();
      state = state.copyWith(invitationsHistory: history);
    } catch (_) {}
  }

  void setLatestIndividualInvitation(Map<String, dynamic> invitation) {
    state = state.copyWith(latestIndividualInvitation: invitation);
  }

  void setFilter(String filter) {
    state = state.copyWith(selectedFilter: filter);
  }
}
