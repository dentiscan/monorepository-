import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../auth/presentation/controllers/auth_controller.dart';
import '../../dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import '../data/subscription_repository.dart';

/// Razón de vencimiento para O-082 (Figma Node 1984:84354)
enum MembershipExpiredReason {
  /// Caso A: Prueba gratuita finalizada sin suscripción pagada
  trialExpired,

  /// Caso B: Suscripción mensual pagada vencida sin renovación
  subscriptionExpired,

  /// Caso C: Suscripción cancelada y período pagado concluido
  subscriptionCancelled,
}

/// Pantalla O-082 · Membresía vencida (Figma Node: 1984:84354)
///
/// Muestra al odontólogo la notificación de vencimiento de su prueba gratuita
/// o suscripción pagada, detallando las funcionalidades permitidas en modo solo
/// lectura y las operaciones restringidas, con acceso directo a O-084 para renovar.
class O082MembershipExpiredScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? initialData;
  final MembershipExpiredReason? forcedReason;

  const O082MembershipExpiredScreen({
    super.key,
    this.initialData,
    this.forcedReason,
  });

  @override
  ConsumerState<O082MembershipExpiredScreen> createState() =>
      _O082MembershipExpiredScreenState();
}

class _O082MembershipExpiredScreenState
    extends ConsumerState<O082MembershipExpiredScreen> {
  final _repository = SubscriptionRepository();
  Map<String, dynamic>? _subscriptionData;
  bool _isLoading = true;
  MembershipExpiredReason _reason = MembershipExpiredReason.trialExpired;

  @override
  void initState() {
    super.initState();
    if (widget.initialData != null) {
      _subscriptionData = widget.initialData;
      _deriveReason(_subscriptionData!);
      _isLoading = false;
    } else {
      _fetchSubscriptionStatus();
    }
  }

  void _deriveReason(Map<String, dynamic> data) {
    if (widget.forcedReason != null) {
      _reason = widget.forcedReason!;
      return;
    }

    final isTrial = data['is_trial'] == true ||
        (data['plan'] is Map && data['plan']['code'] == 'TRIAL') ||
        data['status'] == 'TRIAL';
    final isCancelled = data['is_cancelled'] == true ||
        data['status'] == 'CANCELLED' ||
        data['status'] == 'CANCELLATION_PENDING';

    if (isTrial) {
      _reason = MembershipExpiredReason.trialExpired;
    } else if (isCancelled) {
      _reason = MembershipExpiredReason.subscriptionCancelled;
    } else {
      _reason = MembershipExpiredReason.subscriptionExpired;
    }
  }

  Future<void> _fetchSubscriptionStatus() async {
    try {
      final status = await _repository.getStatus();
      if (mounted) {
        setState(() {
          _subscriptionData = status;
          _deriveReason(status);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _subscriptionData = widget.initialData ?? {};
          _deriveReason(_subscriptionData!);
          _isLoading = false;
        });
      }
    }
  }

  String _getTitle() {
    switch (_reason) {
      case MembershipExpiredReason.trialExpired:
        return 'Tu período de prueba ha finalizado';
      case MembershipExpiredReason.subscriptionExpired:
        return 'Tu suscripción ha vencido';
      case MembershipExpiredReason.subscriptionCancelled:
        return 'Tu membresía ha finalizado';
    }
  }

  String _getSubtitle() {
    switch (_reason) {
      case MembershipExpiredReason.trialExpired:
        return 'Puedes seguir consultando tus expedientes clínicos, pero las funciones de IA, creación de citas, nuevos cobros y edición profesional estarán temporalmente deshabilitadas hasta que actives una membresía.';
      case MembershipExpiredReason.subscriptionExpired:
        return 'Tu suscripción mensual ha expirado y no se detectó una renovación válida. Puedes seguir consultando tus expedientes clínicos en modo solo lectura hasta que renueves tu membresía.';
      case MembershipExpiredReason.subscriptionCancelled:
        return 'Tu suscripción fue cancelada y el período pagado ha terminado. Puedes seguir consultando tu historial clínico en modo solo lectura.';
    }
  }

  void _onRenewMembership() {
    // HU0035 / Figma O-084: Navegar a Planes Mensuales existentes
    context.push('/settings/subscription/plans');
  }

  void _onConsultHistory() {
    // O-082: Marcar flag para evitar que el dashboard re-redirija a O-082
    O005ClinicDashboardScreen.fromExpiredScreen = true;
    // Consulta histórica en modo solo lectura en el Dashboard / Agenda sin bucle infinito
    context.go('/dashboard');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary =
        isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textSecondary =
        isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final borderColor =
        isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    // Colores de la tarjeta de advertencia amarilla/ámbar oficial
    final warningCardBg = isDark
        ? const Color(0xFF451A03).withValues(alpha: 0.5)
        : const Color(0xFFFFFBEB);
    final warningBorder =
        isDark ? const Color(0xFFD97706) : const Color(0xFFFCD34D);
    final warningIconBg =
        isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7);
    const warningAmber = Color(0xFFD97706);

    // Nombre real de la clínica del odontólogo autenticado
    final authState = ref.watch(authControllerProvider);
    final rawClinicName = _subscriptionData?['clinic_name']?.toString() ??
        authState.clinicName ??
        'Clínica Odontológica';
    final effectiveClinicName = rawClinicName.trim().isNotEmpty
        ? rawClinicName.trim()
        : 'Clínica Odontológica';

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_rounded,
            color: textPrimary,
          ),
          onPressed: _onConsultHistory,
          tooltip: 'Volver al Inicio (Modo lectura)',
        ),
        title: Column(
          children: [
            Text(
              effectiveClinicName,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              'Modo Sólo Lectura',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? const Color(0xFFF59E0B) : const Color(0xFFB45309),
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Tarjeta Amarilla de Advertencia con Icono Central de Exclamación (Figma O-082)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: warningCardBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: warningBorder, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        // Icono central de exclamación
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: warningIconBg,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: warningBorder,
                              width: 2,
                            ),
                          ),
                          child: const Icon(
                            Icons.priority_high_rounded,
                            size: 36,
                            color: warningAmber,
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Título del vencimiento
                        Text(
                          _getTitle(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Explicación del vencimiento
                        Text(
                          _getSubtitle(),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.normal,
                            color: textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // 2. Tarjeta Informativa de Funcionalidades Disponibles y Restringidas
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Sección Permitida
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF064E3B).withValues(alpha: 0.6)
                                    : const Color(0xFFDCFCE7),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF16A34A),
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Disponible en modo sólo lectura:',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _buildFeatureItem(
                          icon: Icons.check,
                          iconColor: const Color(0xFF16A34A),
                          text: 'Consultar pacientes y expedientes clínicos existentes',
                          textColor: textSecondary,
                        ),
                        _buildFeatureItem(
                          icon: Icons.check,
                          iconColor: const Color(0xFF16A34A),
                          text: 'Visualizar radiografías y análisis IA anteriores',
                          textColor: textSecondary,
                        ),
                        _buildFeatureItem(
                          icon: Icons.check,
                          iconColor: const Color(0xFF16A34A),
                          text: 'Consultar citas, presupuestos y modelo 3D histórico',
                          textColor: textSecondary,
                        ),
                        _buildFeatureItem(
                          icon: Icons.check,
                          iconColor: const Color(0xFF16A34A),
                          text: 'Revisar chat clínico y acceder a Ajustes de la cuenta',
                          textColor: textSecondary,
                        ),

                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Divider(color: borderColor, height: 1),
                        ),

                        // Sección Restringida
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF450A0A).withValues(alpha: 0.6)
                                    : const Color(0xFFFFEDD5),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.lock_outline_rounded,
                                color: Color(0xFFEA580C),
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Temporalmente restringido:',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: textPrimary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _buildFeatureItem(
                          icon: Icons.lock_rounded,
                          iconColor: const Color(0xFFEA580C),
                          text: 'Registrar nuevos pacientes en la clínica',
                          textColor: textSecondary,
                        ),
                        _buildFeatureItem(
                          icon: Icons.lock_rounded,
                          iconColor: const Color(0xFFEA580C),
                          text: 'Crear o reprogramar citas en la agenda',
                          textColor: textSecondary,
                        ),
                        _buildFeatureItem(
                          icon: Icons.lock_rounded,
                          iconColor: const Color(0xFFEA580C),
                          text: 'Subir radiografías para nuevos análisis con IA',
                          textColor: textSecondary,
                        ),
                        _buildFeatureItem(
                          icon: Icons.lock_rounded,
                          iconColor: const Color(0xFFEA580C),
                          text: 'Emitir órdenes clínicas, tratamientos y nuevos cobros',
                          textColor: textSecondary,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  // 3. Botón Naranja «Renovar membresía» (Figma O-082)
                  ElevatedButton(
                    onPressed: _onRenewMembership,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEA580C), // Naranja oficial
                      foregroundColor: Colors.white,
                      elevation: 2,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text(
                      'Renovar membresía',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // 4. Botón Secundario «Consultar historial»
                  OutlinedButton(
                    onPressed: _onConsultHistory,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: borderColor),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      'Consultar historial clínico',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),
                ],
              ),
            ),
    );
  }

  Widget _buildFeatureItem({
    required IconData icon,
    required Color iconColor,
    required String text,
    required Color textColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                color: textColor,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
