import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/storage/token_storage.dart';
import '../../data/subscription_repository.dart';

/// Modelo de estado inmutable para la suscripción profesional.
/// Representa la única fuente de verdad en el cliente móvil.
class SubscriptionState {
  final bool isLoading;
  final String? errorMessage;
  final Map<String, dynamic>? data;
  final DateTime? lastFetched;

  const SubscriptionState({
    this.isLoading = false,
    this.errorMessage,
    this.data,
    this.lastFetched,
  });

  bool get hasData => data != null;
  String get status => (data?['status'] ?? '').toString().toUpperCase();
  bool get isReadOnly => data?['is_read_only'] == true;
  bool get isExpired => isReadOnly || status == 'EXPIRED';
  bool get isActive => data?['is_active'] == true;
  Map<String, dynamic>? get plan => data?['plan'] as Map<String, dynamic>?;
  String get planCode => (plan?['code'] ?? '').toString().toUpperCase();
  bool get isTrial => data?['is_trial'] == true || planCode == 'TRIAL';
  bool get isCancelled => data?['is_cancelled'] == true || status == 'CANCELLED';
  int get daysRemaining => data?['days_remaining'] as int? ?? 0;
  int get monthsRemaining => data?['months_remaining'] as int? ?? 0;
  String? get endDateStr => data?['end_date'] as String?;

  DateTime? get endDate {
    if (endDateStr == null) return null;
    return DateTime.tryParse(endDateStr!)?.toLocal();
  }

  String get planName {
    final name = plan?['name'] as String?;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    if (isTrial) return 'Periodo de Prueba Profesional';
    return 'Plan Profesional';
  }

  SubscriptionState copyWith({
    bool? isLoading,
    String? errorMessage,
    Map<String, dynamic>? data,
    DateTime? lastFetched,
  }) {
    return SubscriptionState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
      data: data ?? this.data,
      lastFetched: lastFetched ?? this.lastFetched,
    );
  }
}

/// Notificador y proveedor global Riverpod para la membresía profesional.
final subscriptionControllerProvider =
    NotifierProvider<SubscriptionNotifier, SubscriptionState>(
  SubscriptionNotifier.new,
);

class SubscriptionNotifier extends Notifier<SubscriptionState> {
  final SubscriptionRepository _repository = SubscriptionRepository();
  final TokenStorage _tokenStorage = TokenStorage();
  int _operationId = 0;
  bool _inFlight = false;

  @override
  SubscriptionState build() {
    return const SubscriptionState();
  }

  /// Actualiza inmediatamente el estado a partir de una carga útil ya obtenida
  /// (por ejemplo, desde el endpoint de login o /me).
  void setSubscriptionData(Map<String, dynamic> rawSub, {String? userId}) {
    state = SubscriptionState(
      isLoading: false,
      data: Map<String, dynamic>.from(rawSub),
      lastFetched: DateTime.now(),
      errorMessage: null,
    );
    if (userId != null && userId.trim().isNotEmpty) {
      _tokenStorage.saveCachedSubscription(userId.trim(), rawSub);
    }
  }

  /// Consulta el estado real de suscripción desde el backend.
  /// Implementa deduplicación de peticiones concurrentes y protección de condiciones de carrera.
  Future<void> fetchStatus({bool force = false, String? userId}) async {
    // Si ya hay datos frescos obtenidos hace menos de 10 segundos y no es forzado, evitar petición
    if (!force && state.hasData && state.lastFetched != null) {
      final elapsed = DateTime.now().difference(state.lastFetched!);
      if (elapsed.inSeconds < 10) return;
    }

    if (_inFlight && !force) return;

    final currentOp = ++_operationId;
    _inFlight = true;

    // Solo mostrar estado de carga si no hay datos previos
    if (!state.hasData) {
      state = state.copyWith(isLoading: true, errorMessage: null);
    }

    try {
      final res = await _repository.getStatus();
      if (currentOp != _operationId) return; // Evitar carrera con petición posterior

      state = SubscriptionState(
        isLoading: false,
        data: res,
        lastFetched: DateTime.now(),
        errorMessage: null,
      );

      final uid = userId ?? (await _tokenStorage.getUserId());
      if (uid != null && uid.trim().isNotEmpty) {
        await _tokenStorage.saveCachedSubscription(uid.trim(), res);
      }
    } catch (e) {
      if (currentOp != _operationId) return;

      // REGLA DE SEGURIDAD PO: Si falla la red, intentar usar último caché válido del usuario.
      // NUNCA conceder acceso con un fallback ficticio de 180 días activos.
      final uid = userId ?? (await _tokenStorage.getUserId());
      Map<String, dynamic>? cached;
      if (uid != null && uid.trim().isNotEmpty) {
        cached = await _tokenStorage.getCachedSubscription(uid.trim());
      }

      if (cached != null && cached.isNotEmpty) {
        state = state.copyWith(
          isLoading: false,
          data: cached,
          errorMessage: null,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e
              .toString()
              .replaceAll('Exception: ', '')
              .replaceAll('DioException', 'Error de conexión'),
        );
      }
    } finally {
      _inFlight = false;
    }
  }

  /// Marca inmediatamente la cuenta como vencida/solo lectura al detectarse
  /// un error HTTP 403 de membresía vencida en cualquier endpoint.
  void markAsExpired({String? reason}) {
    if (state.hasData) {
      final updated = Map<String, dynamic>.from(state.data!);
      updated['status'] = 'EXPIRED';
      updated['is_active'] = false;
      updated['is_read_only'] = true;
      updated['days_remaining'] = 0;
      state = state.copyWith(data: updated);
    } else {
      state = const SubscriptionState(
        isLoading: false,
        data: {
          'status': 'EXPIRED',
          'is_active': false,
          'is_read_only': true,
          'days_remaining': 0,
        },
      );
    }
  }

  /// Limpia el estado de membresía al cerrar sesión.
  Future<bool> reconcileAndRefresh({String? userId}) async {
    try {
      final res = await _repository.reconcileSubscription();
      final rawSub = res['subscription'];
      if (rawSub is Map<String, dynamic>) {
        setSubscriptionData(rawSub, userId: userId);
      } else if (rawSub is Map) {
        setSubscriptionData(Map<String, dynamic>.from(rawSub), userId: userId);
      } else if (res['status'] != null) {
        setSubscriptionData(res, userId: userId);
      }
    } catch (_) {}
    return state.isActive && !state.isExpired;
  }

  void reset() {
    _operationId++;
    _inFlight = false;
    state = const SubscriptionState();
  }
}
