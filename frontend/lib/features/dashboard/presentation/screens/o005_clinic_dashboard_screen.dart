import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/widgets/dentiscan_avatar.dart';
import 'package:frontend/core/widgets/dentist_bottom_nav_bar.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o014_search_filters_screen.dart';
import 'package:frontend/features/subscriptions/presentation/o005_trial_banner_widget.dart';
import 'package:frontend/features/subscriptions/presentation/controllers/subscription_controller.dart';
import 'package:frontend/features/subscriptions/presentation/widgets/membership_restriction_dialog.dart';
import 'package:frontend/features/radiographs/presentation/screens/o030_upload_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o058_processing_radiograph_screen.dart';
import 'package:frontend/features/radiographs/presentation/screens/o032_ai_panoramic_viewer_screen.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';

/// Pantalla Principal del Dashboard del Odontólogo (O-005 · 1984:49495 / Variante 1984:82357)
class O005ClinicDashboardScreen extends ConsumerStatefulWidget {
  const O005ClinicDashboardScreen({super.key});

  /// O-082: Flag estático para evitar bucle de redirección.
  /// Cuando el usuario navega desde O-082 → Dashboard (consultar historial),
  /// este flag permite acceso en modo solo lectura sin re-redirigir a O-082.
  static bool fromExpiredScreen = false;

  @override
  ConsumerState<O005ClinicDashboardScreen> createState() =>
      _O005ClinicDashboardScreenState();
}

