import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';

/// Pantalla Oficial P-042: Permisos de Cámara (Figma Node 1984:3858)
/// Informa pedagógica y contextualmente la necesidad de acceder a la cámara
/// distinguiendo entre escaneo de QR y captura de fotografía intraoral.
class P042CameraPermissionScreen extends StatelessWidget {
  final String purpose; // 'QR' o 'INTRAORAL'
  final String origin;

  const P042CameraPermissionScreen({
    super.key,
    this.purpose = 'QR',
    this.origin = 'scans',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.patientBgLight;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.patientBorder;

    final isQr = purpose.toUpperCase() == 'QR';
    final title = isQr ? 'Escanear Código de Clínica' : 'Evaluación Dental Intraoral';
    final explanation = isQr
        ? 'DentiScan requiere acceso a tu cámara para escanear el código QR proporcionado por tu consultorio dental y vincular tu expediente de forma instantánea.'
        : 'Para registrar tus fotografías dentales y enviarlas a tu odontólogo para teleorientación, necesitamos permiso para usar la cámara.';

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
                  // Ícono de Cámara
                  Center(
                    child: Container(
                      width: 90,
                      height: 90,
                      decoration: BoxDecoration(
                        color: isDark
                            ? AppColors.patientBluePrimary.withValues(alpha: 0.15)
                            : AppColors.patientBluePrimary.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppColors.patientBluePrimary.withValues(alpha: 0.3),
                          width: 2,
                        ),
                      ),
                      child: Icon(
                        isQr ? Icons.qr_code_scanner_rounded : Icons.camera_alt_outlined,
                        color: AppColors.patientBluePrimary,
                        size: 44,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),

                  Text(
                    explanation,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 14,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Caja informativa de privacidad
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E2D42) : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderCol),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.privacy_tip_outlined, color: AppColors.patientSuccess, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Tus imágenes se transmiten cifradas y se archivan con estricta confidencialidad médica conforme a la Ley N° 29733.',
                            style: TextStyle(color: textSecondary, fontSize: 12, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Botón Permitir Acceso
                  ElevatedButton(
                    key: const Key('p042_allow_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      if (isQr) {
                        context.pushReplacement('/patient/scan-qr');
                      } else {
                        context.pushReplacement(
                          '/patient/evaluation/capture-frontal',
                          extra: {'origin': origin},
                        );
                      }
                    },
                    child: Text(
                      isQr ? 'Habilitar Cámara y Escanear' : 'Habilitar Cámara y Capturar',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Botón Ahora no
                  OutlinedButton(
                    key: const Key('p042_cancel_button'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textPrimary,
                      side: BorderSide(color: borderCol),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        if (origin == 'scans') {
                          context.go('/patient/dashboard?tab=1');
                        } else {
                          context.go('/patient/clinic-code');
                        }
                      }
                    },
                    child: const Text(
                      'Ahora no, ingresar código manual',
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

