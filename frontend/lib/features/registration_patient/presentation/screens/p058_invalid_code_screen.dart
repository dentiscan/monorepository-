import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';

/// Pantalla Oficial P-058: Vincular clínica: código inválido (Figma Node 1984:2791)
/// Aparece cuando un código de invitación no existe, expiró (48h), superó el límite de usos,
/// o no pudo validarse debido a errores de red o servidor.
class P058InvalidCodeScreen extends StatelessWidget {
  final String code;
  final String? title;
  final String? reason;

  const P058InvalidCodeScreen({
    super.key,
    required this.code,
    this.title,
    this.reason,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.patientBgLight;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.patientBorder;

    // Sanitización estricta: nunca mostrar JSON crudo, llaves o cadenas rotas
    String displayCode = code.trim();
    if (displayCode.isEmpty ||
        displayCode.contains('{') ||
        displayCode.contains('}') ||
        displayCode.length > 40) {
      displayCode = 'CÓDIGO NO RECONOCIDO';
    }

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
                  // Ícono de Error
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
                        Icons.qr_code_2_rounded,
                        color: AppColors.patientError,
                        size: 42,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Título dinámico
                  Text(
                    title ?? 'El código no es válido',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    'El código ingresado o escaneado no pudo ser verificado:',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: textSecondary, fontSize: 14),
                  ),
                  const SizedBox(height: 10),

                  // Caja con el código sanitizado (sin JSON crudo)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E2D42) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderCol),
                    ),
                    child: Text(
                      displayCode,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        color: AppColors.patientError,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  Text(
                    reason ??
                        'Este código de vinculación no existe, ya fue utilizado o ha superado su vigencia de 48 horas. Consulta con tu consultorio dental para obtener un nuevo código.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Botón 1: Escanear otro código QR (P-003)
                  ElevatedButton.icon(
                    key: const Key('p058_scan_qr_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      context.pushReplacement('/patient/scan-qr');
                    },
                    icon: const Icon(Icons.qr_code_scanner, size: 20),
                    label: const Text(
                      'Escanear otro código QR',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Botón 2: Ingresar código manual (P-002)
                  OutlinedButton.icon(
                    key: const Key('p058_manual_code_button'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: borderCol),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      context.pushReplacement('/patient/clinic-code');
                    },
                    icon: const Icon(Icons.keyboard_outlined, size: 20),
                    label: const Text(
                      'Ingresar código manual',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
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
