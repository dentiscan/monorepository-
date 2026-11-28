import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';

class O126TrialPeriodScreen extends ConsumerWidget {
  const O126TrialPeriodScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = AppColors.isDark(context);
    final regState = ref.watch(registrationControllerProvider);
    final months = regState.trialMonths > 0 ? regState.trialMonths : 6;

    Future<void> handleGoToDashboard() async {
      // Automatic login using the credentials just registered
      if (regState.email.isNotEmpty && regState.password.isNotEmpty) {
        await ref
            .read(authControllerProvider.notifier)
            .login(regState.email, regState.password);
      }
      if (context.mounted) {
        context.go('/dashboard');
      }
    }

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
        elevation: 0,
        leadingWidth: 105,
        leading: TextButton.icon(
          onPressed: () => context.go('/'),
          icon: Icon(Icons.arrow_back_ios_new, size: 14, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
          label: Text(
            'Volver',
            style: TextStyle(
              color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20.0),
            child: Center(
              child: Text(
                'DentiScan',
                style: TextStyle(
                  color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 24.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 10),

                  // Title & Subtitle
                  Text(
                    'Periodo de prueba',
                    style: TextStyle(
                      color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Mes 1 de $months',
                    style: TextStyle(
                      color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Section 1: Prueba gratuita restante
                  Text(
                    'Prueba gratuita restante',
                    style: TextStyle(
                      color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.figmaDarkCard : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                    ),
                    child: Text(
                      '$months meses',
                      style: TextStyle(
                        color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Section 2: Herramientas
                  Text(
                    'Herramientas',
                    style: TextStyle(
                      color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.figmaDarkCard : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                    ),
                    child: Text(
                      'IA, agenda y otros campos habilitados',
                      style: TextStyle(
                        color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 48),

                  // "Ir a Inicio" Button matching Figma
                  SizedBox(
                    height: 54,
                    child: ElevatedButton(
                      onPressed: handleGoToDashboard,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(27),
                        ),
                      ),
                      child: const Text(
                        'Ir a Inicio',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
