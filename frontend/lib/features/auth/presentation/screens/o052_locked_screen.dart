import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';

class O052LockedScreen extends ConsumerWidget {
  const O052LockedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      backgroundColor: AppColors.darkBg,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Warning Shield Badge
                Center(
                  child: Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      color: AppColors.errorRedLight,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.errorRed, width: 2),
                    ),
                    child: const Icon(Icons.shield_outlined, color: AppColors.errorRed, size: 50),
                  ),
                ),
                const SizedBox(height: 28),

                // Title
                const Center(
                  child: Text(
                    'Acceso Bloqueado',
                    style: TextStyle(
                      color: AppColors.darkTextPrimary,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Center(
                  child: Text(
                    'O-052 · Bloqueo de Seguridad Temporal',
                    style: TextStyle(
                      color: AppColors.errorRed,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.darkInput,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.errorRed.withValues(alpha: 0.3)),
                  ),
                  child: const Column(
                    children: [
                      Text(
                        'Has superado el límite de 5 intentos fallidos consecutivos de ingreso del código OTP.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.darkTextPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                        ),
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Por protocolos de seguridad clínica y protección de datos odontológicos (Ley N° 29733), la recuperación permanecerá bloqueada durante 15 minutos.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.darkTextSecondary,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 40),

                // Action Button
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: () {
                      ref.read(authControllerProvider.notifier).clearRecoveryState();
                      context.go('/');
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.darkInput,
                      foregroundColor: AppColors.darkTextPrimary,
                      side: const BorderSide(color: AppColors.darkBorder),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                    child: const Text(
                      'Volver al Inicio de Sesión',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
