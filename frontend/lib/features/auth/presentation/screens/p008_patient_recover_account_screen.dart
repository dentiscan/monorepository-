import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';

/// P-008: Recuperar cuenta del paciente
/// Soporta Variante 1 (Figma 1984:365 - Solicitud de código) y
/// Variante 2 (Figma 1984:55120 - Verificación OTP y cambio de contraseña).
class P008PatientRecoverAccountScreen extends StatefulWidget {
  final AuthRepository? repository;
  final String? initialEmail;

  const P008PatientRecoverAccountScreen({
    super.key,
    this.repository,
    this.initialEmail,
  });

  @override
  State<P008PatientRecoverAccountScreen> createState() => _P008PatientRecoverAccountScreenState();
}

class _P008PatientRecoverAccountScreenState extends State<P008PatientRecoverAccountScreen> {
  late final AuthRepository _repository;

  int _step = 1; // 1: Request OTP (1984:365), 2: Verify & Reset (1984:55120)
  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  // Controllers Step 1
  final TextEditingController _emailController = TextEditingController();

  // Controllers Step 2
  final TextEditingController _otpController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  bool _obscureNewPass = true;
  bool _obscureConfirmPass = true;
  String? _resetToken;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? AuthRepository();
    if (widget.initialEmail != null && widget.initialEmail!.isNotEmpty) {
      _emailController.text = widget.initialEmail!;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleRequestOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _errorMessage = 'Por favor ingresa un correo electrónico válido.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await _repository.requestPasswordResetOtp(email);
      if (!mounted) return;
      setState(() {
        _step = 2;
        _successMessage = 'Código enviado exitosamente a $email';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'No pudimos enviar el código. Verifica el correo e inténtalo nuevamente.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleResetPassword() async {
    final email = _emailController.text.trim();
    final otp = _otpController.text.trim();
    final newPass = _newPasswordController.text;
    final confirmPass = _confirmPasswordController.text;

    if (otp.length < 6) {
      setState(() {
        _errorMessage = 'Ingresa el código completo de 6 dígitos.';
      });
      return;
    }

    if (newPass.length < 8) {
      setState(() {
        _errorMessage = 'La contraseña debe tener al menos 8 caracteres.';
      });
      return;
    }

    if (newPass != confirmPass) {
      setState(() {
        _errorMessage = 'Las contraseñas no coinciden.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // 1. Verify OTP to get reset token
      final verifyRes = await _repository.verifyPasswordResetOtp(
        email: email,
        otp: otp,
      );
      _resetToken = verifyRes['reset_token']?.toString() ?? 'valid_token';

      // 2. Perform reset
      await _repository.resetPassword(
        email: email,
        resetToken: _resetToken!,
        newPassword: newPass,
      );

      if (!mounted) return;

      // Show success dialog and navigate to Login
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.isDark(context) ? AppColors.figmaDarkCard : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: AppColors.patientSuccess),
              SizedBox(width: 8),
              Text('Contraseña actualizada', style: TextStyle(fontSize: 18)),
            ],
          ),
          content: const Text(
            'Tu contraseña ha sido restablecida exitosamente. Ya puedes iniciar sesión con tu nueva clave.',
            style: TextStyle(fontSize: 14),
          ),
          actions: [
            ElevatedButton(
              key: const Key('p008_success_dialog_button'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.patientBluePrimary,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(ctx);
                context.go('/');
              },
              child: const Text('Iniciar Sesión'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'El código ingresado es incorrecto o ha expirado. Por favor verifica.';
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

    return Scaffold(
      backgroundColor: scaffoldBg,
      appBar: AppBar(
        backgroundColor: scaffoldBg,
        elevation: 0,
        leading: IconButton(
          key: const Key('p008_back_button'),
          icon: Icon(Icons.arrow_back_ios_new, color: textPrimary, size: 20),
          onPressed: () {
            if (_step == 2) {
              setState(() {
                _step = 1;
                _errorMessage = null;
              });
            } else if (context.canPop()) {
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
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: AppColors.patientBluePrimary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _step == 1 ? Icons.lock_reset_rounded : Icons.mark_email_read_outlined,
                        color: AppColors.patientBluePrimary,
                        size: 34,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Title & Description
                  Text(
                    _step == 1 ? 'Recuperar cuenta' : 'Código de verificación',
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
                    _step == 1
                        ? 'Ingresa el correo electrónico asociado a tu cuenta de paciente para recibir el código de restablecimiento.'
                        : 'Hemos enviado un código de 6 dígitos a ${_emailController.text}. Ingrésalo a continuación junto a tu nueva clave.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 28),

                  if (_successMessage != null && _step == 2) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.patientSuccess.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.patientSuccess.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_outline, color: AppColors.patientSuccess, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _successMessage!,
                              style: const TextStyle(color: AppColors.patientSuccess, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.patientError.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.patientError.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.patientError, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(color: AppColors.patientError, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Form Container
                  Container(
                    padding: const EdgeInsets.all(20),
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
                    child: _step == 1
                        ? _buildStep1Form(isDark, textPrimary, textSecondary, borderCol)
                        : _buildStep2Form(isDark, textPrimary, textSecondary, borderCol),
                  ),
                  const SizedBox(height: 24),

                  // Action Button
                  ElevatedButton(
                    key: Key(_step == 1 ? 'p008_send_otp_button' : 'p008_reset_pass_button'),
                    onPressed: _isLoading
                        ? null
                        : (_step == 1 ? _handleRequestOtp : _handleResetPassword),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.patientBluePrimary,
                      foregroundColor: Colors.white,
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
                        : Text(
                            _step == 1 ? 'Enviar código de verificación' : 'Restablecer contraseña',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                  const SizedBox(height: 20),

                  // Return to Login
                  Center(
                    child: TextButton.icon(
                      key: const Key('p008_return_login_button'),
                      onPressed: () => context.go('/'),
                      icon: const Icon(Icons.arrow_back, size: 18, color: AppColors.patientBluePrimary),
                      label: const Text(
                        'Volver a iniciar sesión',
                        style: TextStyle(
                          color: AppColors.patientBluePrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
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

  Widget _buildStep1Form(bool isDark, Color textPrimary, Color textSecondary, Color borderCol) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CORREO ELECTRÓNICO',
          style: TextStyle(
            color: textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('p008_email_input'),
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          style: TextStyle(color: textPrimary, fontSize: 15),
          decoration: InputDecoration(
            hintText: 'ejemplo@correo.com',
            prefixIcon: const Icon(Icons.mail_outline, color: AppColors.patientBluePrimary),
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
              borderSide: const BorderSide(color: AppColors.patientBluePrimary, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2Form(bool isDark, Color textPrimary, Color textSecondary, Color borderCol) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CÓDIGO DE 6 DÍGITOS',
          style: TextStyle(
            color: textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('p008_otp_input'),
          controller: _otpController,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          style: TextStyle(
            color: textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.bold,
            letterSpacing: 6.0,
          ),
          decoration: InputDecoration(
            hintText: '123456',
            prefixIcon: const Icon(Icons.pin_outlined, color: AppColors.patientBluePrimary),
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
              borderSide: const BorderSide(color: AppColors.patientBluePrimary, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
        ),
        const SizedBox(height: 18),

        Text(
          'NUEVA CONTRASEÑA',
          style: TextStyle(
            color: textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('p008_new_password_input'),
          controller: _newPasswordController,
          obscureText: _obscureNewPass,
          style: TextStyle(color: textPrimary, fontSize: 15),
          decoration: InputDecoration(
            hintText: 'Mínimo 8 caracteres',
            prefixIcon: const Icon(Icons.lock_outline, color: AppColors.patientBluePrimary),
            suffixIcon: IconButton(
              icon: Icon(_obscureNewPass ? Icons.visibility_off : Icons.visibility, size: 20),
              onPressed: () => setState(() => _obscureNewPass = !_obscureNewPass),
            ),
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
              borderSide: const BorderSide(color: AppColors.patientBluePrimary, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
        ),
        const SizedBox(height: 18),

        Text(
          'CONFIRMAR NUEVA CONTRASEÑA',
          style: TextStyle(
            color: textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const Key('p008_confirm_password_input'),
          controller: _confirmPasswordController,
          obscureText: _obscureConfirmPass,
          style: TextStyle(color: textPrimary, fontSize: 15),
          decoration: InputDecoration(
            hintText: 'Repite tu nueva clave',
            prefixIcon: const Icon(Icons.lock_outline, color: AppColors.patientBluePrimary),
            suffixIcon: IconButton(
              icon: Icon(_obscureConfirmPass ? Icons.visibility_off : Icons.visibility, size: 20),
              onPressed: () => setState(() => _obscureConfirmPass = !_obscureConfirmPass),
            ),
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
              borderSide: const BorderSide(color: AppColors.patientBluePrimary, width: 2),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('p008_resend_otp_button'),
            onPressed: _isLoading ? null : _handleRequestOtp,
            child: const Text(
              '¿No recibiste el código? Reenviar',
              style: TextStyle(color: AppColors.patientBluePrimary, fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }
}

