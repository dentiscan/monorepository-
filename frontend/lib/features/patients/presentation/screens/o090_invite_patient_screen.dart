import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/errors/app_error_handler.dart';
import 'package:frontend/core/guards/membership_guard.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:frontend/features/patients/presentation/utils/invitation_card_generator.dart';
import 'package:frontend/features/patients/presentation/widgets/qr_code_widget.dart';

/// Pantalla Oficial de Emisión de Invitación Individual (O-090 · Figma Node ID: 1984:52978)
/// Flujo sin formulario intermedio: Al pulsar el botón QR en el Directorio O-016,
/// se solicita o recupera automáticamente una invitación individual activa y se
/// muestra directamente el QR real, el código único y las opciones de compartir y navegación.
class O090InvitePatientScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic>? invitation;

  const O090InvitePatientScreen({
    super.key,
    this.invitation,
  });

  @override
  ConsumerState<O090InvitePatientScreen> createState() => _O090InvitePatientScreenState();
}

class _O090InvitePatientScreenState extends ConsumerState<O090InvitePatientScreen>
    with WidgetsBindingObserver {
  bool _initialLoadRequested = false;
  bool _isSharing = false;
  bool _isGeneratingNew = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Si recibimos una invitación específica en los parámetros, la fijamos en el controlador
    if (widget.invitation != null) {
      Future.microtask(() {
        ref
            .read(patientsControllerProvider.notifier)
            .setLatestIndividualInvitation(widget.invitation!);
      });
      _initialLoadRequested = true;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _checkAndGenerateInitialInvitation();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkExpirationAndRefreshIfNeeded();
    }
  }

  Map<String, dynamic>? _getCurrentInvitation() {
    return ref.watch(patientsControllerProvider).latestIndividualInvitation ?? widget.invitation;
  }

  bool _isExpired(Map<String, dynamic>? inv) {
    if (inv == null) return false;
    final status = inv['status']?.toString().toUpperCase();
    if (status == 'EXPIRED') return true;
    final expStr = inv['expires_at']?.toString();
    if (expStr != null && expStr.isNotEmpty) {
      try {
        final expDate = DateTime.parse(expStr);
        if (DateTime.now().isAfter(expDate)) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  void _checkAndGenerateInitialInvitation() {
    if (_initialLoadRequested) return;
    _initialLoadRequested = true;

    final state = ref.read(patientsControllerProvider);
    final inv = state.latestIndividualInvitation;

    // Si ya existe una invitación válida no expirada, la conservamos
    if (inv != null &&
        inv['status']?.toString().toUpperCase() == 'ACTIVE' &&
        !_isExpired(inv)) {
      return;
    }

    // Solicitar automáticamente una nueva invitación individual al abrir
    ref.read(patientsControllerProvider.notifier).createIndividualInvitation(null);
  }

  void _checkExpirationAndRefreshIfNeeded() {
    final inv = ref.read(patientsControllerProvider).latestIndividualInvitation;
    if (inv != null && _isExpired(inv) && !_isGeneratingNew) {
      _handleGenerateAnotherInvitation(navigateToO153: false);
    }
  }

  Future<void> _handleGenerateAnotherInvitation({bool navigateToO153 = true}) async {
    if (!MembershipGuard.canPerform(
      context,
      ref: ref,
      operationName: 'Generar invitación de paciente',
    )) {
      return;
    }
    if (_isGeneratingNew) return;
    setState(() => _isGeneratingNew = true);
    try {
      final success = await ref
          .read(patientsControllerProvider.notifier)
          .createIndividualInvitation(null);
      if (success && mounted && navigateToO153) {
        final newInv = ref.read(patientsControllerProvider).latestIndividualInvitation;
        context.push('/patients/new-invite', extra: {'invitation': newInv});
      }
    } catch (e) {
      if (mounted) {
        AppErrorHandler.handleError(
          context,
          e,
          ref: ref,
          operationName: 'Generar invitación de paciente',
        );
      }
    } finally {
      if (mounted) setState(() => _isGeneratingNew = false);
    }
  }

  Future<void> _handleShareInvitation(Map<String, dynamic> inv) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final codeStr = inv['code']?.toString() ?? 'INV-PENDING';
      final qrPayload = inv['qr_payload']?.toString().isNotEmpty == true
          ? inv['qr_payload'].toString()
          : 'dentiscan://invite/$codeStr';
      final clinicName = inv['clinic_name']?.toString() ?? 'DentiScan Clínica Odontológica';
      final patientName = inv['patient_name']?.toString();

      // Generación auténtica de la tarjeta PNG
      final bytes = await InvitationCardGenerator.generateCardBytes(
        clinicName: clinicName,
        code: codeStr,
        qrPayload: qrPayload,
        patientName: patientName,
      );
      final filePath = await InvitationCardGenerator.saveCardToTempFile(bytes, codeStr);

      if (!mounted) return;

      // Navegar a O-092 (Historial) y desplegar automáticamente el share sheet nativo sobre O-092
      context.push('/patients/history', extra: {
        'invitation': inv,
        'autoShare': true,
        'cardFilePath': filePath,
      });
    } catch (e) {
      if (mounted) {
        AppErrorHandler.handleError(
          context,
          e,
          ref: ref,
          operationName: 'Compartir tarjeta de invitación',
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(patientsControllerProvider);
    final inv = _getCurrentInvitation();

    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        title: Text(
          'Invitar Paciente',
          style: TextStyle(
            color: textPrimary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: cardBg,
        elevation: 0,
        iconTheme: IconThemeData(color: textPrimary),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/patients');
            }
          },
        ),
        actions: [
          TextButton(
            key: const Key('o090_history_appbar_button'),
            onPressed: () => context.push('/patients/history'),
            child: const Text(
              'Historial',
              style: TextStyle(
                color: AppColors.primaryBlue,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Builder(
            builder: (context) {
              // 1. Estado de Carga Inicial
              if ((state.isGenerating || _isGeneratingNew) && inv == null) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 80),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 48,
                          height: 48,
                          child: CircularProgressIndicator(
                            color: AppColors.primaryBlue,
                            strokeWidth: 3,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Generando código QR e invitación...',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Conectando de forma segura con el servidor',
                          style: TextStyle(
                            fontSize: 13,
                            color: textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              // 2. Estado de Error Inicial
              if (inv == null && state.errorMessage != null) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: Column(
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.errorRed, size: 52),
                        const SizedBox(height: 16),
                        Text(
                          'No se pudo generar la invitación',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          state.errorMessage!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: textSecondary,
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton.icon(
                          onPressed: () => _handleGenerateAnotherInvitation(navigateToO153: false),
                          icon: const Icon(Icons.refresh, color: Colors.white),
                          label: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBlue,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              // 3. Vista Oficial de Invitación Generada
              final codeStr = inv?['code']?.toString() ?? 'INV-PENDING';
              final qrPayload = inv?['qr_payload']?.toString().isNotEmpty == true
                  ? inv!['qr_payload'].toString()
                  : 'dentiscan://invite/$codeStr';
              final isCodeExpired = _isExpired(inv);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Badge Éxito
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F2E22) : AppColors.successGreenLight,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle, color: AppColors.tealSuccess, size: 16),
                        SizedBox(width: 6),
                        Text(
                          'Invitación Creada con Éxito',
                          style: TextStyle(
                            color: AppColors.tealSuccess,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Matriz de Código QR real compatible con OpenCV / ZBar / ZXing
                  QrCodeWidget(
                    data: qrPayload,
                    size: 220,
                  ),
                  const SizedBox(height: 20),

                  // Caja de Código Individual con Botón Copiar
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: surfaceBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          codeStr,
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2,
                            color: AppColors.primaryBlue,
                            fontFamily: 'monospace',
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton(
                          icon: const Icon(Icons.copy, color: AppColors.primaryBlue),
                          tooltip: 'Copiar código',
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: codeStr));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Código copiado al portapapeles.'),
                                behavior: SnackBarBehavior.floating,
                                backgroundColor: AppColors.tealSuccess,
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Badge de Vigencia (48 horas / Expirado)
                  if (isCodeExpired)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF3B1219) : const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.timer_off_outlined, color: AppColors.errorRed, size: 16),
                          SizedBox(width: 8),
                          Text(
                            'Código Expirado · Superó las 48 horas de vigencia',
                            style: TextStyle(
                              color: AppColors.errorRed,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.warningAmberLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.timer_outlined, color: AppColors.warningAmberDark, size: 16),
                          SizedBox(width: 8),
                          Text(
                            'Uso único · Válido por 48 horas',
                            style: TextStyle(
                              color: AppColors.warningAmberDark,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),

                  // Texto instructivo del paciente
                  Text(
                    'Tu paciente puede escanear este código QR desde su app DentiScan o ingresar el código individual manualmente.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: textSecondary,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Botón Compartir Invitación -> Abre O-092 y despliega share sheet
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      key: const Key('share_invitation_button'),
                      onPressed: _isSharing || inv == null ? null : () => _handleShareInvitation(inv),
                      icon: _isSharing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.share_rounded, size: 18, color: Colors.white),
                      label: Text(
                        _isSharing ? 'Preparando Tarjeta...' : 'Compartir Invitación',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Botón Generar Otra Invitación -> Emite nueva invitación y abre O-153
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      key: const Key('generate_another_code_button'),
                      onPressed: _isGeneratingNew || state.isGenerating
                          ? null
                          : () => _handleGenerateAnotherInvitation(navigateToO153: true),
                      icon: _isGeneratingNew || state.isGenerating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.primaryBlue),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      label: const Text(
                        'Generar Otra Invitación',
                        style: TextStyle(
                          color: AppColors.primaryBlue,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Botón Ver Historial de Invitaciones -> Navega a O-092 sin autoShare
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      key: const Key('view_invitations_history_button'),
                      onPressed: () => context.push('/patients/history'),
                      icon: const Icon(Icons.history_rounded, size: 18),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textPrimary,
                        side: BorderSide(color: surfaceBorder),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      label: const Text(
                        'Ver Historial de Invitaciones',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Enlace Volver al Directorio
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: TextButton.icon(
                      key: const Key('return_to_directory_button'),
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go('/patients');
                        }
                      },
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text(
                        'Volver al Directorio',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
