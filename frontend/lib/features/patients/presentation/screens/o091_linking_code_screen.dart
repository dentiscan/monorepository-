import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/widgets/qr_code_widget.dart';

/// Pantalla Oficial de Código de Vinculación (O-091 · Figma Node ID: 1984:53086)
/// Soporta dos estados:
/// 1. Código Individual Utilizado: Muestra la advertencia de que el QR ya fue canjeado,
///    el estado "Ya vinculado", y opciones de generar otro QR (O-153) o ver auditoría (O-092).
/// 2. Código Permanente de Clínica: Muestra el QR de consultorio, código y contador de usos (B8).
class O091LinkingCodeScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? invitation;

  const O091LinkingCodeScreen({
    super.key,
    this.invitation,
  });

  @override
  ConsumerState<O091LinkingCodeScreen> createState() => _O091LinkingCodeScreenState();
}

class _O091LinkingCodeScreenState extends ConsumerState<O091LinkingCodeScreen> {
  bool _isGeneratingNew = false;

  @override
  void initState() {
    super.initState();
    if (widget.invitation == null) {
      Future.microtask(() {
        ref.read(patientsControllerProvider.notifier).loadSharedInvitation();
      });
    }
  }

  bool get _isUsedIndividualCode {
    if (widget.invitation == null) return false;
    final status = widget.invitation!['status']?.toString().toUpperCase();
    final type = widget.invitation!['type']?.toString().toUpperCase();
    return status == 'USED' || (type == 'INDIVIDUAL' && status != 'ACTIVE');
  }

