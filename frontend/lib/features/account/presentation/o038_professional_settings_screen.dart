import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/network/media_headers.dart';
import 'package:frontend/core/theme/theme_provider.dart';
import 'package:frontend/core/widgets/dentist_bottom_nav_bar.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/subscriptions/data/subscription_repository.dart';
import 'package:frontend/features/subscriptions/presentation/controllers/subscription_controller.dart';
import 'package:frontend/core/services/notification_service.dart';
import '../data/account_repository.dart';


/// Pantalla Principal del Módulo de Ajustes del Odontólogo
/// Basada exactamente en el frame de Figma O-038 · Ajustes profesionales 11 (Node ID: 1984:62306)
class O038ProfessionalSettingsScreen extends ConsumerStatefulWidget {
  const O038ProfessionalSettingsScreen({super.key});

  @override
  ConsumerState<O038ProfessionalSettingsScreen> createState() =>
      _O038ProfessionalSettingsScreenState();
}

class _O038ProfessionalSettingsScreenState
    extends ConsumerState<O038ProfessionalSettingsScreen> {
  final _accountRepository = AccountRepository();
  final _tokenStorage = TokenStorage();

  bool _pushNotifications = true;
  bool _darkMode = false;
  String? _profilePhotoUrl;

  Map<String, dynamic>? _subscriptionData;
  bool _isLoadingSubscription = true;
  String? _subscriptionError;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final authState = ref.read(authControllerProvider);
      final dentistId = (authState.userData?['user'] as Map?)?['id']?.toString() ??
          authState.userEmail ??
          'dr-audit-po';
      SubscriptionRepository.setCurrentDentistId(dentistId);
      await SubscriptionRepository.loadPersistedDemoMethods(dentistId);
      try {
        ref.read(authControllerProvider.notifier).fetchProfile();
      } catch (_) {}
      await _loadPreferences();
      await _loadSubscription();
      if (mounted) setState(() {});
    });
  }

  Future<void> _loadPreferences() async {
    final authState = ref.read(authControllerProvider);
    final userId = (authState.userData?['user'] as Map?)?['id']?.toString() ??
        await _tokenStorage.getUserId();

    // 1. Carga inmediata desde almacenamiento local vinculado al usuario activo
    try {
      final localPrefs = await _tokenStorage.getPreferencesLocal(userId: userId);
      if (mounted && localPrefs.isNotEmpty) {
        setState(() {
          if (localPrefs.containsKey('push_notifications_enabled')) {
            _pushNotifications = localPrefs['push_notifications_enabled'] == true;
          }
          if (localPrefs.containsKey('theme_mode')) {
            final isDark = localPrefs['theme_mode']?.toString().toUpperCase() == 'DARK';
            _darkMode = isDark;
            ref.read(themeModeProvider.notifier).setThemeMode(isDark ? ThemeMode.dark : ThemeMode.light, userId: userId);
          }
        });
      }
    } catch (_) {}

    // 2. Sincronización con backend Postgres
    try {
      final prefs = await _accountRepository.getPreferences();
      if (mounted) {
        final isDark = (prefs['theme_mode']?.toString().toUpperCase() ?? 'SYSTEM') == 'DARK';
        setState(() {
          _pushNotifications = prefs['push_notifications_enabled'] ?? true;
          _darkMode = isDark;
        });
        ref.read(themeModeProvider.notifier).setThemeMode(isDark ? ThemeMode.dark : ThemeMode.light, userId: userId);
        await _tokenStorage.savePreferencesLocal(
          userId: userId,
          themeMode: isDark ? 'DARK' : 'LIGHT',
          pushNotifications: prefs['push_notifications_enabled'] ?? true,
        );
      }
    } catch (_) {}

    try {
      final localPhoto = await _tokenStorage.getProfilePhotoLocal();
      if (mounted && localPhoto != null && localPhoto.isNotEmpty) {
        setState(() => _profilePhotoUrl = localPhoto);
      }
    } catch (_) {}

    try {
      final p = await _accountRepository.getProfile();
      if (mounted && p.isNotEmpty) {
        final photo = p['profile_photo_url'] as String?;
        if (photo != null && photo.isNotEmpty) {
          setState(() => _profilePhotoUrl = photo);
        }
      }
    } catch (_) {}
  }

  Future<void> _navigateToProfile() async {
    await context.push('/settings/profile');
    if (mounted) {
      await _loadPreferences();
      try {
        await ref.read(authControllerProvider.notifier).fetchProfile();
      } catch (_) {}
      setState(() {});
    }
  }

  Widget _buildInitialsContainer(String doctorName) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFCCFBF1), Color(0xFF0D9488)],
        ),
      ),
      child: Center(
        child: Text(
          doctorName.length >= 2
              ? doctorName
                  .replaceAll('Dr. ', '')
                  .trim()
                  .split(' ')
                  .map((e) => e.isNotEmpty ? e[0] : '')
                  .take(2)
                  .join('')
              : 'VP',
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Future<void> _togglePushNotifications(bool value) async {
    final authState = ref.read(authControllerProvider);
    final userId = (authState.userData?['user'] as Map?)?['id']?.toString() ??
        await _tokenStorage.getUserId();

    setState(() => _pushNotifications = value);
    await _tokenStorage.savePreferencesLocal(userId: userId, pushNotifications: value);
    try {
      await _accountRepository.updatePreferences({
        'push_notifications_enabled': value,
      });
      await NotificationService().togglePushNotifications(value);
    } catch (_) {}
  }

  Future<void> _toggleDarkMode(bool value) async {
    final authState = ref.read(authControllerProvider);
    final userId = (authState.userData?['user'] as Map?)?['id']?.toString() ??
        await _tokenStorage.getUserId();

    setState(() => _darkMode = value);
    await ref.read(themeModeProvider.notifier).toggleTheme(value, userId: userId);
    try {
      await _accountRepository.updatePreferences({
        'theme_mode': value ? 'DARK' : 'LIGHT',
      });
    } catch (_) {}
  }


  Future<void> _loadSubscription() async {
    setState(() {
      _isLoadingSubscription = true;
      _subscriptionError = null;
    });

    try {
      await ref.read(subscriptionControllerProvider.notifier).fetchStatus(force: true);
      final subState = ref.read(subscriptionControllerProvider);
      if (mounted) {
        setState(() {
          _subscriptionData = subState.data;
          _isLoadingSubscription = false;
          _subscriptionError = subState.errorMessage;
        });
      }
    } catch (e) {
      if (mounted) {
        final subState = ref.read(subscriptionControllerProvider);
        setState(() {
          _subscriptionData = subState.data;
          _isLoadingSubscription = false;
          _subscriptionError = subState.errorMessage ?? 'Error de conexión';
        });
      }
    }
  }

  String _formatDate(DateTime date) {
    const months = [
      'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
      'Jul', 'Ago', 'Set', 'Oct', 'Nov', 'Dic'
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  void _handleLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cerrar Sesión'),
        content: const Text(
          '¿Estás seguro de que deseas cerrar tu sesión profesional?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Cerrar Sesión'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      ref.read(subscriptionControllerProvider.notifier).reset();
      SubscriptionRepository.resetPaymentMethods();
      SubscriptionRepository.clearSessionCache();
      await ref.read(authControllerProvider.notifier).logout();
      if (mounted) {
        context.go('/');
      }
    }
  }

  void _showPrivacyPolicyModal() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        decoration: BoxDecoration(
          color: isDark ? AppColors.figmaDarkCardElevated : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: isDark
              ? const Border(
                  top: BorderSide(color: AppColors.figmaDarkBorder),
                  left: BorderSide(color: AppColors.figmaDarkBorder),
                  right: BorderSide(color: AppColors.figmaDarkBorder),
                )
              : null,
        ),
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppColors.figmaDarkBorder : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    color: Color(0xFFD97706),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Política de Privacidad y Datos',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  'En estricto cumplimiento de la Ley N° 29733 (Ley de Protección de Datos Personales del Perú) y el Código de Ética y Deontología del Colegio Odontológico del Perú (COP):\n\n'
                  '1. CONFIDENCIALIDAD DEL EXPEDIENTE CLÍNICO:\n'
                  'Toda información registrada sobre diagnósticos, presupuestos, imágenes diagnósticas e historias de evolución permanece bajo secreto profesional y cifrado de grado médico en reposo y en tránsito.\n\n'
                  '2. CONSENTIMIENTO Y AISLAMIENTO:\n'
                  'Los datos pertenecen al paciente y a la clínica odontológica tratante. DentiScan garantiza el aislamiento multitenant estricto entre consultorios.\n\n'
                  '3. TRATAMIENTO DE IMÁGENES CON IA:\n'
                  'Las radiografías y fotografías procesadas con fines asistenciales se anonimizan perimétricamente antes de su análisis inferencial, sin almacenar datos nominativos en los modelos neuronales.\n\n'
                  '4. DERECHOS ARCO:\n'
                  'Usted y sus pacientes pueden ejercer los derechos de Acceso, Rectificación, Cancelación y Oposición solicitándolo a través del soporte oficial de la plataforma.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF475569),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F766E),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text(
                  'Entendido',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final prof = authState.userData?['professional'];
    final clinic = authState.userData?['clinic'];
    final user = authState.userData?['user'];
    final photoUrl = _profilePhotoUrl ?? prof?['profile_photo_url'];

    final rawName = prof != null
        ? '${prof['first_name']} ${prof['last_name']}'.trim()
        : (user != null && user['email'] != null
            ? user['email'].toString().split('@').first
            : 'Valentin Paredes');
    final doctorName = rawName.startsWith('Dr.') ? rawName : 'Dr. $rawName';

    final clinicName = clinic != null && clinic['name'] != null
        ? clinic['name'].toString()
        : 'Clínica Dental DentiScan Central';

    final copNumber = prof != null && prof['cop_number'] != null
        ? 'COP: ${prof['cop_number']}'
        : 'COP: 68317';

    final isDark = Theme.of(context).brightness == Brightness.dark;
    _darkMode = isDark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios_new,
            size: 18,
            color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
          ),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              context.go('/dashboard');
            }
          },
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Ajustes',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.settings_outlined,
              size: 16,
              color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B),
            ),
          ],
        ),
        shape: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0),
            width: 1.0,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ============================================================
              // 1. PERFIL DEL ODONTÓLOGO
              // ============================================================
              Center(
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: _navigateToProfile,
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          Container(
                            width: 86,
                            height: 86,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isDark ? AppColors.figmaDarkCardElevated : const Color(0xFFE2E8F0),
                              border: Border.all(
                                color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1),
                                width: 2.5,
                              ),
                            ),
                            child: ClipOval(
                              child: (photoUrl != null && photoUrl.toString().isNotEmpty)
                                  ? Image.network(
                                      ApiConfig.fullMediaUrl(photoUrl.toString()),
                                      headers: buildMediaAuthHeaders(ApiConfig.fullMediaUrl(photoUrl.toString())),
                                      fit: BoxFit.cover,
                                      errorBuilder: (context, error, stackTrace) =>
                                          _buildInitialsContainer(doctorName),
                                    )
                                  : _buildInitialsContainer(doctorName),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7),
                              shape: BoxShape.circle,
                              border: Border.all(color: isDark ? AppColors.figmaDarkCard : Colors.white, width: 2),
                            ),
                            child: const Icon(
                              Icons.edit,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      doctorName,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$clinicName · $copNumber',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                        side: BorderSide(
                          color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 6,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _navigateToProfile,
                      child: Text(
                        'Editar Perfil',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // ============================================================
              // 2. SECCIÓN: CONFIGURACIÓN DE CLÍNICA
              // ============================================================
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'CONFIGURACIÓN DE CLÍNICA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.figmaDarkCard : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  children: [
                    _SettingsNavTile(
                      icon: Icons.attach_money_rounded,
                      iconBg: isDark ? const Color(0xFF1E293B) : const Color(0xFFE0F2FE),
                      iconColor: isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7),
                      title: 'Catálogo de Precios',
                      onTap: () => context.push('/procedures/pricing'),
                    ),
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 58,
                      endIndent: 16,
                      color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9),
                    ),
                    _SettingsNavTile(
                      icon: Icons.storefront_outlined,
                      iconBg: isDark ? const Color(0xFF1E293B) : const Color(0xFFDCFCE7),
                      iconColor: isDark ? const Color(0xFF34D399) : const Color(0xFF16A34A),
                      title: 'Configuración de Clínica',
                      onTap: () => context.push('/settings/clinic'),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // ============================================================
              // 3. SECCIÓN: SUSCRIPCIÓN
              // ============================================================
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'SUSCRIPCIÓN',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              _buildSubscriptionCard(),

              const SizedBox(height: 24),

              // ============================================================
              // 3.1. SECCIÓN: MÉTODOS DE PAGO (Nuevo requerimiento PO)
              // ============================================================
              _buildPaymentMethodsSection(),

              // ============================================================
              // 4. SECCIÓN: PREFERENCIAS DE LA APP
              // ============================================================
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'PREFERENCIAS DE LA APP',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.figmaDarkCard : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  children: [
                    _SettingsSwitchTile(
                      icon: Icons.notifications_outlined,
                      iconBg: isDark ? const Color(0xFF1E293B) : const Color(0xFFE0F2FE),
                      iconColor: isDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7),
                      title: 'Notificaciones Push',
                      value: _pushNotifications,
                      onChanged: _togglePushNotifications,
                    ),
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 58,
                      endIndent: 16,
                      color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9),
                    ),
                    _SettingsSwitchTile(
                      key: const Key('settings_dark_mode_tile'),
                      switchKey: const Key('settings_dark_mode_switch'),
                      icon: Icons.dark_mode_outlined,
                      iconBg: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                      iconColor: isDark ? AppColors.figmaCyanAccent : const Color(0xFF64748B),
                      title: 'Modo Oscuro',
                      value: _darkMode,
                      onChanged: _toggleDarkMode,
                    ),
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 58,
                      endIndent: 16,
                      color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9),
                    ),
                    _SettingsNavTile(
                      icon: Icons.shield_outlined,
                      iconBg: isDark ? const Color(0xFF1E293B) : const Color(0xFFFEF3C7),
                      iconColor: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                      title: 'Política de Privacidad',
                      onTap: _showPrivacyPolicyModal,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              // ============================================================
              // 5. ACCIÓN: CERRAR SESIÓN
              // ============================================================
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: _handleLogout,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2E1719) : const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark ? const Color(0xFF5C242A) : const Color(0xFFFECACA),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(
                          Icons.logout,
                          size: 18,
                          color: Color(0xFFEF4444),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Cerrar Sesión',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const DentistBottomNavBar(currentIndex: 4),
    );
  }

  Widget _buildSubscriptionCard() {
    final subState = ref.watch(subscriptionControllerProvider);

    if (subState.isLoading && !subState.hasData && _isLoadingSubscription) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
        decoration: BoxDecoration(
          color: const Color(0xFFEEF2FF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE0E7FF)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Color(0xFF4F46E5),
              ),
            ),
            SizedBox(height: 10),
            Text(
              'Consultando suscripción con el servidor...',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
      );
    }

    final effectiveError = subState.errorMessage ?? _subscriptionError;
    if (effectiveError != null && !subState.hasData && _subscriptionData == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.cloud_off_rounded,
                    color: Color(0xFFDC2626),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'No se pudo consultar la suscripción',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              effectiveError,
              style: const TextStyle(
                fontSize: 11,
                height: 1.4,
                color: Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  foregroundColor: const Color(0xFF4F46E5),
                ),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text(
                  'Reintentar consulta',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: _loadSubscription,
              ),
            ),
          ],
        ),
      );
    }

    final sub = subState.data ?? _subscriptionData ?? {};
    final plan = sub['plan'] as Map<String, dynamic>?;
    final planCode = (plan?['code'] ?? '').toString().toUpperCase();
    final isTrial = sub['is_trial'] == true || planCode == 'TRIAL';
    final isActive = sub['is_active'] == true;
    final isReadOnly = sub['is_read_only'] == true;
    final status = (sub['status'] ?? '').toString().toUpperCase();
    final isCancelled = sub['is_cancelled'] == true || status == 'CANCELLED';
    final isExpired = isReadOnly || status == 'EXPIRED';

    // 1. Nombre real del plan comercial o de prueba
    String planTitle;
    final rawPlanName = plan?['name'] as String?;
    if (isTrial) {
      planTitle = isExpired
          ? 'Período de prueba finalizado'
          : (rawPlanName != null && rawPlanName.trim().isNotEmpty
              ? rawPlanName.trim()
              : 'Periodo de Prueba Profesional');
      if (!isExpired && !planTitle.contains('6 Meses') && !planTitle.contains('Meses')) {
        planTitle = '$planTitle (6 Meses)';
      }
    } else {
      planTitle = isExpired
          ? 'Suscripción vencida'
          : (rawPlanName != null && rawPlanName.trim().isNotEmpty
              ? rawPlanName.trim()
              : 'Plan Profesional');
    }

    // 2. Cálculo dinámico de fecha de vencimiento y tiempo restante
    final endDateStr = sub['end_date'] as String?;
    DateTime? endDate;
    if (endDateStr != null) {
      endDate = DateTime.tryParse(endDateStr)?.toLocal();
    }
    final now = DateTime.now();
    int daysRemaining = 0;
    if (endDate != null) {
      final diff = endDate.difference(now);
      daysRemaining =
          diff.inSeconds > 0 ? (diff.inSeconds / 86400.0).ceil() : 0;
    } else {
      daysRemaining = sub['days_remaining'] as int? ?? 0;
    }
    final monthsRemaining = (daysRemaining / 30.4).ceil();
    final formattedEndDate =
        endDate != null ? _formatDate(endDate) : 'Sin fecha registrada';

    // 3. Textos y badges contextuales según estado real diferenciado
    String statusBadgeText;
    Color badgeBg;
    Color badgeTextColor;
    String countdownText;
    Color countdownColor;
    String descriptionText;

    if (isCancelled && (!isReadOnly || SubscriptionRepository.isDemoMode)) {
      statusBadgeText =
          SubscriptionRepository.isDemoMode ? 'CANCELADA (DEMO)' : 'CANCELADA';
      badgeBg = const Color(0xFFFEF3C7);
      badgeTextColor = const Color(0xFFB45309);
      if (SubscriptionRepository.isDemoMode) {
        if (endDate != null && endDate.isAfter(now)) {
          countdownText =
              'Suscripción cancelada (DEMO) · Vigente hasta el $formattedEndDate';
          countdownColor = const Color(0xFFD97706);
          descriptionText =
              'La cancelación se ejecutó en modo DEMO y no afecta la suscripción real en PostgreSQL. El acceso se mantendría hasta la fecha fin sin renovación automática.';
        } else {
          countdownText = 'Suscripción cancelada (DEMO) · No afecta PostgreSQL';
          countdownColor = const Color(0xFFD97706);
          descriptionText =
              'Cancelación procesada en modo DEMO para pruebas visuales. Tus métodos de pago han quedado desvinculados para edición o eliminación sin alterar registros en PostgreSQL.';
        }
      } else if (endDate != null && endDate.isAfter(now)) {
        countdownText =
            'Suscripción cancelada · Vigente hasta el $formattedEndDate ($daysRemaining días)';
        countdownColor = const Color(0xFFD97706);
        descriptionText =
            'Tu suscripción fue cancelada y no se renovará automáticamente. Mantienes el acceso a todas las funciones hasta el término del período pagado.';
      } else {
        countdownText = 'Período pagado finalizado';
        countdownColor = const Color(0xFFDC2626);
        descriptionText =
            'Tu suscripción fue cancelada y el período pagado ha terminado. Tu cuenta se encuentra en modo solo lectura.';
      }
    } else if (isExpired || (!isActive && !isTrial)) {
      statusBadgeText = 'VENCIDO';
      badgeBg = const Color(0xFFFEE2E2);
      badgeTextColor = const Color(0xFFDC2626);
      countdownText = endDate != null
          ? 'Venció el $formattedEndDate'
          : 'Modo solo lectura activado';
      countdownColor = const Color(0xFFDC2626);
      descriptionText = isTrial
          ? 'Tu período de prueba ha finalizado.\nTu cuenta se encuentra en modo solo lectura.\nPuedes consultar tus expedientes clínicos, pero las nuevas operaciones profesionales están temporalmente restringidas.'
          : 'Tu suscripción profesional ha vencido.\nTu cuenta se encuentra en modo solo lectura.\nPuedes consultar tus expedientes clínicos, pero las nuevas operaciones profesionales están temporalmente restringidas.';
    } else if (isTrial) {
      statusBadgeText = 'PRUEBA';
      badgeBg = const Color(0xFFE0E7FF);
      badgeTextColor = const Color(0xFF4338CA);
      countdownText = daysRemaining > 30
          ? 'Vence en $daysRemaining días ($monthsRemaining meses) · $formattedEndDate'
          : 'Vence en $daysRemaining días · $formattedEndDate';
      countdownColor = const Color(0xFF4F46E5);
      descriptionText =
          'Disfruta de todas las funciones profesionales. Al finalizar tu prueba, tu cuenta pasará a modo solo lectura.';
    } else {
      final isQaSandbox = sub['is_qa_sandbox_payment'] == true ||
          sub['is_simulated'] == true ||
          (sub['payment_origin']?.toString() ?? '') == 'QA_SANDBOX';
      statusBadgeText = isQaSandbox ? 'ACTIVO (QA)' : 'ACTIVO';
      badgeBg = const Color(0xFFDCFCE7);
      badgeTextColor = const Color(0xFF15803D);
      countdownText =
          'Plan Activo · Renueva el $formattedEndDate ($daysRemaining días)';
      countdownColor = const Color(0xFF16A34A);
      descriptionText = isQaSandbox
          ? 'Tu plan cuenta con acceso completo en entorno QA Sandbox (activación de pruebas sin cobro bancario real).'
          : 'Tu plan cuenta con acceso completo a IA de diagnósticos, gestión clínica multisede e invitaciones digitales.';
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final containerBg = isDark
        ? AppColors.figmaDarkCard
        : (isCancelled
            ? const Color(0xFFFFFBEB)
            : (isExpired ? const Color(0xFFFEF2F2) : const Color(0xFFEEF2FF)));
    final containerBorder = isDark
        ? (isExpired ? const Color(0xFF5C242A) : AppColors.figmaDarkBorder)
        : (isCancelled
            ? const Color(0xFFFDE68A)
            : (isExpired ? const Color(0xFFFECACA) : const Color(0xFFE0E7FF)));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: containerBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  planTitle,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  statusBadgeText,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: badgeTextColor,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            countdownText,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: countdownColor,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            descriptionText,
            style: TextStyle(
              fontSize: 11,
              height: 1.45,
              color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 14),

          // Botones de acción según el estado
          if (isExpired) ...[
            SizedBox(
              width: double.infinity,
              height: 40,
              child: OutlinedButton(
                key: const Key('o038_view_membership_status_button'),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFECACA),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  foregroundColor: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626),
                ),
                onPressed: () => context.push('/subscription/expired', extra: sub),
                child: const Text(
                  'Ver estado de membresía',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton(
                key: const Key('o038_renew_membership_button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? AppColors.figmaPurpleButton : const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => context.push('/settings/subscription/plans'),
                child: const Text(
                  'Renovar membresía',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton(
                key: const Key('o038_manage_subscription_button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark ? AppColors.figmaPurpleButton : const Color(0xFF4F46E5),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => context.push('/settings/subscription/plans'),
                child: Text(
                  isTrial ? 'Ver Planes de Suscripción' : 'Gestionar Suscripción',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // MÉTODOS DE PAGO (Nuevo Requerimiento PO)
  // ============================================================
  bool _isSubscriptionCurrentlyActive() {
    if (SubscriptionRepository.isDemoMode) {
      return SubscriptionRepository.isSubscriptionActive();
    }
    final subState = ref.read(subscriptionControllerProvider);
    final sub = subState.data ?? _subscriptionData ?? {};
    final status = (sub['status'] ?? '').toString().toUpperCase();
    final isActive = sub['is_active'] == true;
    final isTrial = sub['is_trial'] == true;
    final isReadOnly = sub['is_read_only'] == true;
    final hasConfirmedPayment = sub['has_confirmed_payment'] == true;
    return !isReadOnly && isActive && ((status == 'ACTIVE' && !isTrial) || hasConfirmedPayment);
  }

  Widget _buildPaymentMethodsSection() {
    final hasCard = SubscriptionRepository.hasLinkedCard();
    final hasYape = SubscriptionRepository.hasLinkedYape();

    // Condición PO: Si no tiene tarjeta ni Yape, NO mostrar el bloque.
    if (!hasCard && !hasYape) {
      return const SizedBox.shrink();
    }

    final card = SubscriptionRepository.getLinkedCard();
    final yape = SubscriptionRepository.getLinkedYape();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'MÉTODOS DE PAGO',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
              letterSpacing: 0.8,
            ),
          ),
        ),
        Container(
          key: const Key('payment_methods_card'),
          decoration: BoxDecoration(
            color: isDark ? AppColors.figmaDarkCard : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              if (hasCard)
                _buildPaymentMethodTile(
                  key: const Key('card_payment_method_tile'),
                  icon: Icons.credit_card_rounded,
                  iconBg: isDark ? const Color(0xFF1E293B) : const Color(0xFFEEF2FF),
                  iconColor: isDark ? AppColors.figmaCyanAccent : const Color(0xFF4F46E5),
                  title: 'Tarjeta ${card?['brand'] ?? 'Visa'} ****${card?['last_four'] ?? '4242'}',
                  subtitle: 'Para cargos automáticos',
                  editKey: const Key('edit_card_button'),
                  deleteKey: const Key('delete_card_button'),
                  onEdit: () => _handleEditPaymentMethod(isCard: true),
                  onDelete: () => _handleDeletePaymentMethod(isCard: true),
                ),
              if (hasCard && hasYape)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: 60,
                  endIndent: 16,
                  color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9),
                ),
              if (hasYape)
                _buildPaymentMethodTile(
                  key: const Key('yape_payment_method_tile'),
                  icon: Icons.smartphone_rounded,
                  iconBg: isDark ? const Color(0xFF1E293B) : const Color(0xFFF5E8FF),
                  iconColor: isDark ? const Color(0xFFC084FC) : const Color(0xFF732282),
                  title: 'Yape (${yape?['type'] ?? 'Autopago'})',
                  subtitle: yape?['phone_number'] != null
                      ? 'Código vinculado · ${yape!['phone_number']}'
                      : 'Código de aprobación vinculado',
                  editKey: const Key('edit_yape_button'),
                  deleteKey: const Key('delete_yape_button'),
                  onEdit: () => _handleEditPaymentMethod(isCard: false),
                  onDelete: () => _handleDeletePaymentMethod(isCard: false),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildPaymentMethodTile({
    Key? key,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Key editKey,
    required Key deleteKey,
    required VoidCallback onEdit,
    required VoidCallback onDelete,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: editKey,
            icon: Icon(
              Icons.edit_outlined,
              size: 19,
              color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B),
            ),
            tooltip: 'Editar método',
            visualDensity: VisualDensity.compact,
            onPressed: onEdit,
          ),
          IconButton(
            key: deleteKey,
            icon: const Icon(Icons.delete_outline_rounded, size: 19, color: Color(0xFFEF4444)),
            tooltip: 'Eliminar método',
            visualDensity: VisualDensity.compact,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }

  void _handleEditPaymentMethod({required bool isCard}) {
    final isSubActive = _isSubscriptionCurrentlyActive();
    if (isSubActive) {
      _showActiveSubscriptionWarningModal(
        isCard ? 'tu Tarjeta de crédito/débito' : 'tu cuenta Yape',
      );
      return;
    }
    if (isCard) {
      context.push('/settings/subscription/card').then((_) => setState(() {}));
    } else {
      context.push('/settings/subscription/yape').then((_) => setState(() {}));
    }
  }

  void _handleDeletePaymentMethod({required bool isCard}) {
    final isSubActive = _isSubscriptionCurrentlyActive();
    if (isSubActive) {
      _showActiveSubscriptionWarningModal(
        isCard ? 'tu Tarjeta de crédito/débito' : 'tu cuenta Yape',
      );
      return;
    }
    _confirmDeletePaymentMethod(isCard: isCard);
  }

  void _showActiveSubscriptionWarningModal(String methodTitle) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        actionsPadding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.shield_outlined, color: Color(0xFFD97706), size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Método de pago vinculado',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'No es posible editar ni eliminar $methodTitle porque se encuentra vinculado a una suscripción activa con pagos automáticos.',
              style: const TextStyle(fontSize: 14, color: Color(0xFF334155), height: 1.4),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 18, color: Color(0xFF0284C7)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Por seguridad de facturación, primero debes cancelar tu suscripción en Planes mensuales para desvincular o modificar este método.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('close_warning_modal_button'),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cerrar', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            key: const Key('go_to_cancel_subscription_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              context.push('/settings/subscription/plans').then((_) {
                _loadSubscription();
                setState(() {});
              });
            },
            child: const Text('Ir a cancelar suscripción', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _confirmDeletePaymentMethod({required bool isCard}) async {
    final methodLabel = isCard ? 'esta tarjeta' : 'este registro de Yape';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Eliminar método de pago', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        content: Text('¿Deseas eliminar $methodLabel de tus métodos de pago guardados?'),
        actions: [
          TextButton(
            key: const Key('cancel_delete_method_button'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            key: const Key('confirm_delete_method_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Eliminar', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() {
        if (isCard) {
          SubscriptionRepository.clearLinkedCard();
        } else {
          SubscriptionRepository.clearLinkedYape();
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isCard ? 'Tarjeta eliminada correctamente.' : 'Yape desvinculado correctamente.'),
          backgroundColor: const Color(0xFF166534),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}

class _SettingsNavTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final VoidCallback onTap;

  const _SettingsNavTile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
                ),
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Key? switchKey;

  const _SettingsSwitchTile({
    super.key,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.value,
    required this.onChanged,
    this.switchKey,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
                ),
              ),
            ),
            Switch.adaptive(
              key: switchKey,
              value: value,
              activeTrackColor: AppColors.figmaCyanAccent,
              inactiveTrackColor: isDark ? const Color(0xFF26374D) : const Color(0xFFCBD5E1),
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

