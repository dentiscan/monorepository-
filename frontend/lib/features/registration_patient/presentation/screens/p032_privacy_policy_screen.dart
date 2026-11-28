import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/constants/app_colors.dart';

/// Pantalla Oficial P-032: Política de Privacidad y Consentimiento Informado (Figma Node 1984:762)
/// Regulada conforme a la Ley N° 29733 de Protección de Datos Personales del Perú
/// y estándares de confidencialidad en teledentistería.
class P032PrivacyPolicyScreen extends StatelessWidget {
  const P032PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.patientBgLight;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.patientBorder;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          try {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patient/dashboard');
            }
          } catch (_) {}
        }
      },
      child: Scaffold(
        backgroundColor: scaffoldBg,
        appBar: AppBar(
          backgroundColor: cardBg,
          elevation: 0.5,
          leading: IconButton(
            key: const Key('p032_back_button'),
            icon: Icon(Icons.arrow_back_ios_new_rounded, color: textPrimary, size: 18),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/patient/dashboard');
              }
            },
          ),
        title: Text(
          'Política de Privacidad',
          style: TextStyle(
            color: textPrimary,
            fontSize: 17,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Badge de Regulación Oficial
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF132235) : AppColors.patientSuccessBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark ? AppColors.tealSuccess.withValues(alpha: 0.4) : const Color(0xFFA7F3D0),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.shield_outlined, color: AppColors.patientSuccess, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Cumplimiento con la Ley N° 29733 de Protección de Datos Personales del Perú.',
                        style: TextStyle(
                          color: isDark ? Colors.tealAccent : const Color(0xFF065F46),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Contenedor del documento legal
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '1. Identificación del Responsable y Finalidad',
                      style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'DentiScan recopila sus datos personales (nombres, correo, teléfono) y datos sensibles de salud bucodental exclusivamente para proveer teleorientación odontológica, registro en la clínica tratante y archivo de su historial de atención.',
                      style: TextStyle(color: textSecondary, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      '2. Consentimiento Informado',
                      style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Al aceptar estos términos en el formulario de registro, usted autoriza de forma libre, previa, expresa e inequívoca el tratamiento de sus datos clínicos conforme a ley. El uso de la cámara se destina únicamente al escaneo de códigos QR y fotografías de seguimiento.',
                      style: TextStyle(color: textSecondary, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      '3. Confidencialidad y Seguridad',
                      style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Las imágenes radiográficas y registros odontológicos son cifrados en tránsito y reposo. Los metadatos de identidad son anonimizados en archivos radiográficos para proteger la privacidad del paciente frente a terceros.',
                      style: TextStyle(color: textSecondary, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      '4. Derechos ARCO',
                      style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Usted puede ejercer sus derechos de Acceso, Rectificación, Cancelación y Oposición en cualquier momento comunicándose con su clínica vinculada o a través de la sección de Ajustes de la aplicación.',
                      style: TextStyle(color: textSecondary, fontSize: 13, height: 1.45),
                    ),
                    const SizedBox(height: 16),

                    Text(
                      '5. Vinculación y Consultorio Dental',
                      style: TextStyle(color: textPrimary, fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Si usted utiliza un código permanente o individual de clínica, su expediente quedará exclusivamente accesible para el odontólogo profesional colegiado a cargo de dicho consultorio.',
                      style: TextStyle(color: textSecondary, fontSize: 13, height: 1.45),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Botón Entendido y Volver
              ElevatedButton(
                key: const Key('p032_accept_button'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.patientBluePrimary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  if (context.canPop()) {
                    context.pop(true);
                  } else {
                    context.go('/patient/dashboard');
                  }
                },
                child: const Text(
                  'Entendido y Volver al Registro',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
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