  Future<void> _handleGenerateNewCode() async {
    if (_isGeneratingNew) return;
    setState(() => _isGeneratingNew = true);
    try {
      final success = await ref
          .read(patientsControllerProvider.notifier)
          .createIndividualInvitation(null);
      if (success && mounted) {
        final newInv = ref.read(patientsControllerProvider).latestIndividualInvitation;
        context.push('/patients/new-invite', extra: {'invitation': newInv});
      }
    } finally {
      if (mounted) setState(() => _isGeneratingNew = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;

    if (_isUsedIndividualCode) {
      return _buildUsedCodeView(
        context,
        isDark,
        scaffoldBg,
        cardBg,
        surfaceBorder,
        textPrimary,
        textSecondary,
      );
    }

    return _buildPermanentClinicCodeView(
      context,
      isDark,
      scaffoldBg,
      cardBg,
      surfaceBorder,
      textPrimary,
      textSecondary,
    );
  }

  /// Vista O-091 cuando el código QR / individual ya fue utilizado por un paciente
  Widget _buildUsedCodeView(
    BuildContext context,
    bool isDark,
    Color scaffoldBg,
    Color cardBg,
    Color surfaceBorder,
    Color textPrimary,
    Color textSecondary,
  ) {
    final inv = widget.invitation!;
    final code = inv['code']?.toString() ?? 'INV-UTILIZADO';
    final patientName = inv['patient_name']?.toString();

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        title: Text(
          'Código de Vinculación',
          style: TextStyle(
            color: textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: cardBg,
        elevation: 0,
        iconTheme: IconThemeData(color: textPrimary),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patients/history');
            }
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded, color: AppColors.primaryBlue),
            tooltip: 'Ver auditoría',
            onPressed: () => context.push('/patients/history'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Banner de Advertencia Figma: "Este QR ya fue utilizado"
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF332009) : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark ? const Color(0xFF78350F) : const Color(0xFFF59E0B),
                    width: 1.5,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF451A03) : const Color(0xFFFDE68A),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.warning_amber_rounded,
                        color: Color(0xFFD97706),
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Este QR ya fue utilizado',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFB45309),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Por motivos de seguridad médica y confidencialidad clínica, cada código o QR individual solo puede ser canjeado una sola vez por un único paciente.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? const Color(0xFFFCD34D) : const Color(0xFF78350F),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Caja con el código utilizado
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: surfaceBorder),
                ),
                child: Column(
                  children: [
                    Text(
                      'CÓDIGO INDIVIDUAL CANJEADO',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                        color: textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      code,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.0,
                        color: textSecondary,
                        decoration: TextDecoration.lineThrough,
                        fontFamily: 'monospace',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E2D42) : AppColors.primaryBlueLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_circle, size: 14, color: AppColors.primaryBlue),
                          SizedBox(width: 6),
                          Text(
                            'Ya vinculado con paciente',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (patientName != null && patientName.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Paciente: $patientName',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Botón Generar otro QR (Figma O-091) -> abre O-153
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  key: const Key('generate_new_qr_button'),
                  onPressed: _isGeneratingNew ? null : _handleGenerateNewCode,
                  icon: _isGeneratingNew
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.add_circle_outline, size: 20, color: Colors.white),
                  label: const Text(
                    'Generar otro QR',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Botón Ver auditoría (Figma O-091) -> abre O-092
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  key: const Key('view_audit_history_button'),
                  onPressed: () => context.push('/patients/history'),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textPrimary,
                    side: BorderSide(color: surfaceBorder),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  label: const Text(
                    'Ver Auditoría de Códigos',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Volver al Directorio
              TextButton(
                onPressed: () => context.go('/patients'),
                child: Text(
                  'Volver al Directorio de Pacientes',
                  style: TextStyle(
                    color: textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Vista de Código Permanente de Clínica (preservando B8)
  Widget _buildPermanentClinicCodeView(
    BuildContext context,
    bool isDark,
    Color scaffoldBg,
    Color cardBg,
    Color surfaceBorder,
    Color textPrimary,
    Color textSecondary,
  ) {
    final state = ref.watch(patientsControllerProvider);
    final shared = state.sharedInvitation;

    final code = shared?['code']?.toString() ?? 'CARGANDO...';
    final qrPayload = shared?['qr_payload']?.toString() ?? 'dentiscan://clinic/invite/$code';
    final usedCount = (shared?['used_count'] as num?)?.toInt() ?? 0;
    final maxUses = (shared?['max_uses'] as num?)?.toInt() ?? 20;
    final isUnlimited = shared?['is_unlimited'] == true;
    final clinicName = shared?['clinic_name']?.toString() ?? 'Tu Clínica';

    final infoBg = isDark ? const Color(0xFF1E2D42) : AppColors.primaryBlueLight;
    final infoBorder = isDark ? const Color(0xFF26374D) : AppColors.primaryBlueBorder;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        title: Text(
          'Código de Vinculación',
          style: TextStyle(
            color: textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: cardBg,
        elevation: 0,
        iconTheme: IconThemeData(color: textPrimary),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                clinicName,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Muestra este código o QR en tu consultorio para que tus pacientes se vinculen a tu clínica desde su app.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),

              Center(
                child: QrCodeWidget(
                  data: qrPayload,
                  size: 240,
                ),
              ),
              const SizedBox(height: 24),

              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: surfaceBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      code,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.0,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      icon: const Icon(Icons.copy, color: AppColors.primaryBlue),
                      tooltip: 'Copiar código',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: code));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Código "$code" copiado al portapapeles.'),
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: AppColors.tealSuccess,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: infoBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: infoBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Vinculaciones del Código:',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                        Text(
                          isUnlimited ? 'Ilimitado' : '$usedCount / $maxUses Usados',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: isUnlimited
                            ? 1.0
                            : (maxUses > 0 ? (usedCount / maxUses).clamp(0.0, 1.0) : 0),
                        minHeight: 8,
                        backgroundColor: surfaceBorder,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          !isUnlimited && usedCount >= maxUses
                              ? AppColors.warningAmber
                              : AppColors.primaryBlue,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isUnlimited
                          ? 'Suscripción activa: Vinculaciones ilimitadas habilitadas.'
                          : (usedCount >= maxUses
                              ? 'Has alcanzado el límite de 20 vinculaciones de este código.'
                              : 'Código compartido permanente sin vencimiento temporal.'),
                      style: TextStyle(
                        fontSize: 12,
                        color: !isUnlimited && usedCount >= maxUses
                            ? AppColors.warningAmberDark
                            : textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/patients');
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.lightBorder),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Volver al Directorio',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.lightTextPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
