import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';

/// Pantalla Oficial P-038: Acceso Restringido / Bloqueo Temporal (Figma Node 1984:2722)
/// Aparece ante bloqueo de seguridad por 3 intentos fallidos consecutivos (HTTP 423).
class P038PatientAccountLockedScreen extends StatelessWidget {
  final String? email;
  final int lockDurationMinutes;

  const P038PatientAccountLockedScreen({
    super.key,
    this.email,
    this.lockDurationMinutes = 15,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.patientBgLight;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.patientBorder;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Ícono de Candado de Seguridad
                  Center(
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.patientError.withValues(alpha: 0.15)
                            : AppColors.patientErrorBg,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.patientError.withValues(alpha: 0.4),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.shield_outlined,
                        color: AppColors.patientError,
                        size: 42,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  Text(
                    'Acceso Restringido',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    'Por motivos de seguridad, tu cuenta ha sido bloqueada temporalmente por 15 minutos debido a múltiples intentos de acceso fallidos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E2D42) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderCol),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.timer_outlined, color: AppColors.patientWarning, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Puedes esperar que transcurra el tiempo o restablecer tu acceso mediante tu correo electrónico.',
                            style: TextStyle(color: textSecondary, fontSize: 12, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Botón Recuperar Acceso
                  ElevatedButton(
                    key: const Key('p038_recover_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      context.push('/patient/recover-password', extra: {'email': email});
                    },
                    child: const Text(
                      'Recuperar Acceso mediante OTP',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Botón Volver al Login
                  OutlinedButton(
                    key: const Key('p038_back_button'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: borderCol),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      context.go('/');
                    },
                    child: const Text(
                      'Volver a la Pantalla de Acceso',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
