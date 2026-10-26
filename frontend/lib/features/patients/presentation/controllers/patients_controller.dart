import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/patients/data/patients_repository.dart';

final patientsRepositoryProvider = Provider<PatientsRepository>((ref) {
  final client = ref.watch(apiClientProvider);
  return PatientsRepository(apiClient: client);
});

class PatientsState {
  final bool isLoading;
  final bool isGenerating;
  final String searchQuery;
  final String selectedFilter;
  final List<Map<String, dynamic>> patients;
  final Map<String, dynamic>? sharedInvitation;
  final Map<String, dynamic>? latestIndividualInvitation;
  final List<Map<String, dynamic>> invitationsHistory;
  final String? errorMessage;

  const PatientsState({
    this.isLoading = false,
    this.isGenerating = false,
    this.searchQuery = '',
    this.selectedFilter = 'ALL',
    this.patients = const [],
    this.sharedInvitation,
    this.latestIndividualInvitation,
    this.invitationsHistory = const [],
    this.errorMessage,
  });

  PatientsState copyWith({
    bool? isLoading,
    bool? isGenerating,
    String? searchQuery,
    String? selectedFilter,
    List<Map<String, dynamic>>? patients,
    Map<String, dynamic>? sharedInvitation,
    Map<String, dynamic>? latestIndividualInvitation,
    List<Map<String, dynamic>>? invitationsHistory,
    String? errorMessage,
  }) {
    return PatientsState(
      isLoading: isLoading ?? this.isLoading,
      isGenerating: isGenerating ?? this.isGenerating,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedFilter: selectedFilter ?? this.selectedFilter,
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

  Future<void> loadDirectory({String? search}) async {
    state = state.copyWith(isLoading: true, errorMessage: null, searchQuery: search ?? '');
    try {
      final list = await _repository.getPatientsDirectory(search: search);
      state = state.copyWith(isLoading: false, patients: list);
    } on DioException catch (e) {
      String msg = 'Error al cargar directorio de pacientes.';
      if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      state = state.copyWith(isLoading: false, errorMessage: msg);
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  Future<void> loadSharedInvitation() async {
    try {
      final shared = await _repository.getSharedInvitation();
      state = state.copyWith(sharedInvitation: shared);
    } catch (_) {}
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

  void setFilter(String filter) {
    state = state.copyWith(selectedFilter: filter);
  }
}
