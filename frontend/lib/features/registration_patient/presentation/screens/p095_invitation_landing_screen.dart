import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:dio/dio.dart';
import 'package:frontend/features/registration_patient/presentation/screens/p057_linking_success_screen.dart';

/// Pantalla Oficial de Recepción y Validación de Invitación Dental (Deep Link QR / dentiscan://invite/{code})
class P095InvitationLandingScreen extends ConsumerStatefulWidget {
  final String code;

  const P095InvitationLandingScreen({
    super.key,
    required this.code,
  });

  @override
  ConsumerState<P095InvitationLandingScreen> createState() => _P095InvitationLandingScreenState();
}

class _P095InvitationLandingScreenState extends ConsumerState<P095InvitationLandingScreen> {
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic>? _invitationData;

  @override
  void initState() {
    super.initState();
    _validateInvitation();
  }

  Future<void> _validateInvitation() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final cleanCode = widget.code.trim().toUpperCase();
      final client = ApiClient();
      final response = await client.dio.get('/api/v1/invitations/validate/$cleanCode');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _invitationData = response.data as Map<String, dynamic>;
        });
      }
    } on DioException catch (e) {
      if (!mounted) return;
      String msg = 'No se pudo verificar la invitación.';
      if (e.response?.statusCode == 404) {
        msg = 'El código de vinculación no existe o es inválido.';
      } else if (e.response?.statusCode == 400) {
        msg = 'El código de vinculación individual ha caducado (vigencia máxima de 48 horas superada).';
      } else if (e.response?.statusCode == 409) {
        msg = 'Esta invitación ya fue utilizada previamente o alcanzó su límite de vinculaciones.';
      } else if (e.response?.data is Map && (e.response?.data as Map).containsKey('detail')) {
        msg = e.response!.data['detail'].toString();
      }
      setState(() {
        _isLoading = false;
        _errorMessage = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Error de conexión: ${e.toString()}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final surfaceBorder = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Builder(
                builder: (context) {
                  // 1. Cargando
                  if (_isLoading) {
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 48,
                          height: 48,
                          child: CircularProgressIndicator(color: AppColors.primaryBlue, strokeWidth: 3),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          'Verificando invitación dental...',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Código: ${widget.code}',
                          style: TextStyle(fontSize: 13, color: textSecondary),
                        ),
                      ],
                    );
                  }

                  // 2. Invitación Expirada o Inválida
                  if (_errorMessage != null) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(Icons.link_off_rounded, color: AppColors.errorRed, size: 64),
                        const SizedBox(height: 16),
                        Text(
                          'Invitación No Disponible',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF3B1219) : const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.errorRed.withValues(alpha: 0.3)),
                          ),
                          child: Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: isDark ? Colors.white : AppColors.errorRed,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        ElevatedButton(
                          onPressed: () => context.go('/patient/register'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryBlue,
                            minimumSize: const Size(double.infinity, 48),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text(
                            'Registrarme sin Vinculación',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () => context.go('/'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(double.infinity, 48),
                            side: BorderSide(color: surfaceBorder),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          child: Text(
                            'Ir al Inicio',
                            style: TextStyle(color: textPrimary, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    );
                  }

                  // 3. Invitación Válida -> Converge en P-057 (Figma 1984:2763 Pre-Registro)
                  final clinicName = _invitationData?['clinic_name']?.toString() ?? 'Clínica Odontológica';
                  final clinicAddress = _invitationData?['clinic_address']?.toString() ?? '';
                  final clinicCity = _invitationData?['clinic_city']?.toString() ?? clinicAddress;
                  final clinicId = _invitationData?['clinic_id']?.toString() ?? '';
                  final codeType = _invitationData?['code_type']?.toString() ?? 'INDIVIDUAL';

                  return P057LinkingSuccessScreen(
                    clinicId: clinicId,
                    clinicName: clinicName,
                    clinicCity: clinicCity,
                    invitationCode: widget.code,
                    codeType: codeType,
                    isPreRegistration: true,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

