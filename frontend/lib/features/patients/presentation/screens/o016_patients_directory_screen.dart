import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/widgets/dentist_bottom_nav_bar.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/screens/o017_patient_filters_modal.dart';

/// Pantalla Principal del Directorio de Pacientes (O-016 · 1984:64502)
/// Fidelidad visual estricta respecto al frame oficial de Figma EXPORTACIONES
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
      ref.read(patientsControllerProvider.notifier).loadSharedInvitation();
      ref.read(patientsControllerProvider.notifier).loadDirectory();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    ref.read(patientsControllerProvider.notifier).loadDirectory(search: query);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(patientsControllerProvider);
    final shared = state.sharedInvitation;
    final sharedCode = shared?['code']?.toString() ?? '...';
    final usedCount = (shared?['used_count'] as num?)?.toInt() ?? 0;
    final maxUses = (shared?['max_uses'] as num?)?.toInt() ?? 20;

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        title: const Text(
          'Directorio de Pacientes',
          style: TextStyle(
            color: AppColors.lightTextPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: AppColors.lightTextPrimary),
        actions: [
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
            icon: const Icon(Icons.history, color: AppColors.lightTextSecondary),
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
        child: RefreshIndicator(
          onRefresh: () async {
            await ref.read(patientsControllerProvider.notifier).loadSharedInvitation();
            await ref.read(patientsControllerProvider.notifier).loadDirectory(
                  search: _searchController.text,
                );
          },
          child: CustomScrollView(
            slivers: [
              // 1. Barra de Búsqueda y Filtros (O-017)
              SliverToBoxAdapter(
                child: Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Row(
                    children: [
                      // Input de búsqueda
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: _onSearchChanged,
                          decoration: InputDecoration(
                            hintText: 'Buscar paciente por nombre...',
                            hintStyle: const TextStyle(
                              color: AppColors.lightTextMuted,
                              fontSize: 14,
                            ),
                            prefixIcon: const Icon(
                              Icons.search,
                              color: AppColors.lightTextSecondary,
                              size: 20,
                            ),
                            suffixIcon: _searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close, size: 18),
                                    onPressed: () {
                                      _searchController.clear();
                                      _onSearchChanged('');
                                    },
                                  )
                                : null,
                            filled: true,
                            fillColor: AppColors.lightBg,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),

                      // Botón de Filtros (O-017)
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.lightBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.lightBorder),
                        ),
                        child: IconButton(
                          icon: const Icon(
                            Icons.tune,
                            color: AppColors.primaryBlue,
                            size: 20,
                          ),
                          tooltip: 'Filtros (O-017)',
                          onPressed: () {
                            O017PatientFiltersModal.show(
                              context,
                              currentFilter: state.selectedFilter,
                              onApply: (filter) {
                                ref.read(patientsControllerProvider.notifier).setFilter(filter);
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 2. Subencabezado: Contador de Pacientes y Botón Invitar (+ Invitar)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Pacientes Vinculados (${state.patients.length})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.lightTextPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: () {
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

              // 3. Listado de Pacientes / Estado de Carga / Estado Vacío
              if (state.isLoading)
                const SliverFillRemaining(
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.primaryBlue),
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
                            decoration: const BoxDecoration(
                              color: AppColors.primaryBlueLight,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.people_outline,
                              color: AppColors.primaryBlue,
                              size: 32,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            state.searchQuery.isNotEmpty
                                ? 'No se encontraron pacientes para "${state.searchQuery}"'
                                : 'No se encontraron pacientes',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.lightTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            state.searchQuery.isNotEmpty
                                ? 'Verifica la ortografía o intenta buscar con otro término.'
                                : 'Comparte el código permanente de tu clínica o genera una invitación individual.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.lightTextSecondary,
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
                        return _buildPatientCard(context, patient);
                      },
                      childCount: state.patients.length,
                    ),
                  ),
                ),

              // 4. Bloque del Código Profesional y QR — Colocado DESPUÉS del listado (Figma O-016)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppColors.primaryBlue.withValues(alpha: 0.08),
                          AppColors.primaryBlueLight,
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.primaryBlueBorder, width: 1.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: const [
                                  Icon(Icons.apartment, color: AppColors.primaryBlue, size: 20),
                                  SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Código Permanente de Clínica',
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.lightTextPrimary,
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
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.primaryBlueBorder),
                              ),
                              child: Text(
                                '$usedCount / $maxUses Usados',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Visualización del Código & Acciones
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppColors.lightBorder),
                                ),
                                child: Text(
                                  sharedCode,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.2,
                                    color: AppColors.primaryBlue,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.copy, color: AppColors.primaryBlue),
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
                            ElevatedButton.icon(
                              onPressed: () {
                                try {
                                  context.push('/patients/qr');
                                } catch (_) {}
                              },
                              icon: const Icon(Icons.qr_code, size: 16, color: Colors.white),
                              label: const Text('QR', style: TextStyle(color: Colors.white)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryBlue,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Barra de progreso de usos (Modalidad A: máx 20 usos)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: maxUses > 0 ? (usedCount / maxUses).clamp(0.0, 1.0) : 0,
                            minHeight: 6,
                            backgroundColor: AppColors.lightBorder,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              usedCount >= maxUses ? AppColors.warningAmber : AppColors.primaryBlue,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Comparte este código o el código QR para vincular pacientes de forma permanente a tu clínica.',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.lightTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),

      // 5. Barra de Navegación Inferior Persistente de 5 Módulos (Pacientes Activo: Index 2)
      bottomNavigationBar: const DentistBottomNavBar(currentIndex: 2),
    );
  }

  Widget _buildPatientCard(BuildContext context, Map<String, dynamic> patient) {
    final name = patient['full_name']?.toString() ?? 'Sin nombre';
    final email = patient['email']?.toString() ?? '';
    final phone = patient['phone']?.toString();
    final priority = patient['priority']?.toString().toUpperCase() ?? 'NORMAL';
    final treatmentStatus = patient['treatment_status']?.toString() ?? 'EN_EVALUACION';
    final paymentStatus = patient['payment_status']?.toString() ?? 'AL_DIA';
    final patientId = patient['id']?.toString() ?? '';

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

    // Estado de tratamiento
    String treatLabel;
    Color treatColor;
    if (treatmentStatus == 'EN_TRATAMIENTO') {
      treatLabel = 'Tratamiento Activo';
      treatColor = const Color(0xFF10B981);
    } else if (treatmentStatus == 'FINALIZADO') {
      treatLabel = 'Tratamiento Finalizado';
      treatColor = const Color(0xFF8B5CF6);
    } else {
      treatLabel = 'En Evaluación';
      treatColor = const Color(0xFF3B82F6);
    }

    // Situación de pago
    final isAlDia = paymentStatus == 'AL_DIA';
    final payLabel = isAlDia ? 'Al Día' : 'Pago Pendiente';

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
            color: Colors.black.withValues(alpha: 0.025),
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
            // CA3: Tap navega al expediente / perfil clínico
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Abriendo expediente clínico de $name...'),
                duration: const Duration(seconds: 1),
                behavior: SnackBarBehavior.floating,
              ),
            );
            if (patientId.isNotEmpty) {
              try {
                context.push('/patients/$patientId');
              } catch (_) {}
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fila Superior: Avatar + Nombre/Última visita + Badge de Prioridad Administrativa
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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

                    // Nombre y Última Visita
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
                          const Text(
                            'Última visita: 24 Oct 2026',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Badge de Prioridad Administrativa (Honesta, asignada por odontólogo)
                    Container(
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
                  ],
                ),
                const SizedBox(height: 12),

                // Fila de Chips: Tratamiento, Pago y Severidad IA ("Sin evaluación")
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    // Estado de Tratamiento
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: treatColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            treatLabel,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Situación de Pago (Al Día / Pendiente)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isAlDia ? const Color(0xFFECFDF5) : const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isAlDia ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isAlDia ? Icons.check_circle : Icons.warning_amber,
                            size: 11,
                            color: isAlDia ? const Color(0xFF059669) : const Color(0xFFD97706),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            payLabel,
                            style: TextStyle(
                              fontSize: 11,
                              color: isAlDia ? const Color(0xFF059669) : const Color(0xFFB45309),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Severidad / Evaluación IA (Sin evaluación cuando no existe IA previa)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.auto_awesome_outlined,
                            size: 11,
                            color: Color(0xFF94A3B8),
                          ),
                          SizedBox(width: 4),
                          Text(
                            'IA: Sin evaluación',
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Fila Inferior: Contacto y Enlace "Ver Perfil >"
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      phone != null && phone.isNotEmpty ? phone : email,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF94A3B8),
                      ),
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
