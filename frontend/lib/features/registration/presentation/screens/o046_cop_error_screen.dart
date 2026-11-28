import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/registration/presentation/controllers/registration_controller.dart';

class O046CopErrorScreen extends ConsumerWidget {
  const O046CopErrorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = AppColors.isDark(context);
    final state = ref.watch(registrationControllerProvider);
    final copText = state.copNumber.trim().isNotEmpty ? state.copNumber.trim() : 'MED-000000';

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : AppColors.lightBg,
        elevation: 0,
        centerTitle: true,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? AppColors.figmaDarkCard : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
            ),
            child: IconButton(
              icon: Icon(Icons.arrow_back_ios_new, size: 16, color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary),
              onPressed: () => context.pop(),
            ),
          ),
        ),
        title: Text(
          'Validación profesional',
          style: TextStyle(
            color: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Overline Tag
                  Text(
                    'DENTISCAN · CLÍNICA',
                    style: TextStyle(
                      color: isDark ? AppColors.figmaDarkPrimary : AppColors.primaryBlue,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Error Banner Card
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF450A0A) : AppColors.errorRedLight,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? const Color(0xFF991B1B) : const Color(0xFFFECACA)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.figmaDarkCardElevated : Colors.white.withValues(alpha: 0.8),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Text(
                              '!',
                              style: TextStyle(
                                color: AppColors.errorRed,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'El número de colegiatura no es válido',
                                style: TextStyle(
                                  color: isDark ? const Color(0xFFFCA5A5) : AppColors.errorRedDark,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Verifica el COP antes de continuar con el registro.',
                                style: TextStyle(
                                  color: isDark ? const Color(0xFFF87171) : const Color(0xFF7F1D1D),
                                  fontSize: 12,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),

                  // DETALLE Label
                  Text(
                    'DETALLE',
                    style: TextStyle(
                      color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Detail Card
                  Container(
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.figmaDarkCard : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                    ),
                    child: Column(
                      children: [
                        _buildDetailRow(
                          label: 'COP ingresado',
                          value: copText,
                          valueColor: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                          isDark: isDark,
                          isBold: true,
                        ),
                        Divider(height: 1, color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                        _buildDetailRow(
                          label: 'Validación',
                          value: state.copError ?? 'Formato o registro no válido',
                          valueColor: isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary,
                          isDark: isDark,
                        ),
                        Divider(height: 1, color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder),
                        _buildDetailRow(
                          label: 'Estado',
                          value: 'No se creará la cuenta',
                          valueColor: AppColors.errorRed,
                          isDark: isDark,
                          isBold: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 40),

                  // "Corregir COP" Button matching Figma
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () => context.pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.errorRed,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      child: const Text(
                        'Corregir COP',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // "Volver al acceso" Button
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: () => context.go('/'),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder, width: 1.2),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                        backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
                      ),
                      child: Text(
                        'Volver al acceso',
                        style: TextStyle(
                          color: isDark ? const Color(0xFFF87171) : AppColors.errorRed,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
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

  Widget _buildDetailRow({
    required String label,
    required String value,
    Color valueColor = AppColors.lightTextPrimary,
    bool isDark = false,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary,
              fontSize: 13,
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: valueColor,
                fontSize: 13,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
