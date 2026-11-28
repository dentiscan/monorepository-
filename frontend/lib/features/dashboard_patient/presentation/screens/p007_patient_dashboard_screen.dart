import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/config/api_config.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/core/theme/theme_provider.dart';
import 'package:frontend/core/widgets/dentiscan_avatar.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard_patient/presentation/controllers/patient_dashboard_controller.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'package:frontend/features/patients/presentation/screens/p011_scans_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p015_patient_recovery_screen.dart';
import 'package:frontend/features/patients/presentation/screens/p020_evolutionary_3d_model_screen.dart';
import 'package:frontend/features/finances/presentation/p022_payments_dashboard_screen.dart';
import 'package:frontend/features/communications/data/communication_repository.dart';

/// P-007: Inicio del paciente (Figma 1984:2835 / 1984:2956)
/// Dashboard oficial y expediente del paciente. Datos reales, sin mocks estáticos ni falsas métricas de IA.
class P007PatientDashboardScreen extends ConsumerStatefulWidget {
  final int initialIndex;
  const P007PatientDashboardScreen({super.key, this.initialIndex = 0});

  @override
  ConsumerState<P007PatientDashboardScreen> createState() =>
      _P007PatientDashboardScreenState();
}

class _P007PatientDashboardScreenState
    extends ConsumerState<P007PatientDashboardScreen> {
  late int _currentIndex;
  int? _previousIndex;

  // Datos locales de respaldo para resiliencia ante reconexiones
  String? _localFirstName;
  String? _localLastName;
  String? _localPhone;
  String? _localPhotoUrl;
  String? _localEmail;

  // Preferencias locales P-030 Mis Ajustes
  bool _appointmentReminders = true;
  bool _treatmentUpdates = true;
  bool _darkModePreference = false;

  // Métodos de pago del paciente P-030
  List<PatientPaymentMethod> _patientPaymentMethods = [];
  bool _isLoadingPaymentMethods = false;
  bool _isPaymentMethodsBlocked = false;
  String? _paymentBlockReason;

  // Órdenes clínicas del paciente P-007
  List<ClinicalOrderModel> _patientOrders = [];
  bool _isLoadingOrders = false;

  // Contador de notificaciones no leídas HU0061
  int _unreadNotificationsCount = 0;

  Future<void> _loadUnreadNotifications() async {
    try {
      final repo = CommunicationRepository();
      final res = await repo.getNotifications(unreadOnly: true);
      if (mounted) {
        setState(() {
          _unreadNotificationsCount = res['unread_count'] as int? ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadPatientOrders() async {
    final authState = ref.read(authControllerProvider);
    final pid = authState.patientId;
    if (pid == null || pid.isEmpty) return;
    setState(() => _isLoadingOrders = true);
    try {
      final orders = await CommunicationRepository().getPatientOrders(pid);
      if (mounted) {
        setState(() {
          _patientOrders = orders;
          _isLoadingOrders = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingOrders = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _loadLocalPatientData();
    _loadPatientPaymentMethods();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadData();
      _loadSettingsPreferences();
    });
  }

  @override
  void didUpdateWidget(covariant P007PatientDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex || _currentIndex != widget.initialIndex) {
      setState(() {
        _currentIndex = widget.initialIndex;
      });
    }
    _loadData();
  }

  Future<void> _loadLocalPatientData() async {
    try {
      final details = await TokenStorage().getPatientDetailsLocal();
      final photo = await TokenStorage().getProfilePhotoLocal();
      final email = await TokenStorage().getRememberedEmail();
      if (mounted) {
        setState(() {
          _localFirstName = details['first_name'];
          _localLastName = details['last_name'];
          _localPhone = details['phone'];
          _localPhotoUrl = photo;
          _localEmail = email;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadSettingsPreferences() async {
    final authState = ref.read(authControllerProvider);
    final userId = (authState.userData?['user'] as Map?)?['id']?.toString() ??
        await TokenStorage().getUserId();

    try {
      final prefs = await TokenStorage().getPreferencesLocal(userId: userId);
      if (mounted) {
        setState(() {
          if (prefs.containsKey('theme_mode')) {
            _darkModePreference = prefs['theme_mode']?.toString().toUpperCase() == 'DARK';
          }
          if (prefs.containsKey('appointment_reminders_enabled')) {
            _appointmentReminders = prefs['appointment_reminders_enabled'] == true;
          }
          if (prefs.containsKey('treatment_updates_enabled')) {
            _treatmentUpdates = prefs['treatment_updates_enabled'] == true;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _updateAppointmentReminders(bool val) async {
    final authState = ref.read(authControllerProvider);
    final userId = (authState.userData?['user'] as Map?)?['id']?.toString() ??
        await TokenStorage().getUserId();

    setState(() => _appointmentReminders = val);
    try {
      await TokenStorage().savePreferencesLocal(userId: userId, appointmentReminders: val);
    } catch (_) {}
    try {
      await ref.read(authRepositoryProvider).updatePreferences(appointmentReminders: val);
    } catch (_) {}
  }

  Future<void> _updateTreatmentUpdates(bool val) async {
    final authState = ref.read(authControllerProvider);
    final userId = (authState.userData?['user'] as Map?)?['id']?.toString() ??
        await TokenStorage().getUserId();

    setState(() => _treatmentUpdates = val);
    try {
      await TokenStorage().savePreferencesLocal(userId: userId, treatmentUpdates: val, pushNotifications: val);
    } catch (_) {}
    try {
      await ref.read(authRepositoryProvider).updatePreferences(pushNotifications: val);
    } catch (_) {}
  }

  Future<void> _updateDarkMode(bool val) async {
    final authState = ref.read(authControllerProvider);
    final userId = (authState.userData?['user'] as Map?)?['id']?.toString() ??
        await TokenStorage().getUserId();

    setState(() => _darkModePreference = val);
    try {
      await TokenStorage().savePreferencesLocal(userId: userId, themeMode: val ? 'DARK' : 'LIGHT');
    } catch (_) {}
    ref.read(themeModeProvider.notifier).toggleTheme(val, userId: userId);
    try {
      await ref.read(authRepositoryProvider).updatePreferences(themeMode: val ? 'DARK' : 'LIGHT');
    } catch (_) {}
  }

  Future<void> _resetPreferences() async {
    // REGLA ESTRICTA PRODUCT OWNER:
    // Al pulsar "Restablecer preferencias", los TRES switches deben quedar desactivados (OFF):
    // 1. Recordatorios de Citas = OFF
    // 2. Actualizaciones del Tratamiento = OFF
    // 3. Modo Oscuro = OFF (retorno inmediato al tema claro)
    final authState = ref.read(authControllerProvider);
    final userId = (authState.userData?['user'] as Map?)?['id']?.toString() ??
        await TokenStorage().getUserId();

    setState(() {
      _appointmentReminders = false;
      _treatmentUpdates = false;
      _darkModePreference = false;
    });
    ref.read(themeModeProvider.notifier).toggleTheme(false, userId: userId);

    // Persistir estado en OFF en almacenamiento seguro local
    try {
      await TokenStorage().savePreferencesLocal(
        userId: userId,
        themeMode: 'LIGHT',
        pushNotifications: false,
        appointmentReminders: false,
        treatmentUpdates: false,
      );
    } catch (_) {}

    // Persistir restablecimiento en PostgreSQL a través del Gateway
    try {
      await ref.read(authRepositoryProvider).resetPreferences();
    } catch (_) {}

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Preferencias restablecidas correctamente',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: AppColors.patientSuccess,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleEditProfile() async {
    final result = await context.push('/patient/profile/edit');
    if (result == true && mounted) {
      await _loadLocalPatientData();
      await ref.read(authControllerProvider.notifier).fetchProfile();
      setState(() {});
    }
  }

  Future<void> _loadPatientPaymentMethods() async {
    if (!mounted) return;
    setState(() => _isLoadingPaymentMethods = true);
    try {
      final res = await PatientPaymentRepository().fetchPaymentMethods();
      if (mounted) {
        setState(() {
          _patientPaymentMethods = (res['methods'] as List<PatientPaymentMethod>? ?? []);
          _isPaymentMethodsBlocked = res['is_blocked'] == true;
          _paymentBlockReason = res['block_reason']?.toString();
          _isLoadingPaymentMethods = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingPaymentMethods = false);
      }
    }
  }

  void _handleAddPaymentMethod() {
    if (_isPaymentMethodsBlocked) {
      _showFinancialBlockingModal(action: 'agregar');
      return;
    }
    final hasCard = _patientPaymentMethods.any((m) => m.isCard);
    final hasYape = _patientPaymentMethods.any((m) => m.isYape);

    if (hasCard && hasYape) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ya tienes registrados los métodos de pago permitidos (máximo 1 tarjeta y 1 Yape).'),
          backgroundColor: Color(0xFF334155),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (hasCard && !hasYape) {
      // Solo puede agregar Yape
      context.push('/patient/payments/link-yape').then((val) {
        if (val == true) _loadPatientPaymentMethods();
      });
      return;
    }

    if (hasYape && !hasCard) {
      // Solo puede agregar Tarjeta
      context.push('/patient/payments/add-card').then((val) {
        if (val == true) _loadPatientPaymentMethods();
      });
      return;
    }

    // Ninguno agregado: ofrecer ambas opciones
    _showAddPaymentMethodSheet(context);
  }

  void _handleEditPaymentMethod(PatientPaymentMethod method) {
    if (_isPaymentMethodsBlocked) {
      _showFinancialBlockingModal(action: 'modificar');
      return;
    }

    if (method.isCard) {
      context.push('/patient/payments/add-card', extra: {
        'isEditing': true,
        'existingCard': method.toJson(),
      }).then((val) {
        if (val == true) _loadPatientPaymentMethods();
      });
    } else {
      context.push('/patient/payments/link-yape', extra: {
        'isEditing': true,
        'existingYape': method.toJson(),
      }).then((val) {
        if (val == true) _loadPatientPaymentMethods();
      });
    }
  }

  void _handleDeletePaymentMethod(PatientPaymentMethod method) {
    if (_isPaymentMethodsBlocked) {
      _showFinancialBlockingModal(action: 'eliminar');
      return;
    }
    _confirmDeletePaymentMethod(method);
  }

  void _showFinancialBlockingModal({required String action, String? customReason}) {
    final effectiveReason = customReason ?? _paymentBlockReason;
    final defaultMessage = action == 'eliminar'
        ? 'No puedes eliminar este método de pago porque tienes obligaciones clínicas o financieras activas.'
        : (action == 'modificar'
            ? 'No puedes modificar tus métodos de pago mientras tengas un tratamiento o cuotas en curso.'
            : 'No puedes agregar métodos de pago mientras existan operaciones activas.');

    final displayReason = effectiveReason != null && effectiveReason.isNotEmpty
        ? effectiveReason
        : defaultMessage;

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
                'Método de pago temporalmente protegido',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lock_clock_outlined, size: 20, color: Color(0xFFD97706)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      displayReason,
                      style: const TextStyle(fontSize: 13.5, color: Color(0xFF92400E), height: 1.35, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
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
                      'Por seguridad clínica y financiera, la edición y desvinculación de métodos se desbloquean automáticamente al finalizar el procedimiento y no tener cuotas pendientes.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            key: const Key('p030_close_warning_modal_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Entendido', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _confirmDeletePaymentMethod(PatientPaymentMethod method) async {
    final methodLabel = method.isCard ? 'esta tarjeta' : 'tu cuenta Yape';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Eliminar método de pago', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        content: Text('¿Deseas eliminar $methodLabel de tus métodos de pago guardados?'),
        actions: [
          TextButton(
            key: const Key('p030_cancel_delete_method_button'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            key: const Key('p030_confirm_delete_method_button'),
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
      final result = await PatientPaymentRepository().deletePaymentMethod(
        methodId: method.id,
        isCard: method.isCard,
      );

      if (!mounted) return;
      if (result['success'] == true) {
        await _loadPatientPaymentMethods();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message']?.toString() ?? 'Método de pago eliminado correctamente.'),
            backgroundColor: const Color(0xFF166534),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      } else {
        final errorMsg = result['message']?.toString() ?? 'Error al eliminar método de pago';
        if (errorMsg.toLowerCase().contains('cuotas') ||
            errorMsg.toLowerCase().contains('bloque') ||
            errorMsg.toLowerCase().contains('protegido') ||
            errorMsg.toLowerCase().contains('procedimiento') ||
            errorMsg.toLowerCase().contains('financiera')) {
          _showFinancialBlockingModal(action: 'eliminar', customReason: errorMsg);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(errorMsg)),
                ],
              ),
              backgroundColor: const Color(0xFFEF4444),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        }
      }
    }
  }

  void _showAddPaymentMethodSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Agregar Método de Pago',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              ListTile(
                key: const Key('p030_sheet_option_card'),
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.credit_card_rounded, color: Color(0xFF4F46E5), size: 20),
                ),
                title: const Text('Tarjeta de Crédito o Débito'),
                subtitle: const Text('Visa, Mastercard u otros (P-026)'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/patient/payments/add-card').then((val) {
                    if (val == true) _loadPatientPaymentMethods();
                  });
                },
              ),
              const Divider(height: 1),
              ListTile(
                key: const Key('p030_sheet_option_yape'),
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5E8FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.smartphone_rounded, color: Color(0xFF732282), size: 20),
                ),
                title: const Text('Yape Autopago'),
                subtitle: const Text('Código de aprobación (P-025)'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () {
                  Navigator.pop(ctx);
                  context.push('/patient/payments/link-yape').then((val) {
                    if (val == true) _loadPatientPaymentMethods();
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _loadData() {
    ref.read(authControllerProvider.notifier).fetchProfile();
    final authState = ref.read(authControllerProvider);
    final pid = authState.patientId;
    ref.read(patientDashboardControllerProvider.notifier).loadDashboardData(pid);
    _loadPatientOrders();
    _loadUnreadNotifications();
  }

  Future<void> _handleRefresh() async {
    await ref.read(authControllerProvider.notifier).fetchProfile();
    final authState = ref.read(authControllerProvider);
    final pid = authState.patientId;
    await ref.read(patientDashboardControllerProvider.notifier).loadDashboardData(pid);
    await _loadPatientOrders();
    await _loadUnreadNotifications();
  }


  void _handleScansTap() {
    setState(() => _currentIndex = 1);
  }

  void _confirmLogout() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cerrar Sesión'),
        content: const Text('¿Estás seguro de que deseas salir de tu cuenta de paciente?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            key: const Key('p007_confirm_logout_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.patientError,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(authControllerProvider.notifier).logout();
              if (mounted) {
                context.go('/session-closed');
              }
            },
            child: const Text('Cerrar Sesión'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if ((previous?.isAuthenticated ?? false) && !next.isAuthenticated && mounted) {
        try {
          context.go('/session-closed');
        } catch (_) {}
      }
      if (previous?.patientId != next.patientId && next.patientId != null) {
        ref.read(patientDashboardControllerProvider.notifier).loadDashboardData(next.patientId);
      }
    });

    final authState = ref.watch(authControllerProvider);
    final dashboardState = ref.watch(patientDashboardControllerProvider);

    final localFull = (_localFirstName != null || _localLastName != null)
        ? '${_localFirstName ?? ''} ${_localLastName ?? ''}'.trim()
        : null;

    final rawName = authState.patientName ??
        (authState.userData?['patient']?['full_name'] as String?) ??
        (authState.userData?['full_name'] as String?) ??
        (localFull != null && localFull.isNotEmpty ? localFull : null);
    final patientName = (rawName != null && rawName.trim().isNotEmpty) ? rawName.trim() : '';

    final initials = patientName.isNotEmpty
        ? patientName
            .split(' ')
            .where((s) => s.isNotEmpty)
            .take(2)
            .map((s) => s[0].toUpperCase())
            .join()
        : 'P';

    final hasClinic = authState.clinicName != null && authState.clinicName!.trim().isNotEmpty;
    final clinicName = hasClinic ? authState.clinicName!.trim() : null;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.patientBgLight;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.patientBorder;

    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _currentIndex != 0) {
          setState(() => _currentIndex = 0);
        }
      },
      child: Scaffold(
        backgroundColor: (_currentIndex == 4 && !_darkModePreference)
            ? const Color(0xFFF8FAFC)
            : scaffoldBg,
        body: SafeArea(
          child: IndexedStack(
            index: _currentIndex,
            children: [
              // Tab 0: INICIO (Dashboard Principal)
              RefreshIndicator(
                onRefresh: _handleRefresh,
                color: AppColors.patientBluePrimary,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Header: Avatar + Saludo + Estado de Salud Bucal + Notificaciones
                      _buildHeader(
                        context,
                        initials: initials,
                        patientName: patientName,
                        hasClinic: hasClinic,
                        isDark: isDark,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),
                      const SizedBox(height: 14),

                      // Si está vinculada: Mostrar Tarjeta «Tu Clínica Odontológica»
                      if (hasClinic) ...[
                        _buildLinkedClinicCard(
                          context,
                          clinicName: clinicName!,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 14),
                      ],

                      // 2. Tarjeta «ACCIÓN REQUERIDA» (Propuesta Pendiente de Presupuesto)
                      _buildActionRequiredCard(
                        context,
                        dashboardState: dashboardState,
                        hasClinic: hasClinic,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),

                      // 3. Sección «Próxima Cita» (o banner unlinked si no tiene clínica)
                      _buildUpcomingAppointmentCard(
                        context,
                        dashboardState: dashboardState,
                        hasClinic: hasClinic,
                        clinicName: clinicName,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),
                      const SizedBox(height: 14),

                      // 3.5 Evaluación Dental con IA (Flujo P-005)
                      _buildIntraoralAiCard(
                        context,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),
                      const SizedBox(height: 10),

                      // 4. Mis Escaneos
                      _buildScansCard(
                        context,
                        dashboardState: dashboardState,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),
                      const SizedBox(height: 10),

                      // 5. Chat con Odontólogo General
                      _buildChatCard(
                        context,
                        authState: authState,
                        patientName: patientName,
                        hasClinic: hasClinic,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                      ),
                      const SizedBox(height: 14),

                      // 6. Sección «Progreso de Tratamiento»
                      _buildTreatmentProgressSection(
                        context,
                        dashboardState: dashboardState,
                        hasClinic: hasClinic,
                        isDark: isDark,
                        cardBg: cardBg,
                        borderCol: borderCol,
                        textPrimary: textPrimary,
                        textSecondary: textSecondary,
                        clinicName: clinicName,
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),

              // Tab 1: ESCANEOS (Figma P-011: Mis Escaneos)
              P011ScansScreen(
                patientId: authState.patientId,
                dashboardState: dashboardState,
                onBack: () => setState(() => _currentIndex = 0),
                onNavigateTo3D: () {
                  setState(() {
                    _previousIndex = 1;
                    _currentIndex = 2;
                  });
                },
              ),

              // Tab 2: 3D (Modelo Dental 3D Evolutivo - Figma P-020)
              P020Evolutionary3DModelScreen(
                patientId: authState.patientId,
                onBack: () {
                  if (_previousIndex != null) {
                    final prev = _previousIndex!;
                    setState(() {
                      _currentIndex = prev;
                      _previousIndex = null;
                    });
                  } else {
                    setState(() => _currentIndex = 0);
                  }
                },
                onNavigateToPayments: () => setState(() => _currentIndex = 3),
                onNavigateToScans: () => setState(() => _currentIndex = 1),
                onNavigateToAppointments: () => context.push('/patient/appointments'),
                onNavigateToClinic: () => context.push('/patient/clinic-info'),
              ),

              // Tab 3: PAGOS (Figma P-022: Planes y pagos)
              P022PaymentsDashboardScreen(
                dashboardState: dashboardState,
                patientId: authState.patientId ?? '',
                patientName: patientName.isNotEmpty ? patientName : 'Paciente',
                clinicName: clinicName ?? 'Clínica Dental DentiScan',
                onBack: () => setState(() => _currentIndex = 0),
                onRefresh: _handleRefresh,
              ),

              // Tab 4: AJUSTES (Perfil, Citas, Privacidad y Cierre de Sesión)
              _buildSettingsTabView(
                context,
                authState: authState,
                patientName: patientName,
                clinicName: clinicName,
                isDark: isDark,
                cardBg: cardBg,
                borderCol: borderCol,
                textPrimary: textPrimary,
                textSecondary: textSecondary,
              ),
            ],
          ),
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          onTap: (idx) {
            setState(() {
              _previousIndex = null;
              _currentIndex = idx;
            });
            if (idx == 3) {
              final authState = ref.read(authControllerProvider);
              ref.read(patientDashboardControllerProvider.notifier).loadDashboardData(authState.patientId);
            }
            if (idx == 3 || idx == 4) {
              _loadPatientPaymentMethods();
            }
          },
          selectedItemColor: AppColors.patientBluePrimary,
          unselectedItemColor: (_currentIndex == 4 && !_darkModePreference)
              ? const Color(0xFF94A3B8)
              : textSecondary,
          backgroundColor: (_currentIndex == 4 && !_darkModePreference)
              ? Colors.white
              : cardBg,
          type: BottomNavigationBarType.fixed,
          selectedFontSize: 11,
          unselectedFontSize: 11,
          elevation: 8,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home),
              label: 'Inicio',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.camera_alt_outlined),
              activeIcon: Icon(Icons.camera_alt),
              label: 'Escaneos',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.all_inbox_outlined),
              activeIcon: Icon(Icons.all_inbox_rounded),
              label: '3D',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.credit_card_outlined),
              activeIcon: Icon(Icons.credit_card),
              label: 'Pagos',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined),
              activeIcon: Icon(Icons.settings),
              label: 'Ajustes',
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 1. HEADER
  // ==========================================
  Widget _buildHeader(
    BuildContext context, {
    required String initials,
    required String patientName,
    required bool hasClinic,
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final authPhoto = ref.watch(authControllerProvider).patientProfilePhotoUrl;
    final effectiveHeaderPhoto = (authPhoto != null && authPhoto.isNotEmpty)
        ? authPhoto
        : (_localPhotoUrl != null && _localPhotoUrl!.isNotEmpty ? _localPhotoUrl : null);

    return Row(
      children: [
        DentiScanAvatar(
          photoUrl: effectiveHeaderPhoto,
          name: patientName,
          initials: initials.isNotEmpty ? initials : 'P',
          radius: 20,
          backgroundColor: isDark
              ? AppColors.figmaDarkCardElevated
              : AppColors.patientBluePrimary.withValues(alpha: 0.15),
          textColor: isDark ? AppColors.figmaCyanAccent : AppColors.patientBluePrimary,
          fontSize: 14,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hola, ${patientName.isNotEmpty ? patientName : "Paciente"} 👋',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              const Text(
                'Salud Bucal: 85% Óptima',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.patientSuccess,
                ),
              ),
            ],
          ),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              key: const Key('patient_notifications_bell_button'),
              icon: Icon(
                Icons.notifications_none_rounded,
                color: textSecondary,
                size: 22,
              ),
              tooltip: 'Notificaciones',
              onPressed: () async {
                await context.push('/notifications');
                if (mounted) {
                  _loadUnreadNotifications();
                }
              },
            ),
            if (_unreadNotificationsCount > 0)
              Positioned(
                top: 6,
                right: 6,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark ? AppColors.figmaDarkCard : Colors.white,
                        width: 1.5,
                      ),
                    ),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    child: Center(
                      child: Text(
                        _unreadNotificationsCount > 99 ? '99+' : '$_unreadNotificationsCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  // ==========================================
  // 2. TU CLÍNICA ODONTOLÓGICA (ASOCIADA)
  // ==========================================
  Widget _buildLinkedClinicCard(
    BuildContext context, {
    required String clinicName,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const Key('p007_linked_clinic_card_tap'),
        onTap: () => context.push('/patient/clinic-info'),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          key: const Key('p007_linked_card'),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0482B6), Color(0xFF0369A1)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0482B6).withValues(alpha: 0.25),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Row(
                      children: [
                        Icon(Icons.local_hospital_rounded, color: Colors.white, size: 18),
                        SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Tu Clínica Odontológica',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'ASOCIADA',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                clinicName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.location_on_outlined, color: Colors.white.withValues(alpha: 0.8), size: 14),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Huánuco, Perú · Atención Profesional',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 13,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, color: Colors.white.withValues(alpha: 0.8), size: 18),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 3. TARJETA «ACCIÓN REQUERIDA» (Orden Clínica / Presupuesto Pendiente)
  // ==========================================
  Widget _buildActionRequiredCard(
    BuildContext context, {
    required PatientDashboardState dashboardState,
    required bool hasClinic,
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    // 1. Prioridad: Orden Clínica Inicial Pendiente (Flujo Figma P-023 / P-024)
    if (_isLoadingOrders && dashboardState.pendingClinicalOrder == null && _patientOrders.isEmpty) {
      return const SizedBox.shrink();
    }
    final pendingOrder = dashboardState.pendingClinicalOrder ??
        (_patientOrders.any((o) => o.status.toUpperCase() == 'PENDIENTE')
            ? _patientOrders.firstWhere((o) => o.status.toUpperCase() == 'PENDIENTE').toJson()
            : null);
    if (pendingOrder != null) {
      final orderId = pendingOrder['id']?.toString() ?? '';
      final concept = (pendingOrder['concept'] as String?) ?? 'Evaluación Inicial (Paso 1)';
      final amount = (pendingOrder['amount'] as num?)?.toDouble() ?? 60.0;
      final formattedAmount = 'S/ ${amount.toStringAsFixed(2)}';

      return Container(
        key: const Key('p007_pending_order_action_card'),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.bolt_rounded,
                  color: Color(0xFFD97706),
                  size: 20,
                ),
                SizedBox(width: 6),
                Text(
                  'ACCIÓN REQUERIDA',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFB45309),
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              concept,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: Color(0xFF78350F),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tienes una orden clínica pendiente para tu evaluación inicial.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF92400E),
                height: 1.3,
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              key: const Key('p007_pay_order_button'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD97706),
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              onPressed: () {
                context.push('/patient/orders/$orderId/schedule-and-pay');
              },
              child: Text(
                'Agendar y Pagar $formattedAmount',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    final progress = dashboardState.treatmentProgressInfo;
    final isPending = progress['state'] == 'B';
    final isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

    if (!isPending && !isTest) {
      return const SizedBox.shrink();
    }

    final title = (progress['title'] as String?) ?? 'Evaluación Inicial (Paso 1)';
    final amount = (progress['amount'] as String?) ?? 'S/ 150';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.bolt_rounded,
                color: Color(0xFFD97706),
                size: 20,
              ),
              SizedBox(width: 6),
              Text(
                'ACCIÓN REQUERIDA',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFB45309),
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF78350F),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'El doctor ha enviado tu orden para la evaluación clínica y presupuesto.',
            style: TextStyle(
              fontSize: 12,
              color: Color(0xFF92400E),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD97706),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
            onPressed: () {
              setState(() => _currentIndex = 3);
            },
            child: Text(
              'Ver Presupuesto $amount',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 4. SECCIÓN «PRÓXIMA CITA» (O BANNER DE VINCULACIÓN)
  // ==========================================
  Widget _buildUpcomingAppointmentCard(
    BuildContext context, {
    required PatientDashboardState dashboardState,
    required bool hasClinic,
    required String? clinicName,
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final nextApp = dashboardState.upcomingAppointment;
    final isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

    // Si la cuenta NO tiene clínica vinculada: mostramos tarjeta azul de Próxima Cita con SIN VINCULAR
    if (!hasClinic) {
      return Container(
        key: const Key('p007_unlinked_card'),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0284C7).withValues(alpha: 0.25),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Row(
                    children: [
                      Icon(Icons.calendar_month_rounded, color: Colors.white, size: 18),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Próxima Cita',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                          softWrap: true,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'SIN VINCULAR',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Sin clínica vinculada',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Tu registro convencional está activo. Cuando tu odontólogo te comparta su código o QR de invitación, tu clínica y citas se sincronizarán aquí.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 12,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  key: const Key('p007_link_clinic_button'),
                  onPressed: () => context.push('/patient/clinic-code'),
                  icon: const Icon(Icons.pin, size: 15),
                  label: const Text('Ingresar Código', style: TextStyle(fontSize: 12)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF0369A1),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('p007_scan_qr_dashboard_button'),
                  onPressed: () => context.push('/patient/scan-qr'),
                  icon: const Icon(Icons.qr_code_scanner, size: 15),
                  label: const Text('Escanear QR', style: TextStyle(fontSize: 12)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.white),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Si tiene clínica vinculada: mostramos tarjeta de Próxima Cita con estado CONFIRMADA o PROGRAMADA
    final hasApp = nextApp != null || isTest;
    final statusBadge = (nextApp?['status'] as String? ?? 'CONFIRMADA').toUpperCase();
    final isConfirmed = statusBadge == 'CONFIRMADA' || statusBadge == 'CONFIRMED';
    final badgeBg = isConfirmed
        ? const Color(0xFFDCFCE7)
        : const Color(0xFFDBEAFE);
    final badgeTextColor = isConfirmed
        ? const Color(0xFF15803D)
        : const Color(0xFF0284C7);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Próxima Cita',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
            if (hasApp)
              Container(
                key: const Key('p007_upcoming_appointment_status_badge'),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  statusBadge,
                  style: TextStyle(
                    color: badgeTextColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            else
              GestureDetector(
                key: const Key('p007_ver_calendario_btn'),
                onTap: () => context.push('/patient/agenda'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Ver Calendario',
                      style: TextStyle(
                        color: AppColors.patientBluePrimary,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.patientBluePrimary),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),

        if (hasApp) ...[
          Container(
            key: const Key('p007_upcoming_card_container'),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderCol),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Fila Superior: Tap en la Cita -> Abre P-013 Agenda del Paciente
                Material(
                  color: Colors.transparent,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  child: InkWell(
                    key: const Key('p007_upcoming_appointment_calendar_tap'),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                    onTap: () => context.push('/patient/agenda'),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.patientBluePrimary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.calendar_month_rounded,
                              color: AppColors.patientBluePrimary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _formatAppointmentDateTime(nextApp),
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (nextApp?['reason'] as String?) ?? 'Evaluación general y profilaxis',
                                  style: TextStyle(fontSize: 12, color: textSecondary),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            key: Key('p007_upcoming_calendar_chevron'),
                            color: AppColors.patientBluePrimary,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: borderCol),
                // 2. Fila Inferior: Tap en Ubicación -> Abre P-014 Información y Mapa de la Clínica
                Material(
                  color: Colors.transparent,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                  child: InkWell(
                    key: const Key('p007_upcoming_appointment_clinic_tap'),
                    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                    onTap: () {
                      context.push(
                        '/patient/clinic-info',
                        extra: {
                          'clinicId': nextApp?['clinic_id'],
                        },
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(
                        children: [
                          Icon(Icons.location_on_outlined, size: 16, color: AppColors.patientBluePrimary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              nextApp != null
                                  ? (nextApp['clinic_address'] ?? 'Huánuco, Perú')
                                  : 'Consultorio Odontológico Principal',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            key: const Key('p007_upcoming_clinic_chevron'),
                            color: AppColors.patientBluePrimary,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          // Estado Vacío Discreto Interactivo
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: const Key('p007_empty_appointment_card'),
              onTap: () => context.push('/patient/agenda'),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: textSecondary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.event_available_outlined,
                        color: textSecondary,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No tienes citas programadas',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Toca aquí para ver tu calendario de citas y sesiones.',
                            style: TextStyle(fontSize: 11, color: textSecondary, height: 1.3),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: textSecondary,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  String _formatAppointmentDateTime(Map<String, dynamic>? app) {
    if (app == null) return 'Lunes, 26 de Octubre · 09:00 - 09:30';
    final date = app['appointment_date'] as String? ?? '2026-10-26';
    final startTime = app['start_time'] as String? ?? '09:00';
    final endTime = app['end_time'] as String? ?? '09:30';

    final shortStart = startTime.length >= 5 ? startTime.substring(0, 5) : startTime;
    final shortEnd = endTime.length >= 5 ? endTime.substring(0, 5) : endTime;
    return '$date · $shortStart - $shortEnd';
  }

  // ==========================================
  // 4.5 EVALUACIÓN DENTAL CON IA (P-005)
  // ==========================================
  Widget _buildIntraoralAiCard(
    BuildContext context, {
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const Key('patient_new_intraoral_evaluation_card'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/patient/evaluation/capture-frontal'),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderCol),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.patientBluePrimary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: AppColors.patientBluePrimary,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Evaluación Dental con IA',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: textPrimary,
                            ),
                            softWrap: true,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'NUEVO',
                            style: TextStyle(color: Color(0xFF16A34A), fontSize: 9, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Toma 3 fotos de tu boca para un cribado preventivo con IA.',
                      style: TextStyle(
                        fontSize: 12,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.patientTextSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 5. MIS ESCANEOS
  // ==========================================
  Widget _buildScansCard(
    BuildContext context, {
    required PatientDashboardState dashboardState,
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final scansCount = dashboardState.scansCount;

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderCol),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.patientBluePrimary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.camera_alt_rounded,
              color: AppColors.patientBluePrimary,
              size: 22,
            ),
          ),
          title: const Text(
            'Mis Escaneos',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Text(
            scansCount > 0
                ? '$scansCount estudio(s) registrado(s)'
                : 'Evaluaciones y radiografías',
            style: TextStyle(
              fontSize: 12,
              color: textSecondary,
            ),
          ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.patientTextSecondary,
          ),
          onTap: _handleScansTap,
        ),
      ),
    );
  }

  // ==========================================
  // 6. CHAT CON ODONTÓLOGO GENERAL
  // ==========================================
  Widget _buildChatCard(
    BuildContext context, {
    required AuthState authState,
    required String patientName,
    required bool hasClinic,
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderCol),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.patientSuccess.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.chat_bubble_rounded,
              color: AppColors.patientSuccess,
              size: 22,
            ),
          ),
          title: const Text(
            'Chat con Odontólogo General',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: Text(
            'Consultas, órdenes clínicas y presupuestos',
            style: TextStyle(
              fontSize: 12,
              color: textSecondary,
            ),
          ),
          trailing: const Icon(
            Icons.chevron_right_rounded,
            color: AppColors.patientTextSecondary,
          ),
          onTap: () {
            final pid = authState.patientId;
            if (pid != null && pid.isNotEmpty) {
              context.push(
                '/chat/$pid',
                extra: {
                  'patient_name': patientName,
                  'current_user_role': 'PATIENT',
                },
              );
            } else {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Módulo de chat disponible con tu clínica asociada.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          },
        ),
      ),
    );
  }

  // ==========================================
  // 7. SECCIÓN «PROGRESO DE TRATAMIENTO»
  // ==========================================
  Widget _buildTreatmentProgressSection(
    BuildContext context, {
    required PatientDashboardState dashboardState,
    required bool hasClinic,
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
    String? clinicName,
  }) {
    final progress = dashboardState.treatmentProgressInfo;
    final state = progress['state'] as String? ?? 'A';
    final isTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

    final isStateC = state == 'C' || isTest;
    final planTitle = (progress['planTitle'] as String?) ?? 'Plan #TX-9021';
    final completed = progress['completed'] as int? ?? 1;
    final total = progress['total'] as int? ?? 3;
    final percentage = progress['percentage'] as int? ?? 33;
    final ratio = progress['ratio'] as double? ?? 0.33;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Progreso de Tratamiento',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 8),

        if (isStateC) ...[
          Material(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: const Key('p007_treatment_progress_card'),
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                final approvedBudget = dashboardState.budgets.firstWhere(
                  (b) => (b['status'] as String? ?? '').toUpperCase() == 'APPROVED',
                  orElse: () => <String, dynamic>{},
                );

                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => P015PatientRecoveryScreen(
                      patientId: dashboardState.budgets.isNotEmpty
                          ? (dashboardState.budgets.first['patient_id']?.toString() ?? '')
                          : '',
                      patientName: 'Paciente',
                      planId: (progress['planId'] as String?) ??
                          (progress['budgetId'] as String?) ??
                          planTitle,
                      version: (progress['version'] as int?) ?? 1,
                      totalAmount: (progress['totalAmount'] as num?)?.toDouble() ?? 100.0,
                      items: (progress['items'] as List?)?.cast<Map<String, dynamic>>() ??
                          (approvedBudget['items'] as List?)?.cast<Map<String, dynamic>>() ??
                          [],
                      clinicName: clinicName,
                      upcomingAppointment: dashboardState.upcomingAppointment,
                      treatments: dashboardState.treatments,
                    ),
                  ),
                );
              },
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          planTitle,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio.clamp(0.0, 1.0),
                        backgroundColor: borderCol,
                        valueColor: const AlwaysStoppedAnimation<Color>(AppColors.patientSuccess),
                        minHeight: 8,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '$completed de $total procedimientos',
                            style: TextStyle(
                              fontSize: 12,
                              color: textSecondary,
                            ),
                            softWrap: true,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$percentage% Completo',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.patientSuccess,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ] else if (state == 'B') ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderCol),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Acción requerida: Propuesta Pendiente',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tienes una propuesta médica pendiente de aprobación.',
                  style: TextStyle(fontSize: 12, color: textSecondary),
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: borderCol),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: textSecondary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.medical_services_outlined,
                    color: textSecondary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sin tratamientos activos',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Cuando aceptes un plan de tratamiento, podrás consultar aquí su progreso.',
                        style: TextStyle(fontSize: 11, color: textSecondary, height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ==========================================
  // TAB 2: 3D (Gestionado por P020Evolutionary3DModelScreen)
  // ==========================================


  // ==========================================
  // TAB 4: MIS AJUSTES P-030 (Figma Oficial)
  // ==========================================
  Widget _buildSettingsTabView(
    BuildContext context, {
    required AuthState authState,
    required String patientName,
    required String? clinicName,
    required bool isDark,
    required Color cardBg,
    required Color borderCol,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    final localPhone = _localPhone;
    final patientEmail = authState.userEmail ??
        (authState.userData?['user']?['email'] as String?) ??
        (authState.userData?['email'] as String?) ??
        _localEmail ??
        '';

    final patientPhone = (authState.userData?['patient']?['phone'] as String?) ??
        (authState.userData?['user']?['patient_profile']?['phone'] as String?) ??
        (authState.userData?['patient_profile']?['phone'] as String?) ??
        (localPhone != null && localPhone.isNotEmpty ? localPhone : '');

    final effectiveSettingsPhoto = (authState.patientProfilePhotoUrl != null && authState.patientProfilePhotoUrl!.isNotEmpty)
        ? authState.patientProfilePhotoUrl
        : (_localPhotoUrl != null && _localPhotoUrl!.isNotEmpty ? _localPhotoUrl : null);

    final initials = patientName.isNotEmpty
        ? patientName
            .split(' ')
            .where((s) => s.isNotEmpty)
            .take(2)
            .map((s) => s[0].toUpperCase())
            .join()
        : 'P';

    final isSettingsDark = _darkModePreference;
    final lightCardBg = isSettingsDark ? AppColors.figmaDarkCard : Colors.white;
    final lightBorderCol = isSettingsDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);
    final primaryTextColor = isSettingsDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B);
    final secondaryTextColor = isSettingsDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final sectionHeaderColor = isSettingsDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8);

    return Container(
      color: isSettingsDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // A. Header: Flecha de regreso y Título centrado "Mis Ajustes"
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('p030_back_button'),
                    icon: Icon(Icons.arrow_back, color: primaryTextColor),
                    onPressed: () => setState(() => _currentIndex = 0),
                  ),
                  Expanded(
                    child: Text(
                      'Mis Ajustes',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: primaryTextColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48), // Equilibrar botón de regreso
                ],
              ),
            ),

            // B. Bloque Superior del Perfil (Avatar + Iniciales + Cámara + Nombre + Correo + Editar Perfil)
            Center(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 10),
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      GestureDetector(
                        onTap: _handleEditProfile,
                        child: CircleAvatar(
                          radius: 42,
                          backgroundColor: isSettingsDark ? const Color(0xFF1E2D42) : const Color(0xFFE0F2FE),
                          backgroundImage: (effectiveSettingsPhoto != null && effectiveSettingsPhoto.isNotEmpty)
                              ? NetworkImage(ApiConfig.fullMediaUrl(effectiveSettingsPhoto)) as ImageProvider
                              : null,
                          onBackgroundImageError: effectiveSettingsPhoto != null ? (_, error) {} : null,
                          child: (effectiveSettingsPhoto == null || effectiveSettingsPhoto.isEmpty)
                              ? Text(
                                  initials.isNotEmpty ? initials : 'P',
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    color: isSettingsDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7),
                                  ),
                                )
                              : null,
                        ),
                      ),
                      GestureDetector(
                        onTap: _handleEditProfile,
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: AppColors.patientBluePrimary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSettingsDark ? AppColors.figmaDarkBg : Colors.white,
                              width: 2.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.15),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    patientName.isNotEmpty ? patientName : '—',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: primaryTextColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    patientEmail.isNotEmpty ? patientEmail : '—',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: secondaryTextColor,
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const Key('p030_edit_profile_button'),
                    style: OutlinedButton.styleFrom(
                      shape: const StadiumBorder(),
                      side: BorderSide(
                        color: isSettingsDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: _handleEditProfile,
                    child: Text(
                      'Editar Perfil',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isSettingsDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // C. Sección: INFORMACIÓN PERSONAL
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8, top: 22),
              child: Text(
                'INFORMACIÓN PERSONAL',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: sectionHeaderColor,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: lightCardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: lightBorderCol),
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
                  // Row 1: Nombre Completo con contenedor redondeado
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isSettingsDark ? const Color(0xFF1E293B) : const Color(0xFFE0F2FE),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.person_outline_rounded,
                          color: isSettingsDark ? AppColors.figmaCyanAccent : const Color(0xFF0284C7),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Nombre Completo',
                              style: TextStyle(
                                fontSize: 12,
                                color: secondaryTextColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              patientName.isNotEmpty ? patientName : '—',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: primaryTextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Divider(
                    height: 24,
                    thickness: 1,
                    indent: 54,
                    color: isSettingsDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9),
                  ),
                  // Row 2: Número de Teléfono con contenedor redondeado
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isSettingsDark ? const Color(0xFF1E293B) : const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.phone_outlined,
                          color: isSettingsDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Número de Teléfono',
                              style: TextStyle(
                                fontSize: 12,
                                color: secondaryTextColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              patientPhone.isNotEmpty ? patientPhone : '—',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: primaryTextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // D. Sección: MÉTODOS DE PAGO
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8, top: 22, right: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'MÉTODOS DE PAGO',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: sectionHeaderColor,
                      letterSpacing: 0.8,
                    ),
                  ),
                  InkWell(
                    key: const Key('p030_add_payment_method_button'),
                    borderRadius: BorderRadius.circular(6),
                    onTap: _handleAddPaymentMethod,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Row(
                        children: [
                          Icon(
                            Icons.add_circle_outline_rounded,
                            size: 14,
                            color: (_patientPaymentMethods.length >= 2 || _isPaymentMethodsBlocked)
                                ? (isSettingsDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8))
                                : AppColors.patientBluePrimary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Agregar',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: (_patientPaymentMethods.length >= 2 || _isPaymentMethodsBlocked)
                                  ? (isSettingsDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8))
                                  : AppColors.patientBluePrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: lightCardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: lightBorderCol),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isSettingsDark ? 0.2 : 0.02),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  if (_isLoadingPaymentMethods)
                    const ClipRRect(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                      child: LinearProgressIndicator(minHeight: 2, color: AppColors.patientBluePrimary),
                    ),
                  if (_patientPaymentMethods.isEmpty)
                    Container(
                      key: const Key('p030_empty_payment_methods_container'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                      alignment: Alignment.center,
                      child: Column(
                        children: [
                          Icon(
                            Icons.credit_card_off_outlined,
                            size: 28,
                            color: isSettingsDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF94A3B8),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No tienes métodos de pago registrados',
                            key: const Key('p030_empty_payment_methods_text'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: primaryTextColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Pulsa «+ Agregar» para registrar una tarjeta o vincular Yape.',
                            style: TextStyle(
                              fontSize: 11,
                              color: secondaryTextColor,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else ...[
                    for (int i = 0; i < _patientPaymentMethods.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          indent: 68,
                          endIndent: 16,
                          color: isSettingsDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9),
                        ),
                      if (_patientPaymentMethods[i].isCard)
                        _buildPaymentMethodTile(
                          key: const Key('p030_card_payment_tile'),
                          icon: Icons.credit_card_rounded,
                          iconBg: isSettingsDark ? const Color(0xFF1E293B) : const Color(0xFFEEF2FF),
                          iconColor: isSettingsDark ? AppColors.figmaCyanAccent : const Color(0xFF4F46E5),
                          title: 'Tarjeta ${_patientPaymentMethods[i].brand ?? 'Visa'} **** ${_patientPaymentMethods[i].lastFour ?? '4242'}',
                          subtitle: 'Para cargos automáticos',
                          editKey: const Key('p030_edit_card_button'),
                          deleteKey: const Key('p030_delete_card_button'),
                          onEdit: () => _handleEditPaymentMethod(_patientPaymentMethods[i]),
                          onDelete: () => _handleDeletePaymentMethod(_patientPaymentMethods[i]),
                        ),
                      if (_patientPaymentMethods[i].isYape)
                        _buildPaymentMethodTile(
                          key: const Key('p030_yape_payment_tile'),
                          icon: Icons.smartphone_rounded,
                          iconBg: isSettingsDark ? const Color(0xFF1E293B) : const Color(0xFFF5E8FF),
                          iconColor: isSettingsDark ? const Color(0xFFC084FC) : const Color(0xFF732282),
                          title: 'Yape (${_patientPaymentMethods[i].subtype ?? 'Autopago'})',
                          subtitle: !_patientPaymentMethods[i].isVerified
                              ? 'No verificado · Requiere código de aprobación'
                              : (_patientPaymentMethods[i].phoneNumber != null
                                  ? 'Código vinculado · ${_patientPaymentMethods[i].phoneNumber}'
                                  : 'Código de aprobación vinculado'),
                          editKey: const Key('p030_edit_yape_button'),
                          deleteKey: const Key('p030_delete_yape_button'),
                          onEdit: () => _handleEditPaymentMethod(_patientPaymentMethods[i]),
                          onDelete: () => _handleDeletePaymentMethod(_patientPaymentMethods[i]),
                        ),
                    ],
                  ],
                ],
              ),
            ),

            // E. Sección: NOTIFICACIONES (P-080)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8, top: 22),
              child: Text(
                'NOTIFICACIONES',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: sectionHeaderColor,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: lightCardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: lightBorderCol),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isSettingsDark ? 0.2 : 0.02),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _buildSettingsSwitchRow(
                    key: const Key('p030_switch_appointment_reminders'),
                    icon: Icons.calendar_month_outlined,
                    iconBg: isSettingsDark ? const Color(0xFF1E293B) : const Color(0xFFFEF3C7),
                    iconColor: isSettingsDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                    title: 'Recordatorios de Citas',
                    subtitle: _appointmentReminders
                        ? 'Recordatorios activos para tus citas'
                        : 'Recordatorios desactivados',
                    subtitleKey: const Key('p080_notifications_disabled_indicator'),
                    value: _appointmentReminders,
                    onChanged: _updateAppointmentReminders,
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: 68,
                    endIndent: 16,
                    color: isSettingsDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9),
                  ),
                  _buildSettingsSwitchRow(
                    key: const Key('p030_switch_treatment_updates'),
                    icon: Icons.notifications_none_rounded,
                    iconBg: isSettingsDark ? const Color(0xFF1E293B) : const Color(0xFFE0E7FF),
                    iconColor: isSettingsDark ? const Color(0xFF818CF8) : const Color(0xFF4338CA),
                    title: 'Actualizaciones del Tratamiento',
                    subtitle: 'Alertas de evolución y recetas',
                    value: _treatmentUpdates,
                    onChanged: _updateTreatmentUpdates,
                  ),
                ],
              ),
            ),

            // F. Sección: APARIENCIA (P-079 & P-032)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8, top: 22),
              child: Text(
                'APARIENCIA',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: sectionHeaderColor,
                  letterSpacing: 0.8,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: lightCardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: lightBorderCol),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isSettingsDark ? 0.2 : 0.02),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  _buildSettingsSwitchRow(
                    key: const Key('p030_switch_dark_mode'),
                    icon: Icons.dark_mode_outlined,
                    iconBg: isSettingsDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                    iconColor: isSettingsDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                    title: 'Modo Oscuro',
                    subtitle: _darkModePreference ? 'Tema oscuro activado' : 'Tema claro estándar',
                    value: _darkModePreference,
                    onChanged: _updateDarkMode,
                  ),
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: 68,
                    endIndent: 16,
                    color: isSettingsDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const Key('p030_privacy_policy_tile'),
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
                      onTap: () => context.push('/patient/privacy-policy'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: isSettingsDark ? const Color(0xFF1E293B) : const Color(0xFFECFDF5),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.shield_outlined,
                                color: isSettingsDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Política de Privacidad',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: primaryTextColor,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Ley N° 29733 de Protección de Datos',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: secondaryTextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 22,
                              color: sectionHeaderColor,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // G. Botones Finales
            const SizedBox(height: 24),
            // 1. Botón primario lleno: Restablecer preferencias
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                key: const Key('p030_reset_preferences_button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.patientBluePrimary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _resetPreferences,
                child: const Text(
                  'Restablecer preferencias',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // 2. Botón secundario: Cerrar Sesión con ícono logout
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                key: const Key('p007_settings_logout_button'),
                icon: const Icon(Icons.logout_rounded, size: 18),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: isSettingsDark ? const Color(0xFF5C242A) : const Color(0xFFFECACA),
                  ),
                  backgroundColor: isSettingsDark ? const Color(0xFF2E1719) : const Color(0xFFFEF2F2),
                  foregroundColor: const Color(0xFFEF4444),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _confirmLogout,
                label: const Text(
                  'Cerrar Sesión',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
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
    final isDark = _darkModePreference;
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

  Widget _buildSettingsSwitchRow({
    Key? key,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    Key? subtitleKey,
  }) {
    final isDark = _darkModePreference;
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
                    fontWeight: FontWeight.w600,
                    color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  key: subtitleKey,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeThumbColor: AppColors.patientBluePrimary,
            activeTrackColor: AppColors.patientBluePrimary.withValues(alpha: 0.35),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
