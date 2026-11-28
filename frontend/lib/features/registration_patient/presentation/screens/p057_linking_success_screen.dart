import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';

/// P-057: Confirmación de clínica y vinculación completada (Figma 1984:2763)
/// Soporta dos estados visuales inequívocos:
/// 1. isPreRegistration = true: Invitación validada antes del registro ("Clínica verificada").
///    Botones: "Crear Cuenta" (navega a P-084) y "Volver" (regresa a P-002/P-003).
/// 2. isPreRegistration = false: Vinculación completada con la cuenta ya creada/autenticada.
///    Botones: "Ir a mi inicio" (P-007) y "Iniciar primera evaluación bucal" (P-005).
class P057LinkingSuccessScreen extends StatelessWidget {
  final String clinicId;
  final String clinicName;
  final String clinicCity;
  final String invitationCode;
  final String codeType;
  final bool isPreRegistration;

  const P057LinkingSuccessScreen({
    super.key,
    this.clinicId = '',
    this.clinicName = 'Clínica Odontológica',
    this.clinicCity = 'Huánuco, Perú',
    this.invitationCode = '',
    this.codeType = 'SHARED',
    this.isPreRegistration = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.patientBgLight;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.patientBorder;

    final isIndividual = codeType == 'INDIVIDUAL';

    return PopScope(
      canPop: isPreRegistration,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !isPreRegistration) {
          context.go('/patient/dashboard');
        }
      },
      child: Scaffold(
        backgroundColor: scaffoldBg,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Green Checkmark Header
                    Center(
                      child: Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: AppColors.patientSuccess.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.patientSuccess.withValues(alpha: 0.35),
                            width: 2.5,
                          ),
                        ),
                        child: Icon(
                          isPreRegistration ? Icons.verified_rounded : Icons.check_circle_rounded,
                          color: AppColors.patientSuccess,
                          size: 54,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Title
                    Text(
                      isPreRegistration ? 'Clínica verificada' : '¡Vinculación completada!',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isPreRegistration
                          ? 'Hemos identificado tu clínica. Crea tu cuenta para completar la vinculación.'
                          : 'Tu cuenta está asociada a la clínica.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: textSecondary,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Clinic Card (Figma P-057 Node 1984:2763)
                    Container(
                      padding: const EdgeInsets.all(20.0),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderCol),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.04),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: AppColors.patientBluePrimary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.local_hospital_rounded,
                                  color: AppColors.patientBluePrimary,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      clinicName,
                                      style: TextStyle(
                                        color: textPrimary,
                                        fontSize: 17,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(Icons.location_on_outlined, size: 14, color: textSecondary),
                                        const SizedBox(width: 4),
                                        Text(
                                          clinicCity.isNotEmpty ? clinicCity : 'Huánuco, Perú',
                                          style: TextStyle(color: textSecondary, fontSize: 13),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Divider(color: borderCol),
                          const SizedBox(height: 12),

                          // Estado
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 6,
                            children: [
                              Text(
                                'Estado:',
                                style: TextStyle(color: textSecondary, fontSize: 13),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isPreRegistration
                                      ? AppColors.warningAmber.withValues(alpha: 0.12)
                                      : AppColors.patientSuccess.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isPreRegistration ? 'Pendiente de vinculación' : 'Vinculado exitosamente',
                                  style: TextStyle(
                                    color: isPreRegistration ? AppColors.warningAmber : AppColors.patientSuccess,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Acceso
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 4,
                            children: [
                              Text(
                                'Acceso:',
                                style: TextStyle(color: textSecondary, fontSize: 13),
                              ),
                              Text(
                                isPreRegistration
                                    ? 'Se habilitará al finalizar el registro'
                                    : 'Habilitado en tu cuenta',
                                style: TextStyle(
                                  color: isPreRegistration ? textSecondary : AppColors.patientSuccess,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Tipo de enlace
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 6,
                            children: [
                              Text(
                                'Tipo de enlace:',
                                style: TextStyle(color: textSecondary, fontSize: 13),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isIndividual
                                      ? AppColors.patientBluePrimary.withValues(alpha: 0.12)
                                      : AppColors.patientSuccess.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isIndividual ? 'Invitación individual' : 'Código de clínica',
                                  style: TextStyle(
                                    color: isIndividual
                                        ? AppColors.patientBluePrimary
                                        : AppColors.patientSuccess,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (invitationCode.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              runSpacing: 4,
                              children: [
                                Text(
                                  isPreRegistration ? 'Código validado:' : 'Código utilizado:',
                                  style: TextStyle(color: textSecondary, fontSize: 13),
                                ),
                                Text(
                                  invitationCode,
                                  style: TextStyle(
                                    color: textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),

                    if (isPreRegistration) ...[
                      // Botón Principal: "Crear Cuenta" -> Abre P-084 conservando contexto
                      ElevatedButton(
                        key: const Key('p057_create_account_button'),
                        onPressed: () {
                          context.push(
                            '/patient/register',
                            extra: {
                              'invitationCode': invitationCode,
                              'clinicId': clinicId,
                              'clinicName': clinicName,
                              'codeType': codeType,
                            },
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.patientSuccess,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          'Crear Cuenta',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Botón Secundario: "Volver" -> Regresa a P-002 o P-003
                      OutlinedButton(
                        key: const Key('p057_back_button'),
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/patient/clinic-code');
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: borderCol),
                          foregroundColor: textPrimary,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Volver',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ] else ...[
                      // Primary Button: "Ir a mi inicio" -> P-007
                      ElevatedButton(
                        key: const Key('p057_home_button'),
                        onPressed: () {
                          context.go('/patient/dashboard');
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.patientBluePrimary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          'Ir a mi inicio',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Secondary Action: "Iniciar evaluación bucal" -> P-042 / P-005
                      OutlinedButton(
                        key: const Key('p057_start_evaluation_button'),
                        onPressed: () {
                          context.push('/patient/camera-permission', extra: {'mode': 'intraoral', 'origin': 'registration'});
                        },
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.patientBluePrimary),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Iniciar primera evaluación bucal',
                          style: TextStyle(
                            color: AppColors.patientBluePrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
