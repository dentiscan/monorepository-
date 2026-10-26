import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/widgets/qr_code_widget.dart';

/// Pantalla de Código de Vinculación / QR Grande de Clínica (O-091 · 1984:53086)
class O091LinkingCodeScreen extends ConsumerStatefulWidget {
  const O091LinkingCodeScreen({super.key});

  @override
  ConsumerState<O091LinkingCodeScreen> createState() => _O091LinkingCodeScreenState();
}

class _O091LinkingCodeScreenState extends ConsumerState<O091LinkingCodeScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(patientsControllerProvider.notifier).loadSharedInvitation();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(patientsControllerProvider);
    final shared = state.sharedInvitation;

    final code = shared?['code']?.toString() ?? 'CARGANDO...';
    final qrPayload = shared?['qr_payload']?.toString() ?? 'dentiscan://clinic/invite/$code';
    final usedCount = (shared?['used_count'] as num?)?.toInt() ?? 0;
    final maxUses = (shared?['max_uses'] as num?)?.toInt() ?? 20;
    final clinicName = shared?['clinic_name']?.toString() ?? 'Tu Clínica';

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        title: const Text(
          'Código de Vinculación',
          style: TextStyle(
            color: AppColors.lightTextPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.lightTextPrimary),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Header description
              Text(
                clinicName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.lightTextPrimary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Muestra este código o QR en tu consultorio para que tus pacientes se vinculen a tu clínica desde su app.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.lightTextSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),

              // QR Code Card
              Center(
                child: QrCodeWidget(
                  data: qrPayload,
                  size: 240,
                ),
              ),
              const SizedBox(height: 24),

              // Code display container
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.lightBorder),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      code,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.0,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      icon: const Icon(Icons.copy, color: AppColors.primaryBlue),
                      tooltip: 'Copiar código',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: code));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Código "$code" copiado al portapapeles.'),
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: AppColors.tealSuccess,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Usage counter card (Modalidad A: 20 uses max)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primaryBlueLight,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.primaryBlueBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Vinculaciones del Código:',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.lightTextPrimary,
                          ),
                        ),
                        Text(
                          '$usedCount / $maxUses',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryBlue,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: maxUses > 0 ? (usedCount / maxUses).clamp(0.0, 1.0) : 0,
                        minHeight: 8,
                        backgroundColor: AppColors.lightBorder,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          usedCount >= maxUses ? AppColors.warningAmber : AppColors.primaryBlue,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      usedCount >= maxUses
                          ? 'Has alcanzado el límite de 20 vinculaciones de este código.'
                          : 'Código compartido permanente sin vencimiento temporal.',
                      style: TextStyle(
                        fontSize: 12,
                        color: usedCount >= maxUses ? AppColors.warningAmberDark : AppColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Return button
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.lightBorder),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Volver al Directorio',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.lightTextPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
