import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';

/// Pantalla Oficial P-035: Registro: Correo Duplicado (Figma Node 1984:2637)
/// Aparece cuando el backend devuelve 409 Conflict al registrar un email existente.
class P035EmailDuplicateScreen extends StatelessWidget {
  final String email;
  final String? pendingInvitationCode;
  final String? pendingClinicName;

  const P035EmailDuplicateScreen({
    super.key,
    required this.email,
    this.pendingInvitationCode,
    this.pendingClinicName,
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
                  // Ícono de Error Figma P-035
                  Center(
                    child: Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.patientError.withValues(alpha: 0.15)
                            : AppColors.patientErrorBg,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.patientError.withValues(alpha: 0.3),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.mail_lock_outlined,
                        color: AppColors.patientError,
                        size: 40,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Título Oficial
                  Text(
                    'Correo ya registrado',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Detalle con el correo afectado
                  Text(
                    'La dirección de correo electrónico:',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: textSecondary, fontSize: 14),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E2D42) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: borderCol),
                    ),
                    child: Text(
                      email.isNotEmpty ? email : 'correo@ejemplo.com',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.patientBluePrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'ya se encuentra asociada a una cuenta en DentiScan. No es necesario crear una nueva.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: textSecondary, fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 32),

                  // Botón 1: Iniciar Sesión (P-001)
                  ElevatedButton(
                    key: const Key('p035_login_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      context.go('/', extra: {
                        'prefilled_email': email,
                        'pending_invitation_code': pendingInvitationCode,
                        'clinic_name': pendingClinicName,
                      });
                    },
                    child: const Text(
                      'Iniciar Sesión con esta Cuenta',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Botón 2: Recuperar Cuenta (P-008)
                  OutlinedButton(
                    key: const Key('p035_recover_button'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: borderCol),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      context.push('/patient/recover-password', extra: {'email': email});
                    },
                    child: const Text(
                      '¿Olvidaste tu contraseña? Recuperar Cuenta',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Enlace 3: Intentar con otro correo
                  TextButton(
                    key: const Key('p035_retry_button'),
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/patient/register');
                      }
                    },
                    child: Text(
                      'Intentar con otro correo electrónico',
                      style: TextStyle(
                        color: textSecondary,
                        fontSize: 13,
                        decoration: TextDecoration.underline,
                      ),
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
