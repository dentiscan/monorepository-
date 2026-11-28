import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/config/api_config.dart';
import '../../../core/network/media_headers.dart';
import '../data/account_repository.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../../appointments/data/appointment_repository.dart';

/// Pantalla Oficial P-070 · Perfil Público del Odontólogo (Figma P-070 · Tu odontóloga 7)
/// Proporciona la visualización pública del profesional accesible para pacientes,
/// así como el modo de vista previa de solo lectura para el propio odontólogo desde O-127.
class P070DentistPublicProfileScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? profileData;
  final String? dentistId;
  final String? clinicId;
  final bool? isDentistPreview;

  const P070DentistPublicProfileScreen({
    super.key,
    this.profileData,
    this.dentistId,
    this.clinicId,
    this.isDentistPreview,
  });

  @override
  ConsumerState<P070DentistPublicProfileScreen> createState() =>
      _P070DentistPublicProfileScreenState();
}

class _P070DentistPublicProfileScreenState
    extends ConsumerState<P070DentistPublicProfileScreen> {
  late Map<String, dynamic> _data;
  bool _isLoading = false;
  String _clinicCity = 'Lima, Perú';

  @override
  void initState() {
    super.initState();
    _data = widget.profileData != null
        ? Map<String, dynamic>.from(widget.profileData!)
        : {};

    _initProfile();
  }

  Future<void> _initProfile() async {
    final authState = ref.read(authControllerProvider);
    final isDentistRole = authState.userRole == 'DENTIST';
    final isPreview = widget.isDentistPreview ?? isDentistRole;

    if (_data.isEmpty) {
      setState(() => _isLoading = true);
      try {
        final repo = AccountRepository();
        Map<String, dynamic> p;
        if (isPreview) {
          p = await repo.getProfile();
        } else {
          p = await repo.getPublicProfile(
            professionalId: widget.dentistId,
            clinicId: widget.clinicId,
          );
        }
        if (mounted) {
          setState(() {
            _data = p;
          });
        }
      } catch (_) {
        if (mounted) {
          final prof = authState.userData?['professional'];
          final clinic = authState.userData?['clinic'];
          setState(() {
            _data = {
              'first_name': prof?['first_name'] ?? 'Carlos',
              'last_name': prof?['last_name'] ?? 'Paredes',
              'specialty': prof?['specialty'] ?? 'Odontología General',
              'cop_number': prof?['cop_number'] ?? '68317',
              'clinic_name': clinic?['name'] ?? 'Clínica Dental DentiScan Central',
              'clinic_city': clinic?['city'] ?? 'Lima',
              'clinic_district': clinic?['district'] ?? 'Miraflores',
              'profile_photo_url': prof?['profile_photo_url'],
              'bio': prof?['bio'],
              'phone': prof?['phone'],
              'email': prof?['email'] ?? authState.userEmail,
              'phone_visible': prof?['phone_visible'] ?? true,
              'email_visible': prof?['email_visible'] ?? true,
              'clinic_id': widget.clinicId ?? clinic?['id'],
            };
          });
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    } else {
      // Si _data proviene de O-127 y le falta el email autorizado, obtenerlo de la sesión
      if (!_data.containsKey('email') || _data['email'] == null) {
        final prof = authState.userData?['professional'];
        final em = prof?['email'] ?? authState.userEmail;
        if (em != null) {
          _data['email'] = em;
        }
      }
    }

    // Cargar ciudad real de la clínica si no está presente en los datos
    _resolveCity();
  }

  Future<void> _resolveCity() async {
    if (_data.containsKey('clinic_city') && (_data['clinic_city'] as String?)?.isNotEmpty == true) {
      final city = _data['clinic_city'] as String;
      final district = _data['clinic_district'] as String?;
      setState(() {
        _clinicCity = district != null && district.isNotEmpty ? '$district, $city' : '$city, Perú';
      });
      return;
    }

    try {
      final aptRepo = AppointmentRepository();
      final clinic = await aptRepo.getMyClinic();
      if (mounted && clinic.city.isNotEmpty) {
        setState(() {
          _clinicCity = clinic.district.isNotEmpty
              ? '${clinic.district}, ${clinic.city}'
              : '${clinic.city}, Perú';
        });
      }
    } catch (_) {}
  }

  String _getDoctorName() {
    final first = (_data['first_name'] as String?)?.trim() ?? '';
    final last = (_data['last_name'] as String?)?.trim() ?? '';
    final full = '$first $last'.trim();
    if (full.isEmpty) return 'Profesional DentiScan';
    if (full.startsWith('Dr.') || full.startsWith('Dra.')) return full;
    final isFemale = first.toLowerCase().endsWith('a') || first.toLowerCase().endsWith('ia');
    return isFemale ? 'Dra. $full' : 'Dr. $full';
  }

  String _getPageTitle() {
    final name = _getDoctorName();
    if (name.startsWith('Dra.')) return 'Tu odontóloga';
    if (name.startsWith('Dr.')) return 'Tu odontólogo';
    return 'Tu Odontólogo/a';
  }

  String _getSpecialty() {
    final s = (_data['specialty'] as String?)?.trim();
    return (s != null && s.isNotEmpty) ? s : 'Odontología General';
  }

  String _getClinicName() {
    final c = (_data['clinic_name'] as String?)?.trim();
    return (c != null && c.isNotEmpty) ? c : 'Clínica Dental DentiScan Central';
  }

  Widget _buildInitialsAvatar(String doctorName, bool isDark) {
    final clean = doctorName.replaceAll('Dr. ', '').replaceAll('Dra. ', '').trim();
    final initials = clean.length >= 2
        ? clean.split(' ').map((e) => e.isNotEmpty ? e[0] : '').take(2).join('')
        : 'DS';

    return Container(
      width: 92,
      height: 92,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFCCFBF1), Color(0xFF0D9488)],
        ),
      ),
      child: Center(
        child: Text(
          initials,
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
    );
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

    final authState = ref.watch(authControllerProvider);
    final bool isPreview = widget.isDentistPreview ?? (authState.userRole == 'DENTIST');

    final doctorName = _getDoctorName();
    final photoUrl = _data['profile_photo_url'] as String?;
    final bio = _data['bio'] as String?;
    final cop = _data['cop_number'] as String?;

    // Preferencias de visibilidad y datos de contacto (Reglas A-F)
    final bool phoneVisible = _data['phone_visible'] == true ||
        _data['phone_visible']?.toString().toLowerCase() == 'true';
    final bool emailVisible = _data['email_visible'] == true ||
        _data['email_visible']?.toString().toLowerCase() == 'true';

    final String? rawPhone = _data['phone'] as String?;
    final String? rawEmail = _data['email'] as String?;

    final String? cleanPhone = (rawPhone != null && rawPhone.trim().isNotEmpty) ? rawPhone.trim() : null;
    final String? cleanEmail = (rawEmail != null && rawEmail.trim().isNotEmpty) ? rawEmail.trim() : null;

    final bool showPhone = phoneVisible && cleanPhone != null;
    final bool showEmail = emailVisible && cleanEmail != null;
    final bool showContactBlock = showPhone || showEmail;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          key: const Key('p070_back_button'),
          icon: Icon(
            Icons.arrow_back_ios_new,
            size: 18,
            color: textDark,
          ),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else if (isPreview) {
              context.go('/settings');
            } else {
              context.go('/patient/dashboard');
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
              child: const Icon(
                Icons.medical_services_rounded,
                size: 16,
                color: AppColors.primaryBlue,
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
          ? const Center(child: CircularProgressIndicator(color: AppColors.primaryBlue))
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Badge Informativo según modo (Vista previa odontólogo vs Perfil verificado paciente)
                    Container(
                      margin: const EdgeInsets.only(bottom: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: isPreview
                            ? (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9))
                            : (isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5)),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isPreview
                              ? (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1))
                              : (isDark ? const Color(0xFF059669) : const Color(0xFFA7F3D0)),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isPreview ? Icons.remove_red_eye_outlined : Icons.verified_rounded,
                            size: 15,
                            color: isPreview
                                ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7))
                                : const Color(0xFF10B981),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isPreview
                                ? 'Vista previa pública · Perfil verificado'
                                : 'Odontólogo/a colegiado/a · Perfil verificado',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isPreview
                                  ? (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569))
                                  : const Color(0xFF10B981),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Avatar del Profesional
                    Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark ? const Color(0xFF0EA5E9) : const Color(0xFF0284C7),
                              width: 3.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: (photoUrl != null && photoUrl.isNotEmpty)
                                ? Image.network(
                                    ApiConfig.fullMediaUrl(photoUrl),
                                    headers: buildMediaAuthHeaders(ApiConfig.fullMediaUrl(photoUrl)),
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) =>
                                        _buildInitialsAvatar(doctorName, isDark),
                                  )
                                : _buildInitialsAvatar(doctorName, isDark),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Color(0xFF0D9488),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Título Principal (Figma P-070: Tu odontóloga / Tu odontólogo)
                    Text(
                      _getPageTitle(),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: textDark,
                        letterSpacing: -0.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),

                    // Subtítulo con Consultorio o Clínica (Figma P-070)
                    Text(
                      _getClinicName(),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: textMuted,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (cop != null && cop.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Colegiatura COP: $cop',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),

                    // Tarjeta Principal de Campos Oficiales (Figma P-070)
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
                          // 1. Campo «Profesional»
                          _buildFieldRow(
                            icon: Icons.person_outline_rounded,
                            label: 'Profesional',
                            value: doctorName,
                            isDark: isDark,
                            labelColor: labelColor,
                            textColor: textDark,
                          ),
                          Divider(color: borderColor, height: 24),

                          // 2. Campo «Especialidad»
                          _buildFieldRow(
                            icon: Icons.medical_services_outlined,
                            label: 'Especialidad',
                            value: _getSpecialty(),
                            isDark: isDark,
                            labelColor: labelColor,
                            textColor: textDark,
                          ),
                          Divider(color: borderColor, height: 24),

                          // 3. Campo «Ciudad»
                          _buildFieldRow(
                            icon: Icons.location_on_outlined,
                            label: 'Ciudad',
                            value: _clinicCity,
                            isDark: isDark,
                            labelColor: labelColor,
                            textColor: textDark,
                          ),
                        ],
                      ),
                    ),

                    // Biografía profesional visible (si existe)
                    if (bio != null && bio.trim().isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor),
                        ),
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Presentación Profesional',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: textDark,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              bio.trim(),
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.45,
                                color: textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Bloque «Información de contacto» (Reglas A-F de Privacidad)
                    if (showContactBlock) ...[
                      const SizedBox(height: 18),
                      Container(
                        key: const Key('p070_contact_info_block'),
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
                            Text(
                              'Información de contacto',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: textDark,
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (showPhone)
                              _buildFieldRow(
                                key: const Key('p070_contact_phone_row'),
                                icon: Icons.phone_outlined,
                                label: 'Teléfono',
                                value: cleanPhone,
                                isDark: isDark,
                                labelColor: labelColor,
                                textColor: textDark,
                              ),
                            if (showPhone && showEmail)
                              Divider(color: borderColor, height: 24),
                            if (showEmail)
                              _buildFieldRow(
                                key: const Key('p070_contact_email_row'),
                                icon: Icons.email_outlined,
                                label: 'Correo electrónico',
                                value: cleanEmail,
                                isDark: isDark,
                                labelColor: labelColor,
                                textColor: textDark,
                              ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 32),

                    if (isPreview) ...[
                      // Botón Volver a O-127 (Modo Vista Previa Odontólogo)
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: OutlinedButton.icon(
                          key: const Key('p070_return_to_o127_button'),
                          onPressed: () {
                            if (Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            } else {
                              context.go('/settings');
                            }
                          },
                          icon: Icon(
                            Icons.arrow_back_rounded,
                            size: 18,
                            color: isDark ? Colors.white : const Color(0xFF1E293B),
                          ),
                          label: Text(
                            'Volver',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF1E293B),
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: borderColor, width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ] else ...[
                      // Botones Oficiales Figma P-070 para Paciente:
                      // 1. «Ver clínica» (Secundario)
                      // 2. «Abrir chat» (Primario Azul)
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: OutlinedButton.icon(
                                key: const Key('p070_view_clinic_button'),
                                onPressed: () {
                                  context.push(
                                    '/patient/clinic-info',
                                    extra: {
                                      'clinicId': _data['clinic_id'] ?? widget.clinicId,
                                    },
                                  );
                                },
                                icon: const Icon(Icons.location_on_outlined, size: 18),
                                label: const Text(
                                  'Ver clínica',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: isDark ? const Color(0xFF38BDF8) : AppColors.patientBluePrimary,
                                  side: BorderSide(
                                    color: isDark ? const Color(0xFF0284C7) : AppColors.patientBluePrimary,
                                    width: 1.2,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: ElevatedButton.icon(
                                key: const Key('p070_open_chat_button'),
                                onPressed: () {
                                  final auth = ref.read(authControllerProvider);
                                  final pid = auth.patientId ?? (auth.userData?['id'] as String?) ?? '';
                                  final pName = auth.patientName ?? (auth.userData?['name'] as String?) ?? 'Paciente';
                                  context.push(
                                    '/chat/$pid',
                                    extra: {
                                      'patient_name': pName,
                                      'current_user_role': 'PATIENT',
                                    },
                                  );
                                },
                                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                                label: const Text(
                                  'Abrir chat',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.patientBluePrimary,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildFieldRow({
    Key? key,
    required IconData icon,
    required String label,
    required String value,
    required bool isDark,
    required Color labelColor,
    required Color textColor,
  }) {
    return Row(
      key: key,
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
