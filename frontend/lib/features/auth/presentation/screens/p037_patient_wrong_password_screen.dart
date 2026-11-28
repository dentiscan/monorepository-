import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';

/// Pantalla Oficial P-037: Acceso de paciente: contraseña incorrecta (Figma Node 1984:2697)
/// Aparece ante credenciales inválidas (HTTP 401) en el acceso del paciente.
class P037PatientWrongPasswordScreen extends StatelessWidget {
  final String? email;
  final int attemptsLeft;

  const P037PatientWrongPasswordScreen({
    super.key,
    this.email,
    this.attemptsLeft = 3,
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
                  // Ícono de Error de Credenciales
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
                        Icons.key_off_outlined,
                        color: AppColors.patientError,
                        size: 38,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  Text(
                    'No se pudo iniciar sesión',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    'La contraseña ingresada no coincide con el correo electrónico registrado.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                  if (email != null && email!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      email!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.patientBluePrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.patientWarning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.patientWarning.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.info_outline, color: AppColors.patientWarning, size: 16),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Te quedan $attemptsLeft intentos antes del bloqueo temporal.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.patientWarning,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Botón Intentar Nuevamente
                  ElevatedButton(
                    key: const Key('p037_retry_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/', extra: {'prefilled_email': email});
                      }
                    },
                    child: const Text(
                      'Intentar Nuevamente',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Botón Recuperar mi Contraseña
                  OutlinedButton(
                    key: const Key('p037_recover_button'),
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
