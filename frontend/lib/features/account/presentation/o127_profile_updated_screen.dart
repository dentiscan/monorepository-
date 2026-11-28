import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../data/account_repository.dart';
import '../../auth/presentation/controllers/auth_controller.dart';

/// Pantalla Oficial O-127 · Perfil Actualizado (Figma O-127 · Perfil actualizado 7)
/// Muestra la confirmación de persistencia del perfil profesional en FastAPI
/// con vista de solo lectura y opciones de retorno a Ajustes o inspección de Perfil Público.
class O127ProfileUpdatedScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? profileData;

  const O127ProfileUpdatedScreen({
    super.key,
    this.profileData,
  });

  @override
  ConsumerState<O127ProfileUpdatedScreen> createState() =>
      _O127ProfileUpdatedScreenState();
}

class _O127ProfileUpdatedScreenState
    extends ConsumerState<O127ProfileUpdatedScreen> {
  late Map<String, dynamic> _data;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _data = widget.profileData != null
        ? Map<String, dynamic>.from(widget.profileData!)
        : {};

    if (_data.isEmpty) {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final repo = AccountRepository();
      final p = await repo.getProfile();
      if (mounted) {
        setState(() {
          _data = p;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        final authState = ref.read(authControllerProvider);
        final prof = authState.userData?['professional'];
        final clinic = authState.userData?['clinic'];
        setState(() {
          _data = {
            'first_name': prof?['first_name'] ?? 'Valentin',
            'last_name': prof?['last_name'] ?? 'Paredes',
            'specialty': prof?['specialty'] ?? 'Odontología General',
            'clinic_name': clinic?['name'] ?? 'Clínica Dental DentiScan Central',
            'profile_photo_url': prof?['profile_photo_url'],
          };
          _isLoading = false;
        });
      }
    }
  }

  String _getVisibleName() {
    final first = (_data['first_name'] as String?)?.trim() ?? '';
    final last = (_data['last_name'] as String?)?.trim() ?? '';
    final full = '$first $last'.trim();
    if (full.isEmpty) return 'No especificado';
    return full.startsWith('Dr.') || full.startsWith('Dra.') ? full : 'Dr. $full';
  }

  String _getSpecialty() {
    final spec = (_data['specialty'] as String?)?.trim();
    return (spec != null && spec.isNotEmpty) ? spec : 'Odontología General';
  }

  String _getClinicName() {
    final c = (_data['clinic_name'] as String?)?.trim();
    return (c != null && c.isNotEmpty) ? c : 'Clínica Dental DentiScan Central';
  }

  void _handleBackToSettings() {
    // Sincronizar el estado del perfil en Riverpod para que O-038 refleje los cambios de inmediato
    try {
      ref.read(authControllerProvider.notifier).fetchProfile();
    } catch (_) {}

    // Volver a O-038 garantizando que se desapilen las pantallas intermedias
    if (context.canPop()) {
      context.pop(); // Cierra O-127
      if (context.canPop()) {
        context.pop(); // Cierra O-088 y vuelve a O-038
      } else {
        context.go('/settings');
      }
    } else {
      context.go('/settings');
    }
  }

  void _handleViewPublicProfile() {
    final authState = ref.read(authControllerProvider);
    final prof = authState.userData?['professional'];
    final profId = _data['id']?.toString() ??
        prof?['id']?.toString() ??
        (authState.userData?['user'] as Map?)?['id']?.toString() ??
        '';

    final payload = Map<String, dynamic>.from(_data);
    payload['id'] = profId;

    context.push('/dentist/public-profile', extra: payload);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final bgColor = AppColors.scaffoldBg(context);
    final cardBg = AppColors.cardBg(context);
    final borderColor = AppColors.border(context);
    final textDark = AppColors.textPrimary(context);
    final textMuted = AppColors.textSecondary(context);
    final labelColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final buttonBlue = isDark ? const Color(0xFF0AA5E9) : const Color(0xFF00A3FF);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          key: const Key('o127_back_button'),
          icon: Icon(
            Icons.arrow_back_ios_new,
            size: 18,
            color: textDark,
          ),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/settings');
            }
          },
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0369A1).withValues(alpha: 0.3)
                    : const Color(0xFFE0F2FE),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.medical_services_rounded,
                size: 16,
                color: buttonBlue,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'DentiScan',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: textDark,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
        shape: Border(
          bottom: BorderSide(color: borderColor, width: 1.0),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primaryBlue),
            )
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Ícono de éxito / Perfil Actualizado
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF134E4A)
                            : const Color(0xFFCCFBF1),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF0D9488).withValues(alpha: 0.25),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF0D9488),
                          size: 46,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Título Oficial Figma O-127
                    Text(
                      'Perfil actualizado',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: textDark,
                        letterSpacing: -0.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),

                    // Subtítulo Oficial Figma O-127
                    Text(
                      'Información profesional',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: textMuted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),

                    // Tarjeta de Información de Solo Lectura
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 1. Campo Nombre visible
                          _buildReadOnlyField(
                            context: context,
                            icon: Icons.person_outline_rounded,
                            label: 'Nombre visible',
                            value: _getVisibleName(),
                            isDark: isDark,
                            labelColor: labelColor,
                            textColor: textDark,
                          ),
                          Divider(color: borderColor, height: 24),

                          // 2. Campo Especialidad
                          _buildReadOnlyField(
                            context: context,
                            icon: Icons.medical_services_outlined,
                            label: 'Especialidad',
                            value: _getSpecialty(),
                            isDark: isDark,
                            labelColor: labelColor,
                            textColor: textDark,
                          ),
                          Divider(color: borderColor, height: 24),

                          // 3. Campo Clínica
                          _buildReadOnlyField(
                            context: context,
                            icon: Icons.business_outlined,
                            label: 'Clínica',
                            value: _getClinicName(),
                            isDark: isDark,
                            labelColor: labelColor,
                            textColor: textDark,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 36),

                    // Botón Azul 1: «Volver a ajustes» (Figma O-127)
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        key: const Key('o127_back_to_settings_button'),
                        onPressed: _handleBackToSettings,
                        icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 20),
                        label: const Text(
                          'Volver a ajustes',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: buttonBlue,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Botón Azul 2: «Ver perfil público» (Figma O-127)
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        key: const Key('o127_view_public_profile_button'),
                        onPressed: _handleViewPublicProfile,
                        icon: const Icon(Icons.visibility_outlined, color: Colors.white, size: 20),
                        label: const Text(
                          'Ver perfil público',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isDark ? const Color(0xFF0284C7) : const Color(0xFF0284C7),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildReadOnlyField({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
    required Color labelColor,
    required Color textColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E2D42) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 20,
            color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: labelColor,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
