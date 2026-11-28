import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/guards/membership_guard.dart';
import 'package:frontend/core/widgets/dentiscan_avatar.dart';
import 'package:frontend/core/widgets/dentist_bottom_nav_bar.dart';
import 'package:frontend/features/patients/data/models/patient_filter_model.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o017_patient_filters_modal.dart';

/// Pantalla Principal del Directorio de Pacientes (O-016 · 1984:52209)
/// Integra Filtros Completos (O-017 · 1984:52709 / 1984:52844),
/// Estado Filtrado O-120 (1984:52583) y Búsqueda Dinámica O-121 (1984:53521 / 1984:53711).
class O016PatientsDirectoryScreen extends ConsumerStatefulWidget {
  const O016PatientsDirectoryScreen({super.key});

  @override
  ConsumerState<O016PatientsDirectoryScreen> createState() =>
      _O016PatientsDirectoryScreenState();
}

class _O016PatientsDirectoryScreenState
    extends ConsumerState<O016PatientsDirectoryScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(patientsControllerProvider.notifier).loadSharedInvitation();
        ref.read(patientsControllerProvider.notifier).loadDirectory();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    ref.read(patientsControllerProvider.notifier).setSearch(query);
  }

  void _openFilterModal(BuildContext context, PatientFilterCriteria currentCriteria) {
    O017PatientFiltersModal.show(
      context,
      criteria: currentCriteria,
      onApplyCriteria: (criteria) {
        ref.read(patientsControllerProvider.notifier).setFilterCriteria(criteria);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(patientsControllerProvider);
    final shared = state.sharedInvitation;
    final sharedCode = shared?['code']?.toString() ?? '...';
    final usedCount = (shared?['used_count'] as num?)?.toInt() ?? 0;
    final rawMaxUses = shared?['max_uses'];
    final int maxUses = (rawMaxUses is num && rawMaxUses > 0) ? rawMaxUses.toInt() : 20;

    // REGLA B8 PO:
    // 1. Por defecto NUNCA es ilimitado. Solo si el backend explícitamente confirmó is_unlimited == true.
    // 2. Si la consulta de suscripción falló o no se ha verificado, NO asumir silenciosamente TRIAL (0/20).
    final bool isSharedLoading = state.isSharedLoading && shared == null;
    final bool isSubscriptionVerified = shared != null &&
        shared['subscription_verified'] != false &&
        state.sharedError == null;
    final bool isUnlimited = isSubscriptionVerified && shared['is_unlimited'] == true;
    final bool isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
      appBar: AppBar(
        title: Text(
          'Directorio de Pacientes',
          style: TextStyle(
            color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(
          color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
        ),
        actions: [
          // Botón de Filtros O-017 con Badge de criterios activos O-120
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  key: const Key('directory_filter_button'),
                  icon: Icon(
                    Icons.tune_rounded,
                    color: state.filterCriteria.hasActiveFilters
                        ? AppColors.primaryBlue
                        : (isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
                    size: 22,
                  ),
                  tooltip: 'Filtros de Pacientes',
                  onPressed: () => _openFilterModal(context, state.filterCriteria),
                ),
                if (state.filterCriteria.hasActiveFilters)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: AppColors.primaryBlue,
                        shape: BoxShape.circle,
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      child: Text(
                        '${state.filterCriteria.activeFilterCount}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          height: 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.qr_code_scanner, color: AppColors.primaryBlue),
            tooltip: 'Código y QR de Clínica',
            onPressed: () {
              try {
                context.push('/patients/qr');
              } catch (_) {}
            },
          ),
          IconButton(
            icon: Icon(
              Icons.history,
              color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
            ),
            tooltip: 'Historial de Invitaciones',
            onPressed: () {
              try {
                context.push('/patients/history');
              } catch (_) {}
            },
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Área de lista desplazable que no arrastra el código permanente
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  await ref.read(patientsControllerProvider.notifier).loadSharedInvitation();
                  await ref.read(patientsControllerProvider.notifier).loadDirectory(
                        search: _searchController.text,
                      );
                },
                child: CustomScrollView(
                  slivers: [
                    // 1. Buscador O-016 / O-121
                    SliverToBoxAdapter(
                      child: Container(
                        color: isDark ? AppColors.figmaDarkCard : Colors.white,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: TextField(
                          key: const Key('patient_search_input'),
                          controller: _searchController,
                          onChanged: _onSearchChanged,
                          style: TextStyle(
                            color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Buscar pacientes...',
                            hintStyle: TextStyle(
                              color: isDark ? AppColors.figmaDarkTextMuted : const Color(0xFF94A3B8),
                              fontSize: 14,
                            ),
                            filled: true,
                            fillColor: isDark ? AppColors.figmaDarkInput : const Color(0xFFF1F5F9),
                            prefixIcon: Icon(
                              Icons.search,
                              color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                              size: 20,
                            ),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close, size: 18),
                                    color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                                    onPressed: () {
                                      _searchController.clear();
                                      _onSearchChanged('');
                                    },
                                  )
                                : null,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // 2. Estado O-120: Barra de Chips de Filtros Activos
                    if (state.filterCriteria.hasActiveFilters)
                      SliverToBoxAdapter(
                        child: Container(
                          color: isDark ? AppColors.figmaDarkCard : Colors.white,
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Filtros aplicados (${state.filterCriteria.activeFilterCount})',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                                    ),
                                  ),
                                  TextButton(
                                    key: const Key('clear_all_filters_button'),
                                    onPressed: () {
                                      ref.read(patientsControllerProvider.notifier).clearFilters();
                                    },
                                    style: TextButton.styleFrom(
                                      padding: EdgeInsets.zero,
                                      minimumSize: const Size(60, 24),
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: const Text(
                                      'Limpiar todo',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.primaryBlue,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: state.filterCriteria.activeChips.map((chip) {
                                    return Padding(
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Chip(
                                        label: Text(
                                          chip.label,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                                          ),
                                        ),
                                        deleteIcon: const Icon(Icons.close, size: 14),
                                        onDeleted: () {
                                          ref.read(patientsControllerProvider.notifier).removeFilter(chip.type);
                                        },
                                        backgroundColor: isDark
                                            ? AppColors.figmaDarkCardElevated
                                            : const Color(0xFFEFF6FF),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(20),
                                          side: BorderSide(
                                            color: isDark
                                                ? AppColors.figmaDarkBorder
                                                : AppColors.primaryBlueBorder,
                                          ),
                                        ),
                                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                    // 3. Subencabezado: Contador y Botón Invitar (+ Invitar)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Pacientes Vinculados (${state.patients.length})',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              key: const Key('directory_invite_button'),
                              onPressed: () {
                                if (!MembershipGuard.canPerform(
                                  context,
                                  ref: ref,
                                  operationName: 'Invitar nuevo paciente',
                                )) {
                                  return;
                                }
                                try {
                                  context.push('/patients/invite');
                                } catch (_) {}
                              },
                              icon: const Icon(Icons.person_add_alt_1, size: 16, color: Colors.white),
                              label: const Text(
                                '+ Invitar',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryBlue,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                elevation: 0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // 4. Listado de Pacientes / Estado de Carga / Error de API / Estado Vacío (O-121)
                    if (state.isLoading)
                      const SliverFillRemaining(
                        child: Center(
                          child: CircularProgressIndicator(color: AppColors.primaryBlue),
                        ),
                      )
                    else if (state.errorMessage != null && state.errorMessage!.isNotEmpty && state.patients.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.error_outline_rounded, size: 54, color: AppColors.errorRed),
                                const SizedBox(height: 16),
                                Text(
                                  'Error al cargar pacientes',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  state.errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    ref.read(patientsControllerProvider.notifier).loadDirectory();
                                  },
                                  icon: const Icon(Icons.refresh, size: 16, color: Colors.white),
                                  label: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primaryBlue,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else if (state.patients.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 32),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: isDark ? AppColors.figmaDarkCardElevated : const Color(0xFFEFF6FF),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    state.searchQuery.isNotEmpty
                                        ? Icons.search_off_rounded
                                        : (state.filterCriteria.hasActiveFilters
                                            ? Icons.filter_list_off_rounded
                                            : Icons.people_outline),
                                    color: AppColors.primaryBlue,
                                    size: 32,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  state.searchQuery.isNotEmpty
                                      ? 'No se encontraron pacientes para "${state.searchQuery}"'
                                      : (state.filterCriteria.hasActiveFilters
                                          ? 'Sin resultados para los filtros seleccionados'
                                          : 'No se encontraron pacientes'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  state.searchQuery.isNotEmpty
                                      ? 'Verifica la ortografía o intenta buscar con otro término.'
                                      : (state.filterCriteria.hasActiveFilters
                                          ? 'Prueba modificando o limpiando los criterios de filtrado.'
                                          : 'Comparte el código permanente de tu clínica o genera una invitación individual.'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                if (state.searchQuery.isNotEmpty)
                                  OutlinedButton.icon(
                                    key: const Key('empty_search_clear_button'),
                                    onPressed: () {
                                      _searchController.clear();
                                      _onSearchChanged('');
                                    },
                                    icon: const Icon(Icons.clear, size: 16),
                                    label: const Text('Limpiar búsqueda'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.primaryBlue,
                                      side: const BorderSide(color: AppColors.primaryBlue),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  )
                                else if (state.filterCriteria.hasActiveFilters)
                                  OutlinedButton.icon(
                                    key: const Key('empty_filter_reset_button'),
                                    onPressed: () {
                                      ref.read(patientsControllerProvider.notifier).clearFilters();
                                    },
                                    icon: const Icon(Icons.refresh, size: 16),
                                    label: const Text('Restablecer filtros'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.primaryBlue,
                                      side: const BorderSide(color: AppColors.primaryBlue),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  )
                                else
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      if (!MembershipGuard.canPerform(
                                        context,
                                        ref: ref,
                                        operationName: 'Invitar nuevo paciente',
                                      )) {
                                        return;
                                      }
                                      try {
                                        context.push('/patients/invite');
                                      } catch (_) {}
                                    },
                                    icon: const Icon(Icons.person_add_alt_1, size: 16, color: Colors.white),
                                    label: const Text('+ Invitar Paciente', style: TextStyle(color: Colors.white)),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primaryBlue,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final patient = state.patients[index];
                              return _buildPatientCard(context, patient, isDark);
                            },
                            childCount: state.patients.length,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Bloque "Código Permanente de Clínica" FIJO en la parte inferior (inmediatamente encima de la barra de navegación)
            // Se oculta únicamente cuando el teclado está abierto para dar prioridad a los resultados de búsqueda.
            if (!isKeyboardOpen)
              SafeArea(
                top: false,
                child: _buildPermanentCodeCardCompact(
                  context,
                  isDark,
                  sharedCode,
                  usedCount,
                  maxUses,
                  isUnlimited,
                  isSubscriptionVerified: isSubscriptionVerified,
                  isSharedLoading: isSharedLoading,
                ),
              ),
          ],
        ),
      ),

      // 6. Barra de Navegación Inferior Persistente de 5 Módulos (Pacientes Activo: Index 2)
      bottomNavigationBar: const DentistBottomNavBar(currentIndex: 2),
    );
  }

  /// Bloque compacto y fijo del Código Permanente de Clínica (Figma O-016 inferior)
  Widget _buildPermanentCodeCardCompact(
    BuildContext context,
    bool isDark,
    String sharedCode,
    int usedCount,
    int maxUses,
    bool isUnlimited, {
    bool isSubscriptionVerified = true,
    bool isSharedLoading = false,
  }) {
    String badgeText;
    if (isSharedLoading) {
      badgeText = 'Verificando...';
    } else if (!isSubscriptionVerified) {
      badgeText = 'No verificado';
    } else if (isUnlimited) {
      badgeText = 'Ilimitado';
    } else {
      badgeText = '$usedCount / $maxUses Usados';
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isDark ? AppColors.figmaDarkCard : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0),
            width: 1.2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.apartment,
                        color: AppColors.primaryBlue,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Código Permanente de Clínica',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? AppColors.figmaDarkTextPrimary
                                : AppColors.lightTextPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.figmaDarkCardElevated : const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isDark ? AppColors.figmaDarkBorder : AppColors.primaryBlueBorder,
                    ),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: (!isSubscriptionVerified && !isSharedLoading)
                          ? AppColors.warningAmber
                          : AppColors.primaryBlue,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Mensaje oficial Figma O-016
            RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B),
                  height: 1.3,
                ),
                children: [
                  const TextSpan(
                    text: 'Comparte este código Profesional para que se afilien a tu clínica ',
                  ),
                  if (isSharedLoading)
                    const TextSpan(
                      text: '(Verificando suscripción...)',
                      style: TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  else if (!isSubscriptionVerified)
                    const TextSpan(
                      text: '(Suscripción no verificada)',
                      style: TextStyle(
                        color: AppColors.warningAmber,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  else if (!isUnlimited)
                    TextSpan(
                      text: '($usedCount/$maxUses)',
                      style: const TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  else
                    const TextSpan(
                      text: '(Ilimitado)',
                      style: TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  const TextSpan(
                    text: ' o QR/código para invitados sin límites.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Visualización del Código & Acceso QR (Figma O-016)
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.figmaDarkInput : const Color(0xFFE0F2FE),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFBAE6FD),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            sharedCode,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.2,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('copy_clinic_code_button'),
                          icon: const Icon(Icons.copy_rounded, color: AppColors.primaryBlue, size: 20),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          tooltip: 'Copiar código',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: sharedCode));
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Código "$sharedCode" copiado.'),
                                behavior: SnackBarBehavior.floating,
                                backgroundColor: AppColors.tealSuccess,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.figmaDarkCardElevated : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: IconButton(
                    key: const Key('qr_clinic_code_button'),
                    icon: const Icon(
                      Icons.qr_code_2_rounded,
                      size: 26,
                      color: AppColors.primaryBlue,
                    ),
                    tooltip: 'Ver Código de Invitación Individual (QR)',
                    onPressed: () {
                      if (!MembershipGuard.canPerform(
                        context,
                        ref: ref,
                        operationName: 'Invitar nuevo paciente',
                      )) {
                        return;
                      }
                      try {
                        context.push('/patients/invite');
                      } catch (_) {}
                    },
                  ),
                ),
              ],
            ),
            if (isSubscriptionVerified && !isUnlimited) ...[
              const SizedBox(height: 10),
              // Barra de progreso de usos
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: maxUses > 0 ? (usedCount / maxUses).clamp(0.0, 1.0) : 0,
                  minHeight: 4,
                  backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(
                    usedCount >= maxUses ? AppColors.warningAmber : AppColors.primaryBlue,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Tarjeta compacta del paciente según Figma O-016 (1984:52209)
  Widget _buildPatientCard(BuildContext context, Map<String, dynamic> patient, bool isDark) {
    final name = patient['full_name']?.toString() ?? 'Sin nombre';
    // Distinción visual según origen de vinculación (Figma O-016)
    // Permanente: resaltado en naranja medio oscuro. Individual: estándar.
    final linkMethod = patient['link_method']?.toString().toUpperCase();
    final isPermanent = linkMethod == 'PERMANENT' || linkMethod == 'SHARED';
    final nameColor = isPermanent
        ? (isDark ? const Color(0xFFFB923C) : const Color(0xFFD97706))
        : (isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A));
    final priority = patient['priority']?.toString().toUpperCase() ?? 'SIN_PRIORIDAD';
    final treatmentStatus = patient['treatment_status']?.toString().toUpperCase() ?? 'INACTIVO';
    final paymentStatus = patient['payment_status']?.toString().toUpperCase() ?? 'SIN_PAGOS';
    final severity = patient['severity']?.toString().toUpperCase() ??
        patient['representative_severity']?.toString().toUpperCase() ??
        patient['caries_severity']?.toString().toUpperCase() ??
        'SIN_EVALUACION';
    final patientId = patient['id']?.toString() ?? '';

    // Fecha clínica verificable de última visita (Figma O-016)
    // REGLA PO: No utilizar created_at ni updated_at. Si no existe visita clínica, mostrar 'Sin visitas registradas'.
    final rawDate = patient['last_visit']?.toString();
    String formattedLastVisit = 'Sin visitas registradas';
    if (rawDate != null && rawDate.trim().isNotEmpty) {
      try {
        final d = DateTime.parse(rawDate);
        const months = [
          'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
          'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'
        ];
        formattedLastVisit = '${d.day} ${months[d.month - 1]} ${d.year}';
      } catch (_) {
        formattedLastVisit = 'Sin visitas registradas';
      }
    }

    // Iniciales para Avatar
    final initials = name.trim().isNotEmpty
        ? name.trim().split(' ').map((p) => p.isNotEmpty ? p[0] : '').take(2).join().toUpperCase()
        : 'P';

    // Badge 1: Estado del Tratamiento (Figma: EN TRATAMIENTO, REQUIERE RADIOGRAFÍA, COMPLETADO, INACTIVO)
    String treatLabel;
    Color treatBg;
    Color treatColor;
    if (treatmentStatus == 'EN_TRATAMIENTO' || treatmentStatus == 'EN_CURSO') {
      treatLabel = 'EN TRATAMIENTO';
      treatBg = const Color(0xFFDCFCE7);
      treatColor = const Color(0xFF16A34A);
    } else if (treatmentStatus == 'REQUIERE_RADIOGRAFIA' || treatmentStatus == 'REQUIERE_RAYOS_X' || treatmentStatus == 'REQUIRES_RADIOGRAFIA') {
      treatLabel = 'REQUIERE RADIOGRAFÍA';
      treatBg = const Color(0xFFFEF3C7);
      treatColor = const Color(0xFFD97706);
    } else if (treatmentStatus == 'COMPLETADO' || treatmentStatus == 'FINALIZADO') {
      treatLabel = 'COMPLETADO';
      treatBg = isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9);
      treatColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    } else {
      treatLabel = 'INACTIVO';
      treatBg = isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9);
      treatColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    }

    // Badge 2: Prioridad (Figma: Alta, Media, Baja / Sin prioridad)
    String priorityText;
    Color prioBg;
    Color prioColor;
    if (priority == 'ALTA') {
      priorityText = 'Alta';
      prioBg = const Color(0xFFFEE2E2);
      prioColor = const Color(0xFFEF4444);
    } else if (priority == 'MEDIA') {
      priorityText = 'Media';
      prioBg = const Color(0xFFFEF3C7);
      prioColor = const Color(0xFFD97706);
    } else if (priority == 'BAJA') {
      priorityText = 'Baja';
      prioBg = const Color(0xFFDCFCE7);
      prioColor = const Color(0xFF16A34A);
    } else {
      priorityText = 'Sin prioridad';
      prioBg = isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9);
      prioColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    }

    // Badge 3: Severidad Caries D1, D2, D3, D4 o Sin evaluación (Figma O-016)
    String severityText;
    Color sevBg;
    Color sevColor;
    if (severity.contains('D4')) {
      severityText = 'D4 · Crítico';
      sevBg = const Color(0xFFFEE2E2);
      sevColor = const Color(0xFF991B1B);
    } else if (severity.contains('D3')) {
      severityText = 'D3 · Severo';
      sevBg = const Color(0xFFFEE2E2);
      sevColor = const Color(0xFFDC2626);
    } else if (severity.contains('D2')) {
      severityText = 'D2 · Moderado';
      sevBg = const Color(0xFFFEF3C7);
      sevColor = const Color(0xFFD97706);
    } else if (severity.contains('D1')) {
      severityText = 'D1 · Leve';
      sevBg = const Color(0xFFDCFCE7);
      sevColor = const Color(0xFF16A34A);
    } else {
      severityText = 'Sin evaluación';
      sevBg = isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9);
      sevColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    }

    // Badge 4: Estado Financiero (PAGADO, AL DÍA, DEUDA, SIN PAGOS)
    String payLabel;
    Color payBg;
    Color payColor;
    if (paymentStatus == 'DEUDA' || paymentStatus == 'PENDIENTE' || paymentStatus == 'PENDIENTE_PAGO') {
      payLabel = 'DEUDA';
      payBg = const Color(0xFFFEE2E2);
      payColor = const Color(0xFFEF4444);
    } else if (paymentStatus == 'AL_DIA' || paymentStatus == 'AL DÍA') {
      payLabel = 'AL DÍA';
      payBg = const Color(0xFFDCFCE7);
      payColor = const Color(0xFF16A34A);
    } else if (paymentStatus == 'PAGADO') {
      payLabel = 'PAGADO';
      payBg = const Color(0xFFDCFCE7);
      payColor = const Color(0xFF16A34A);
    } else {
      payLabel = 'SIN PAGOS';
      payBg = isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9);
      payColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.figmaDarkCard : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // A. FOTO O AVATAR DEL PACIENTE -> O-022 Perfil Clínico Completo
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: Key('patient_avatar_$patientId'),
                borderRadius: BorderRadius.circular(22),
                onTap: () {
                  if (patientId.isNotEmpty) {
                    try {
                      context.push('/patients/$patientId');
                    } catch (_) {}
                  }
                },
                child: DentiScanAvatar(
                  photoUrl: patient['profile_photo_url'] as String?,
                  name: name,
                  initials: initials,
                  radius: 22,
                  backgroundColor: isDark
                      ? AppColors.figmaDarkCardElevated
                      : const Color(0xFFE0F2FE),
                  textColor: isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7),
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Contenido Central
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Fila 1: B. NOMBRE DEL PACIENTE -> O-022 Perfil Clínico Completo + Badge de Tratamiento
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            key: Key('patient_name_$patientId'),
                            borderRadius: BorderRadius.circular(4),
                            onTap: () {
                              if (patientId.isNotEmpty) {
                                try {
                                  context.push('/patients/$patientId');
                                } catch (_) {}
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                name,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: nameColor,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: treatBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          treatLabel,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: treatColor,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),

                  // Fila 2: Última Visita
                  Text(
                    (rawDate != null && rawDate.trim().isNotEmpty)
                        ? 'Última visita: $formattedLastVisit'
                        : 'Sin visitas registradas',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  const SizedBox(height: 10),

                  // Fila 3: Badges de Prioridad, Severidad y Estado de Cuenta (Figma O-016)
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // Badge Prioridad
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: prioBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          priorityText,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: prioColor,
                          ),
                        ),
                      ),

                      // Badge Severidad D1, D2, D3, D4 o Sin evaluación
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: sevBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          severityText,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: sevColor,
                          ),
                        ),
                      ),

                      // Badge Estado de Cuenta: Deuda, Al día, Pagado o Sin información
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: payBg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          payLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: payColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            // C. FLECHA > -> O-122 Resumen del Estado del Paciente
            Material(
              color: Colors.transparent,
              child: InkWell(
                key: Key('patient_arrow_$patientId'),
                borderRadius: BorderRadius.circular(20),
                onTap: () {
                  if (patientId.isNotEmpty) {
                    try {
                      context.push('/patients/$patientId/summary');
                    } catch (_) {}
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(
                    Icons.chevron_right,
                    size: 22,
                    color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