class _O005ClinicDashboardScreenState
    extends ConsumerState<O005ClinicDashboardScreen>
    with WidgetsBindingObserver {
  bool _isSearching = false;
  final _searchController = TextEditingController();
  Timer? _processingPollingTimer;
  int _unreadNotificationsCount = 0;
  final CommunicationRepository _commRepo = CommunicationRepository();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() async {
      ref.read(authControllerProvider.notifier).fetchProfile();
      ref.read(dashboardControllerProvider.notifier).loadDashboard();
      await ref.read(subscriptionControllerProvider.notifier).fetchStatus(force: true);
      if (mounted) {
        final subState = ref.read(subscriptionControllerProvider);
        if (subState.hasData && !subState.isExpired) {
          O005ClinicDashboardScreen.fromExpiredScreen = false;
        }
      }
      _fetchUnreadNotificationsCount();
    });
  }

  Future<void> _fetchUnreadNotificationsCount() async {
    try {
      final res = await _commRepo.getNotifications(unreadOnly: true);
      if (mounted) {
        setState(() {
          _unreadNotificationsCount = res['unread_count'] as int? ?? 0;
        });
      }
    } catch (_) {
      // Ignorar fallo de red silenciosamente
    }
  }

  void _openNotifications() async {
    await context.push('/notifications');
    if (mounted) {
      _fetchUnreadNotificationsCount();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _processingPollingTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(dashboardControllerProvider.notifier).loadDashboard(silent: true);
      _fetchUnreadNotificationsCount();
      // O-082: Verificar si la membresía venció mientras la app estaba en segundo plano
      _checkSubscriptionOnResume();
    }
  }

  /// O-082: Verifica el estado de suscripción al resumir la app
  void _checkSubscriptionOnResume() {
    if (O005ClinicDashboardScreen.fromExpiredScreen) return; // Ya viene de O-082
    final subState = ref.read(subscriptionControllerProvider);
    if (subState.hasData) {
      if (subState.isExpired && mounted) {
        context.go('/subscription/expired', extra: subState.data);
      } else if (!subState.isExpired) {
        O005ClinicDashboardScreen.fromExpiredScreen = false;
      }
      return;
    }
    final authState = ref.read(authControllerProvider);
    final sub = authState.userData?['subscription'] as Map<String, dynamic>?;
    if (sub != null) {
      final isReadOnly = sub['is_read_only'] == true;
      final isActive = sub['is_active'] == true;
      if (isReadOnly || !isActive) {
        if (mounted) {
          context.go('/subscription/expired', extra: sub);
        }
      }
    }
  }

  void _syncBackgroundPolling(List<Map<String, dynamic>> rawCases) {
    final hasProcessing = rawCases.any((c) => (c['clinical_stage'] ?? '') == 'ANALYZING_XRAY_AI');
    if (hasProcessing) {
      if (_processingPollingTimer == null || !_processingPollingTimer!.isActive) {
        _processingPollingTimer = Timer.periodic(const Duration(seconds: 4), (_) {
          if (!mounted) return;
          ref.read(dashboardControllerProvider.notifier).loadDashboard(silent: true);
        });
      }
    } else {
      _processingPollingTimer?.cancel();
      _processingPollingTimer = null;
    }
  }

  void _openFilters() async {
    final dashState = ref.read(dashboardControllerProvider);
    final result = await Navigator.of(context).push<DashboardFilterResult>(
      MaterialPageRoute(
        builder: (ctx) => O014SearchFiltersScreen(
          initialPriority: dashState.selectedPriority,
          initialPlanStates: dashState.selectedPlanStates,
          initialTimeRange: dashState.selectedTimeRange,
        ),
      ),
    );

    if (result != null) {
      ref.read(dashboardControllerProvider.notifier).setAdvancedFilters(
            priority: result.priority,
            planStates: result.planStates,
            timeRange: result.timeRange,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if ((previous?.isAuthenticated ?? false) && !next.isAuthenticated && mounted) {
        try {
          context.go('/');
        } catch (_) {}
      }
    });

    final authState = ref.watch(authControllerProvider);
    final user = authState.userData?['user'];
    final prof = authState.userData?['professional'];
    final dentistPhoto = authState.dentistProfilePhotoUrl ??
        (prof is Map ? prof['profile_photo_url'] as String? : null);
    final clinic = authState.userData?['clinic'];

    final doctorName = prof != null
        ? '${prof['first_name']} ${prof['last_name']}'
        : (user != null ? user['email'].toString().split('@').first : 'Dr. Valentin Paredes');

    final clinicName = clinic != null
        ? clinic['name']
        : 'Consultorio Toñodent';

    final dashState = ref.watch(dashboardControllerProvider);
    final metrics = dashState.metrics;
    final pendingReviews = metrics['pending_reviews'] ?? 0;
    final activeTreatments = metrics['active_treatments'] ?? 0;
    final cases = dashState.cases;
    _syncBackgroundPolling(dashState.rawCases);

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
      body: SafeArea(
        child: Column(
          children: [
            // Top App Bar Header con fidelidad exacta a Figma O-005
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: isDark ? AppColors.figmaDarkCard : Colors.white,
                border: Border(
                  bottom: BorderSide(
                    color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder,
                    width: 1.0,
                  ),
                ),
              ),
              child: Row(
                children: [
                  // Avatar profesional con fotografía o iniciales
                  DentiScanAvatar(
                    photoUrl: dentistPhoto,
                    name: doctorName,
                    initials: doctorName.isNotEmpty ? doctorName[0].toUpperCase() : 'D',
                    radius: 23,
                    backgroundColor: isDark ? AppColors.figmaDarkCardElevated : AppColors.primaryBlueLight,
                    textColor: AppColors.primaryBlue,
                    border: Border.all(
                      color: isDark ? AppColors.figmaDarkBorder : AppColors.primaryBlueBorder,
                      width: 1.5,
                    ),
                    fontSize: 18,
                  ),
                  const SizedBox(width: 12),

                  // Nombre del profesional con punto verde de estado y clínica
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Odontólogo $doctorName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Color(0xFF22C55E),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          clinicName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Acción: Notificaciones (Figma O-005 con indicador dinámico de no leídas)
                  IconButton(
                    key: const Key('o005_notifications_bell_button'),
                    icon: _unreadNotificationsCount > 0
                        ? Badge.count(
                            count: _unreadNotificationsCount,
                            backgroundColor: const Color(0xFFEF4444),
                            textColor: Colors.white,
                            textStyle: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                            child: Icon(
                              Icons.notifications_none_outlined,
                              color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                            ),
                          )
                        : Icon(
                            Icons.notifications_none_outlined,
                            color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                          ),
                    tooltip: 'Notificaciones',
                    onPressed: _openNotifications,
                  ),
                ],
              ),
            ),

            // Contenido deslizable del Dashboard
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await Future.wait([
                    ref.read(dashboardControllerProvider.notifier).loadDashboard(),
                    _fetchUnreadNotificationsCount(),
                    ref.read(subscriptionControllerProvider.notifier).fetchStatus(force: true),
                  ]);
                },
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  children: [
                    // Checkpoint 11 (HU0034, HU0038): Indicador de Días TRIAL
                    O005TrialBannerWidget(
                      subscriptionData: ref.watch(subscriptionControllerProvider).data,
                    ),
                    const SizedBox(height: 8),

                    // Tarjetas de Métricas (Pastel Amber & Pastel Mint según Figma)
                    Row(
                      children: [
                        // Tarjeta 1: Revisiones Pendientes (Pastel Amber)
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFFEF3C7), width: 1.5),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.access_time, size: 18, color: Color(0xFFD97706)),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  '$pendingReviews',
                                  style: const TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontSize: 28,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'REV. PENDIENTES',
                                  style: TextStyle(
                                    color: Color(0xFFB45309),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),

                        // Tarjeta 2: Tratamientos Activos (Pastel Mint)
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFDCFCE7), width: 1.5),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDCFCE7),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.show_chart, size: 18, color: Color(0xFF16A34A)),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  '$activeTreatments',
                                  style: const TextStyle(
                                    color: Color(0xFF0F172A),
                                    fontSize: 28,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'TRA. ACTIVOS',
                                  style: TextStyle(
                                    color: Color(0xFF15803D),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Encabezado: Casos Entrantes + Iconos Buscar/Filtrar
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Casos Entrantes',
                          style: TextStyle(
                            color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                _isSearching ? Icons.close : Icons.search,
                                size: 20,
                                color: AppColors.lightTextSecondary,
                              ),
                              tooltip: 'Buscar caso',
                              onPressed: () {
                                setState(() {
                                  _isSearching = !_isSearching;
                                  if (!_isSearching) {
                                    _searchController.clear();
                                    ref.read(dashboardControllerProvider.notifier).setSearch('');
                                  }
                                });
                              },
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.tune,
                                size: 20,
                                color: dashState.hasActiveFilters
                                    ? AppColors.primaryBlue
                                    : AppColors.lightTextSecondary,
                              ),
                              tooltip: 'Filtrar casos',
                              onPressed: _openFilters,
                            ),
                          ],
                        ),
                      ],
                    ),

                    // Barra de búsqueda desplegable
                    if (_isSearching) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _searchController,
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: 'Buscar paciente por nombre...',
                          hintStyle: const TextStyle(fontSize: 14, color: AppColors.lightTextMuted),
                          prefixIcon: const Icon(Icons.search, size: 20, color: AppColors.lightTextSecondary),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    ref.read(dashboardControllerProvider.notifier).setSearch('');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppColors.lightBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppColors.lightBorder),
                          ),
                        ),
                        onChanged: (val) {
                          ref.read(dashboardControllerProvider.notifier).setSearch(val);
                        },
                      ),
                    ],

                    // Banner de filtros activos (HU0051 CA4)
                    if (dashState.hasActiveFilters) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlueLight,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.primaryBlueBorder),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.filter_alt, size: 16, color: AppColors.primaryBlue),
                                const SizedBox(width: 6),
                                Text(
                                  dashState.activeFiltersCount > 0
                                      ? 'Filtros activos (${dashState.activeFiltersCount})'
                                      : 'Filtros activos aplicados',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryBlue,
                                  ),
                                ),
                              ],
                            ),
                            InkWell(
                              onTap: () {
                                ref.read(dashboardControllerProvider.notifier).clearFilters();
                                _searchController.clear();
                                setState(() => _isSearching = false);
                              },
                              child: const Text(
                                'Limpiar filtros',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryBlue,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),

                    // Listado de casos / Carga / Estados vacíos
                    if (dashState.isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: CircularProgressIndicator(color: AppColors.primaryBlue),
                        ),
                      )
                    else if (cases.isEmpty)
                      _buildEmptyState(context, dashState.hasActiveFilters)
                    else
                      ...cases.map((patientCase) => _buildCaseCard(context, patientCase)),

                    const SizedBox(height: 80),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),

      // Botón flotante coral/rosa fiel a Figma EXPORTACIONES
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: Container(
        height: 50,
        margin: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(25),
          gradient: const LinearGradient(
            colors: [Color(0xFFFF5B79), Color(0xFFFF4D6D)],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFFF4D6D).withValues(alpha: 0.35),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ElevatedButton.icon(
          key: const Key('dashboard_upload_panoramic_btn'),
          onPressed: () {
            if (_isUploadBlockedByExpiredMembership()) {
              return;
            }
            context.push('/radiographs/upload').then((_) {
              ref.read(dashboardControllerProvider.notifier).loadDashboard();
            });
          },
          icon: const Icon(Icons.add, color: Colors.white, size: 20),
          label: const Text(
            'Subir Radiografía Panorámica',
            style: TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.transparent,
            shadowColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
          ),
        ),
      ),

      // Barra de navegación inferior persistente de 5 módulos (Figma O-005)
      bottomNavigationBar: const DentistBottomNavBar(currentIndex: 0),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool hasActiveFilters) {
    if (hasActiveFilters) {
      // HU0050 CA4: Estado vacío cuando un filtro no tiene coincidencias
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.lightBorder),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                color: AppColors.warningAmberLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.filter_list_off,
                size: 28,
                color: AppColors.warningAmberDark,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'No se encontraron casos clínicos',
              style: TextStyle(
                color: AppColors.lightTextPrimary,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Ningún paciente coincide con los filtros aplicados. Puedes restablecerlos para ver todos tus pacientes.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.lightTextSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                ref.read(dashboardControllerProvider.notifier).clearFilters();
                _searchController.clear();
                setState(() => _isSearching = false);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryBlue,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Limpiar filtros', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      );
    }

    // Estado vacío inicial sin pacientes registrados
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lightBorder),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.primaryBlueLight,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.primaryBlueBorder),
            ),
            child: const Icon(
              Icons.people_alt_outlined,
              size: 32,
              color: AppColors.primaryBlue,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Sin casos clínicos registrados',
            style: TextStyle(
              color: AppColors.lightTextPrimary,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tu clínica está activa. Vincula a tus pacientes compartiendo el código permanente de tu clínica o generando una invitación individual.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.lightTextSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () => context.push('/patients'),
            icon: const Icon(Icons.person_add_alt, size: 18, color: Colors.white),
            label: const Text('Directorio de Pacientes', style: TextStyle(color: Colors.white)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  bool _isUploadBlockedByExpiredMembership() {
    final subState = ref.read(subscriptionControllerProvider);
    if (subState.isExpired) {
      showMembershipRestrictionDialog(
        context,
        operationName: 'Subir nueva radiografía y análisis de IA',
        subscriptionData: subState.data,
      );
      return true;
    }
    return false;
  }

  void _handleStageTap(BuildContext context, Map<String, dynamic> patientCase) {
    final caseId = patientCase['id']?.toString() ?? '';
    final name = patientCase['full_name']?.toString() ?? 'Paciente';
    final stage = patientCase['clinical_stage']?.toString() ?? '';
    final radId = patientCase['radiograph_id']?.toString();
    final imgUrl = patientCase['image_url']?.toString() ?? '';
    final evalId = patientCase['evaluation_id']?.toString();
    final orderId = patientCase['order_id']?.toString();
    final budgetId = patientCase['budget_id']?.toString();

    switch (stage) {
      case 'PRE_EVALUATED_AI':
        // Abre O-033 · Evaluación Preliminar IA
        if (evalId != null && evalId.isNotEmpty) {
          context.push('/patients/$caseId/evaluations/$evalId');
        } else {
          context.push('/patients/$caseId');
        }
        break;

      case 'XRAY_ORDER_SENT':
        // Abre Chat enfocando la orden emitida
        context.push(
          '/chat/$caseId',
          extra: {
            'patient_name': name,
            'order_id': orderId,
            'returnToDashboardOnBack': true,
          },
        );
        break;

      case 'XRAY_PENDING':
        if (_isUploadBlockedByExpiredMembership()) break;
        // Abre O-007 · Subir Radiografía con paciente preseleccionado
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (ctx) => O030UploadRadiographScreen(
              patientId: caseId,
              patientName: name,
            ),
          ),
        ).then((_) {
          ref.read(dashboardControllerProvider.notifier).loadDashboard();
        });
        break;

      case 'ANALYZING_XRAY_AI':
        // Abre O-058 · Procesando Radiografía en tiempo real
        if (radId != null && radId.isNotEmpty) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (ctx) => O058ProcessingRadiographScreen(
                radiographId: radId,
                patientId: caseId,
                patientName: name,
                imageUrl: imgUrl,
              ),
            ),
          ).then((_) {
            ref.read(dashboardControllerProvider.notifier).loadDashboard();
          });
        } else {
          context.push('/patients/$caseId');
        }
        break;

      case 'DIAGNOSIS_CONFIRMATION':
        // Abre O-006 · Visor de Hallazgos IA
        if (radId != null && radId.isNotEmpty) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (ctx) => O032AiPanoramicViewerScreen(
                radiographId: radId,
                patientId: caseId,
                patientName: name,
                imageUrl: imgUrl,
              ),
            ),
          ).then((_) {
            ref.read(dashboardControllerProvider.notifier).loadDashboard();
          });
        } else {
          context.push('/patients/$caseId');
        }
        break;

      case 'TREATMENT_PLAN_SENT':
        // Abre Chat con la tarjeta del presupuesto
        context.push(
          '/chat/$caseId',
          extra: {
            'patient_name': name,
            'budget_id': budgetId,
            'returnToDashboardOnBack': true,
          },
        );
        break;

      case 'TREATMENT_ACCEPTED':
        // Abre Modelo Dental 3D Evolutivo
        context.push('/patients/$caseId/3d-model');
        break;

      case 'ANALYSIS_FAILED':
        // Abre O-058 para reintentar o inspeccionar el fallo
        if (radId != null && radId.isNotEmpty) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (ctx) => O058ProcessingRadiographScreen(
                radiographId: radId,
                patientId: caseId,
                patientName: name,
                imageUrl: imgUrl,
              ),
            ),
          ).then((_) {
            ref.read(dashboardControllerProvider.notifier).loadDashboard();
          });
        } else {
          context.push('/patients/$caseId');
        }
        break;

      case 'NO_ACTIVE_PROCESS':
      default:
        // Abre Perfil Clínico O-022
        context.push('/patients/$caseId');
        break;
    }
  }

  Widget _buildCaseCard(BuildContext context, Map<String, dynamic> patientCase) {
    final name = patientCase['full_name']?.toString() ?? 'Paciente';
    final caseId = patientCase['id']?.toString() ?? '';
    final idShort = caseId.isNotEmpty ? caseId.split('-').first.toUpperCase() : '4092';
    final formattedActivity = patientCase['formatted_activity']?.toString() ?? '#$idShort · Hoy, 09:30 AM';

    // Riesgo clínico objetivo (preservado para trazabilidad en expediente y datos)
    final riskLevel = (patientCase['risk_level']?.toString() ?? 'NO_DETERMINADO').toUpperCase();
    final _ = patientCase['risk_label']?.toString() ??
        (riskLevel == 'ALTO'
            ? 'ALTO RIESGO'
            : riskLevel == 'MODERADO'
                ? 'MODERADO RIESGO'
                : riskLevel == 'BAJO'
                    ? 'BAJO RIESGO'
                    : 'Riesgo no determinado');

    // Etapa clínica obligatoria
    final stage = patientCase['clinical_stage']?.toString() ?? 'NO_ACTIVE_PROCESS';
    final stageLabel = patientCase['clinical_stage_label']?.toString() ??
        patientCase['treatment_status_label']?.toString() ??
        'Sin proceso clínico activo';

    // Prioridad Operativa (Figma O-005 / O-014) - Única fuente de verdad:
    // ALTA: Confirmación de Diagnóstico -> 'PRIORIDAD ALTA' (Fondo rojo claro, texto rojo oscuro)
    // MEDIA: Radiografía Pendiente, Pre-evaluado por IA -> 'PRIORIDAD MEDIA' (Fondo naranja claro, texto naranja oscuro)
    // BAJA: Orden Enviada, Analizando Radiografía, Plan Enviado, Tratamiento Aceptado, Sin proceso activo -> 'PRIORIDAD BAJA' (Fondo verde claro, texto verde oscuro)
    final opPriorityRaw = patientCase['operational_priority']?.toString();
    final String opPriority;
    if (opPriorityRaw != null &&
        opPriorityRaw.isNotEmpty &&
        opPriorityRaw != 'NORMAL' &&
        opPriorityRaw != 'null') {
      opPriority = opPriorityRaw.toUpperCase();
    } else {
      if (stage == 'DIAGNOSIS_CONFIRMATION') {
        opPriority = 'HIGH';
      } else if (stage == 'XRAY_PENDING' || stage == 'PRE_EVALUATED_AI') {
        opPriority = 'MEDIUM';
      } else {
        opPriority = 'LOW_STABLE';
      }
    }

    final String opPriorityLabel;
    if (opPriority == 'HIGH') {
      opPriorityLabel = 'PRIORIDAD ALTA';
    } else if (opPriority == 'MEDIUM') {
      opPriorityLabel = 'PRIORIDAD MEDIA';
    } else {
      opPriorityLabel = 'PRIORIDAD BAJA';
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Colores del Badge de Prioridad Operativa (Figma O-005 exacto)
    Color priorityBg;
    Color priorityTextColor;
    if (opPriority == 'HIGH') {
      priorityBg = isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2);
      priorityTextColor = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
    } else if (opPriority == 'MEDIUM') {
      priorityBg = isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7);
      priorityTextColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    } else {
      priorityBg = isDark ? const Color(0xFF064E3B) : const Color(0xFFDCFCE7);
      priorityTextColor = isDark ? const Color(0xFF34D399) : const Color(0xFF16A34A);
    }

    // Color del dot y estilo de la etapa clínica
    Color stageDotColor;
    Color stageBadgeBg;
    Color stageTextColor;
    IconData stageActionIcon;

    switch (stage) {
      case 'TREATMENT_ACCEPTED':
        stageDotColor = const Color(0xFF10B981);
        stageBadgeBg = isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5);
        stageTextColor = isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
        stageActionIcon = Icons.view_in_ar;
        break;

      case 'ANALYZING_XRAY_AI':
        stageDotColor = const Color(0xFF0284C7);
        stageBadgeBg = isDark ? const Color(0xFF0C4A6E) : const Color(0xFFE0F2FE);
        stageTextColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
        stageActionIcon = Icons.hourglass_top_rounded;
        break;

      case 'DIAGNOSIS_CONFIRMATION':
        stageDotColor = const Color(0xFF2563EB);
        stageBadgeBg = isDark ? const Color(0xFF1E1B4B) : const Color(0xFFEFF6FF);
        stageTextColor = isDark ? const Color(0xFF818CF8) : const Color(0xFF2563EB);
        stageActionIcon = Icons.auto_awesome;
        break;

      case 'TREATMENT_PLAN_SENT':
        stageDotColor = const Color(0xFF0284C7);
        stageBadgeBg = isDark ? const Color(0xFF0C4A6E) : const Color(0xFFF0F9FF);
        stageTextColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
        stageActionIcon = Icons.send_rounded;
        break;

      case 'XRAY_PENDING':
        stageDotColor = const Color(0xFFEA580C);
        stageBadgeBg = isDark ? const Color(0xFF431407) : const Color(0xFFFFEDD5);
        stageTextColor = isDark ? const Color(0xFFFB923C) : const Color(0xFFEA580C);
        stageActionIcon = Icons.upload_file_rounded;
        break;

      case 'XRAY_ORDER_SENT':
        stageDotColor = const Color(0xFFD97706);
        stageBadgeBg = isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7);
        stageTextColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
        stageActionIcon = Icons.receipt_long_rounded;
        break;

      case 'PRE_EVALUATED_AI':
        stageDotColor = const Color(0xFF8B5CF6);
        stageBadgeBg = isDark ? const Color(0xFF2E1065) : const Color(0xFFF5F3FF);
        stageTextColor = isDark ? const Color(0xFFA78BFA) : const Color(0xFF7C3AED);
        stageActionIcon = Icons.camera_alt_outlined;
        break;

      case 'ANALYSIS_FAILED':
        stageDotColor = const Color(0xFFEF4444);
        stageBadgeBg = isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2);
        stageTextColor = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
        stageActionIcon = Icons.error_outline_rounded;
        break;

      case 'NO_ACTIVE_PROCESS':
      default:
        stageDotColor = const Color(0xFF94A3B8);
        stageBadgeBg = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);
        stageTextColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        stageActionIcon = Icons.folder_open_rounded;
        break;
    }

    final initials = name.trim().isNotEmpty
        ? name.trim().split(' ').map((p) => p.isNotEmpty ? p[0] : '').take(2).join().toUpperCase()
        : 'P';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.figmaDarkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            if (caseId.isNotEmpty) {
              context.push('/patients/$caseId');
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fila Superior: Avatar + Info (Nombre & ID/Fecha) + Badge de Riesgo Clínico
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DentiScanAvatar(
                      photoUrl: patientCase['profile_photo_url'] as String?,
                      name: name,
                      initials: initials,
                      radius: 20,
                      backgroundColor: isDark ? AppColors.figmaDarkCardElevated : const Color(0xFFEFF6FF),
                      textColor: isDark ? AppColors.figmaCyanAccent : const Color(0xFF2563EB),
                      fontSize: 13,
                    ),
                    const SizedBox(width: 12),

                    // Nombre y Subtítulo (#ID · Fecha)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            formattedActivity.startsWith('#') ? formattedActivity : '#$idShort · $formattedActivity',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Badge de Prioridad Operativa (Figma O-005)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: priorityBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        opPriorityLabel,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: priorityTextColor,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Fila Inferior: Etapa clínica interactiva (pulsable) + Enlace "Ver Perfil >"
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Badge Interactivo de Etapa Clínica
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _handleStageTap(context, patientCase),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: stageBadgeBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: stageDotColor.withValues(alpha: 0.25),
                              width: 1.0,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: stageDotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  stageLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: stageTextColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                stageActionIcon,
                                size: 14,
                                color: stageTextColor,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Enlace "Ver Perfil >"
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        if (caseId.isNotEmpty) {
                          context.push('/patients/$caseId');
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Row(
                          children: [
                            Text(
                              'Ver Perfil',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right,
                              size: 16,
                              color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
