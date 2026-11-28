import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/core/utils/qr_code_decoder.dart';
import 'package:frontend/features/registration_patient/data/patient_registration_repository.dart';

/// P-002: Código de la clínica (Figma 1984:2512)
/// Permite ingresar manualmente el código alfanumérico provisto por la clínica u odontólogo.
class P002ClinicCodeScreen extends StatefulWidget {
  final PatientRegistrationRepository? repository;
  final TokenStorage? tokenStorage;

  const P002ClinicCodeScreen({
    super.key,
    this.repository,
    this.tokenStorage,
  });

  @override
  State<P002ClinicCodeScreen> createState() => _P002ClinicCodeScreenState();
}

class _P002ClinicCodeScreenState extends State<P002ClinicCodeScreen> {
  final TextEditingController _codeController = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late final PatientRegistrationRepository _repository;

  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? PatientRegistrationRepository();
    _codeController.addListener(_onCodeChanged);
  }

  @override
  void dispose() {
    _codeController.removeListener(_onCodeChanged);
    _codeController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onCodeChanged() {
    setState(() {
      _errorMessage = null;
    });
  }

  Future<void> _validateAndProceed() async {
    final rawInput = _codeController.text.trim();
    final decodeResult = QrCodeDecoder.decode(rawInput);
    if (!decodeResult.isValid || decodeResult.code == null) {
      setState(() {
        _errorMessage = decodeResult.errorMessage ?? 'Ingresa un código válido de al menos 4 caracteres';
      });
      return;
    }

    final code = decodeResult.code!;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _repository.validateInvitationCode(code);
      if (!mounted) return;

      final clinicId = res['clinic_id']?.toString() ?? '';
      final clinicName = res['clinic_name']?.toString() ?? 'Clínica Odontológica';
      final clinicCity = res['clinic_city']?.toString() ?? res['clinic_address']?.toString() ?? 'Huánuco, Perú';
      final codeType = res['code_type']?.toString() ?? 'SHARED';

      // Navegar a la pantalla oficial de confirmación visual de clínica (Figma P-057 Pre-Registro)
      // LA VALIDACIÓN NO CONSUME EL CÓDIGO
      context.push('/patient/clinic-confirmation', extra: {
        'clinicId': clinicId,
        'clinicName': clinicName,
        'clinicCity': clinicCity,
        'invitationCode': code,
        'codeType': codeType,
        'isPreRegistration': true,
      });
    } catch (e) {
      if (!mounted) return;
      final classified = QrCodeDecoder.classifyError(e);
      context.push('/patient/error/invalid-code', extra: {
        'code': code,
        'title': classified.title,
        'reason': classified.reason,
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.patientBgLight;
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.patientTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.patientTextSecondary;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.patientBorder;

    final isValidCode = _codeController.text.trim().length >= 4;

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: scaffoldBg,
        elevation: 0,
        leading: IconButton(
          key: const Key('p002_back_button'),
          icon: Icon(Icons.arrow_back_ios_new, color: textPrimary, size: 20),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Icon Header
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppColors.patientBluePrimary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.pin_outlined,
                        color: AppColors.patientBluePrimary,
                        size: 32,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Title & Subtitle
                  Text(
                    'Código de la clínica',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Ingresa el código alfanumérico proporcionado por tu clínica u odontólogo para asociarte.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Input Card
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
                        Text(
                          'CÓDIGO DE VINCULACIÓN',
                          style: TextStyle(
                            color: textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          key: const Key('p002_code_input'),
                          controller: _codeController,
                          focusNode: _focusNode,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\-]')),
                            LengthLimitingTextInputFormatter(25),
                          ],
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2.0,
                          ),
                          decoration: InputDecoration(
                            hintText: 'CLNICADE-08872',
                            hintStyle: TextStyle(
                              color: textSecondary.withValues(alpha: 0.5),
                              letterSpacing: 2.0,
                              fontWeight: FontWeight.normal,
                              fontSize: 16,
                            ),
                            prefixIcon: const Icon(
                              Icons.key_outlined,
                              color: AppColors.patientBluePrimary,
                            ),
                            suffixIcon: _codeController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 20),
                                    onPressed: () => _codeController.clear(),
                                  )
                                : null,
                            filled: true,
                            fillColor: isDark ? const Color(0xFF1E2D42) : const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: borderCol),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: borderCol),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                color: AppColors.patientBluePrimary,
                                width: 2,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          ),
                        ),
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.error_outline, size: 16, color: AppColors.patientError),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _errorMessage!,
                                  style: const TextStyle(
                                    color: AppColors.patientError,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Button Ingresar (Figma Node 1984:2512)
                  ElevatedButton(
                    key: const Key('p002_validate_button'),
                    onPressed: (_isLoading || !isValidCode) ? null : _validateAndProceed,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.patientBluePrimary.withValues(alpha: 0.35),
                      disabledForegroundColor: Colors.white70,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                            ),
                          )
                        : const Text(
                            'Ingresar',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.2,
                            ),
                          ),
                  ),
                  const SizedBox(height: 24),

                  // Divider OR
                  Row(
                    children: [
                      Expanded(child: Divider(color: borderCol)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: Text(
                          'O bien',
                          style: TextStyle(color: textSecondary, fontSize: 13),
                        ),
                      ),
                      Expanded(child: Divider(color: borderCol)),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Option Escanear QR (Figma Node 1984:2512)
                  OutlinedButton.icon(
                    key: const Key('p002_scan_qr_button'),
                    onPressed: () => context.push('/patient/scan-qr'),
                    icon: const Icon(Icons.qr_code_scanner, color: AppColors.patientBluePrimary),
                    label: const Text(
                      'Escanear QR',
                      style: TextStyle(
                        color: AppColors.patientBluePrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.patientBluePrimary),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Link Iniciar Sesión para pacientes con cuenta
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '¿Ya tienes cuenta? ',
                        style: TextStyle(color: textSecondary, fontSize: 13),
                      ),
                      GestureDetector(
                        onTap: () => context.push('/'),
                        child: const Text(
                          'Iniciar sesión',
                          style: TextStyle(
                            color: AppColors.patientBluePrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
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
