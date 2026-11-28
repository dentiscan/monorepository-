import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/utils/invitation_card_generator.dart';

/// Pantalla Oficial de Nueva Invitación (O-153 · Figma Node ID: 1984:53157)
/// Muestra los detalles del código individual recién emitido con estado "Disponible · Uso único",
/// vigencia de 48 horas y accesos directos para ver el QR (O-090), compartir, ver historial (O-092) o volver.
class O153NewInvitationScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? invitation;

  const O153NewInvitationScreen({
    super.key,
    this.invitation,
  });

  @override
  ConsumerState<O153NewInvitationScreen> createState() => _O153NewInvitationScreenState();
}

class _O153NewInvitationScreenState extends ConsumerState<O153NewInvitationScreen> {
  bool _isSharing = false;

  Map<String, dynamic>? _getEffectiveInvitation() {
    if (widget.invitation != null) return widget.invitation;
    return ref.read(patientsControllerProvider).latestIndividualInvitation;
  }

  Future<void> _shareInvitation(Map<String, dynamic> inv) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final code = inv['code']?.toString() ?? 'INV-PENDING';
      final qrPayload = inv['qr_payload']?.toString().isNotEmpty == true
          ? inv['qr_payload'].toString()
          : 'dentiscan://invite/$code';
      final clinicName = inv['clinic_name']?.toString() ?? 'Clínica Dental DentiScan';
      final patientName = inv['patient_name']?.toString();

      final bytes = await InvitationCardGenerator.generateCardBytes(
        clinicName: clinicName,
        code: code,
        qrPayload: qrPayload,
        patientName: patientName,
      );
      final filePath = await InvitationCardGenerator.saveCardToTempFile(bytes, code);

      if (!mounted) return;
      await InvitationCardGenerator.shareInvitationCard(
        context: context,
        filePath: filePath,
        code: code,
        clinicName: clinicName,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al preparar la tarjeta: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inv = _getEffectiveInvitation();
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;

    final code = inv?['code']?.toString() ?? 'INV-PENDING';
    final clinicName = inv?['clinic_name']?.toString() ?? 'DentiScan Clínica Odontológica';
    final patientName = inv?['patient_name']?.toString();

    // Formateo de fecha de expiración si existe
    String expFormatted = '48 horas a partir de su emisión';
    final expStr = inv?['expires_at']?.toString();
    if (expStr != null && expStr.isNotEmpty) {
      try {
        final expDate = DateTime.parse(expStr).toLocal();
        expFormatted =
            '${expDate.day.toString().padLeft(2, '0')}/${expDate.month.toString().padLeft(2, '0')}/${expDate.year} '
            '${expDate.hour.toString().padLeft(2, '0')}:${expDate.minute.toString().padLeft(2, '0')}';
      } catch (_) {}
    }

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        title: Text(
          'Nueva Invitación',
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
              context.go('/patients');
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => context.push('/patients/history'),
            child: const Text(
              'Historial',
              style: TextStyle(
                color: AppColors.primaryBlue,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Badge Éxito Emisión
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F2E22) : AppColors.successGreenLight,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, color: AppColors.tealSuccess, size: 16),
                    SizedBox(width: 6),
                    Text(
                      'Código Generado Exitosamente',
                      style: TextStyle(
                        color: AppColors.tealSuccess,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Cabecera de la clínica
              Text(
                clinicName,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Invitación individual de vinculación',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: textSecondary,
                ),
              ),
              if (patientName != null && patientName.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Paciente asignado: $patientName',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 24),

              // Tarjeta principal del Código destacado
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: surfaceBorder, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Text(
                      'CÓDIGO DE VINCULACIÓN',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                        color: textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            code,
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2.5,
                              color: AppColors.primaryBlue,
                              fontFamily: 'monospace',
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.copy, color: AppColors.primaryBlue),
                            tooltip: 'Copiar código',
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: code));
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Código "$code" copiado.'),
                                  behavior: SnackBarBehavior.floating,
                                  backgroundColor: AppColors.tealSuccess,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Badges de Atributos
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0F2E22) : AppColors.successGreenLight,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.lock_outline, size: 13, color: AppColors.tealSuccess),
                              SizedBox(width: 4),
                              Text(
                                'Disponible · Uso único',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.tealSuccess,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Vigencia
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.warningAmberLight,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.timer_outlined, size: 14, color: AppColors.warningAmberDark),
                          const SizedBox(width: 6),
                          Text(
                            'Vence: $expFormatted',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.warningAmberDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Botón "Ver Código QR" -> Regresa a O-090 con este código seleccionado
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  key: const Key('view_qr_code_button'),
                  onPressed: () {
                    if (inv != null) {
                      ref.read(patientsControllerProvider.notifier).setLatestIndividualInvitation(inv);
                    }
                    context.push('/patients/invite', extra: {'invitation': inv});
                  },
                  icon: const Icon(Icons.qr_code_2, size: 20, color: Colors.white),
                  label: const Text(
                    'Ver Código QR',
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

              // Botón "Compartir Tarjeta"
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  key: const Key('share_new_invitation_button'),
                  onPressed: _isSharing || inv == null ? null : () => _shareInvitation(inv),
                  icon: _isSharing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.share_rounded, size: 18, color: AppColors.primaryBlue),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.primaryBlue),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  label: const Text(
                    'Compartir Tarjeta con QR',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Botón "Ver Historial de Códigos" -> Navega a O-092
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  key: const Key('view_history_codes_button'),
                  onPressed: () => context.push('/patients/history'),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: textPrimary,
                    side: BorderSide(color: surfaceBorder),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  label: const Text(
                    'Ver Historial de Códigos',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // Botón "Volver a Pacientes" -> Navega a O-016
              SizedBox(
                width: double.infinity,
                height: 44,
                child: TextButton.icon(
                  key: const Key('back_to_patients_button'),
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/patients');
                    }
                  },
                  icon: const Icon(Icons.arrow_back, size: 16),
                  label: const Text(
                    'Volver a Pacientes',
                    style: TextStyle(fontWeight: FontWeight.bold),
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

