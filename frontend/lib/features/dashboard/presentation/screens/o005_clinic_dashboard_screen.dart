import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/widgets/dentist_bottom_nav_bar.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/presentation/controllers/dashboard_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o017_dashboard_filters_modal.dart';
import 'package:frontend/features/subscriptions/presentation/o005_trial_banner_widget.dart';

/// Pantalla Principal del Dashboard del Odontólogo (O-005 · 1984:49495 / Variante 1984:82357)
class O005ClinicDashboardScreen extends ConsumerStatefulWidget {
  const O005ClinicDashboardScreen({super.key});

  @override
  ConsumerState<O005ClinicDashboardScreen> createState() =>
      _O005ClinicDashboardScreenState();
}

class _O005ClinicDashboardScreenState
    extends ConsumerState<O005ClinicDashboardScreen> {
  bool _isSearching = false;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(authControllerProvider.notifier).fetchProfile();
      ref.read(dashboardControllerProvider.notifier).loadDashboard();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _handleLogout() async {
    await ref.read(authControllerProvider.notifier).logout();
    if (mounted) {
      context.go('/');
    }
  }

  void _openFilters() {
    final dashState = ref.read(dashboardControllerProvider);
    O017DashboardFiltersModal.show(
      context,
      currentPriority: dashState.selectedPriority,
      currentTreatmentStatus: dashState.selectedTreatmentStatus,
      currentPaymentStatus: dashState.selectedPaymentStatus,
      currentOrderBy: dashState.selectedOrderBy,
      onApply: ({
        required String priority,
        required String treatmentStatus,
        required String paymentStatus,
        required String orderBy,
      }) {
        ref.read(dashboardControllerProvider.notifier).setFilters(
              priority: priority,
              treatmentStatus: treatmentStatus,
              paymentStatus: paymentStatus,
              orderBy: orderBy,
            );
      },
      onReset: () {
        ref.read(dashboardControllerProvider.notifier).clearFilters();
        _searchController.clear();
        setState(() => _isSearching = false);
      },
    );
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

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      body: SafeArea(
        child: Column(
          children: [
            // Top App Bar Header con fidelidad exacta a Figma O-005
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              color: Colors.white,
              child: Row(
                children: [
                  // Avatar profesional con iniciales
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlueLight,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.primaryBlueBorder, width: 1.5),
                    ),
                    child: Center(
                      child: Text(
                        doctorName.isNotEmpty ? doctorName[0].toUpperCase() : 'D',
                        style: const TextStyle(
                          color: AppColors.primaryBlue,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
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
                                style: const TextStyle(
                                  color: AppColors.lightTextPrimary,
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
                          style: const TextStyle(
                            color: AppColors.lightTextSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Acciones: Notificaciones (Figma) y Cerrar Sesión (HU0041)
                  IconButton(
                    icon: const Icon(Icons.notifications_none_outlined, color: AppColors.lightTextSecondary),
                    tooltip: 'Notificaciones',
                    onPressed: () => context.push('/notifications'),
                  ),
                  IconButton(
                    icon: const Icon(Icons.logout, color: AppColors.lightTextMuted, size: 20),
                    tooltip: 'Cerrar Sesión',
                    onPressed: _handleLogout,
                  ),
                ],
              ),
            ),

            // Contenido deslizable del Dashboard
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await ref.read(dashboardControllerProvider.notifier).loadDashboard();
                },
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  children: [
                    // Checkpoint 11 (HU0034, HU0038): Indicador de Días TRIAL
                    const O005TrialBannerWidget(),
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
                        const Text(
                          'Casos Entrantes',
                          style: TextStyle(
                            color: AppColors.lightTextPrimary,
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
                            const Row(
                              children: [
                                Icon(Icons.filter_alt, size: 16, color: AppColors.primaryBlue),
                                SizedBox(width: 6),
                                Text(
                                  'Filtros activos aplicados',
                                  style: TextStyle(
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
          onPressed: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Módulo de radiografías panorámicas: Disponible en la siguiente historia de usuario.'),
                behavior: SnackBarBehavior.floating,
                duration: Duration(seconds: 2),
              ),
            );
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

  Widget _buildCaseCard(BuildContext context, Map<String, dynamic> patientCase) {
    final name = patientCase['full_name']?.toString() ?? 'Paciente';
    final priority = patientCase['priority']?.toString().toUpperCase() ?? 'NORMAL';
    final priorityLabel = patientCase['priority_label']?.toString() ?? 'Prioridad Normal';
    final treatLabel = patientCase['treatment_status_label']?.toString() ?? 'En Evaluación';
    final caseId = patientCase['id']?.toString() ?? '';
    final idShort = caseId.isNotEmpty ? caseId.split('-').first.toUpperCase() : '4092';

    // Colores y etiquetas de Prioridad Administrativa asignada por el odontólogo (NO IA inventada)
    Color prioBg;
    Color prioColor;
    String priorityBadgeText;
    if (priority == 'ALTA') {
      prioBg = const Color(0xFFFEE2E2);
      prioColor = const Color(0xFFEF4444);
      priorityBadgeText = 'PRIORIDAD ALTA';
    } else if (priority == 'MEDIA') {
      prioBg = const Color(0xFFFEF3C7);
      prioColor = const Color(0xFFD97706);
      priorityBadgeText = 'PRIORIDAD MEDIA';
    } else {
      prioBg = const Color(0xFFEFF6FF);
      prioColor = const Color(0xFF2563EB);
      priorityBadgeText = 'PRIORIDAD NORMAL';
    }

    // Dot color de estado clínico
    Color statusDotColor;
    if (treatLabel.contains('Activo') || treatLabel.contains('Aceptado')) {
      statusDotColor = const Color(0xFF10B981);
    } else if (treatLabel.contains('Finalizado')) {
      statusDotColor = const Color(0xFF8B5CF6);
    } else {
      statusDotColor = const Color(0xFF3B82F6);
    }

    final initials = name.trim().isNotEmpty
        ? name.trim().split(' ').map((p) => p.isNotEmpty ? p[0] : '').take(2).join().toUpperCase()
        : 'P';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF1F5F9)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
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
            // HU0050 CA3: Acceso rápido al perfil clínico
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Accediendo al expediente clínico de $name...'),
                duration: const Duration(seconds: 1),
                behavior: SnackBarBehavior.floating,
              ),
            );
            if (caseId.isNotEmpty) {
              try {
                context.push('/patients/$caseId');
              } catch (_) {}
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fila Superior: Avatar + Info (Nombre & ID/Fecha) + Badge de Prioridad
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Avatar con iniciales en pastel
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: const Color(0xFFEFF6FF),
                      child: Text(
                        initials,
                        style: const TextStyle(
                          color: Color(0xFF2563EB),
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Nombre y Subtítulo (#ID · Fecha)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppColors.lightTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '#$idShort · Hoy, 09:30 AM',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Badge de Prioridad Administrativa asignada por el odontólogo
                    // Con tooltip para retener priority_label detallado
                    Tooltip(
                      message: priorityLabel,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: prioBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          priorityBadgeText,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: prioColor,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Fila Inferior: Estado con dot coloreado + Enlace "Ver Perfil >"
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: statusDotColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          treatLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: const [
                        Text(
                          'Ver Perfil',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: Color(0xFF94A3B8),
                        ),
                      ],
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
