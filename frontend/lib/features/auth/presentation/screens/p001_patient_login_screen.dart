import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/features/auth/data/auth_repository.dart';

/// P-001: Acceso del paciente (Figma 1984:2400)
/// Pantalla oficial de autenticación para pacientes de DentiScan.
class P001PatientLoginScreen extends StatefulWidget {
  final AuthRepository? authRepository;
  final TokenStorage? tokenStorage;
  final String? pendingInvitationCode;
  final String? pendingClinicName;

  const P001PatientLoginScreen({
    super.key,
    this.authRepository,
    this.tokenStorage,
    this.pendingInvitationCode,
    this.pendingClinicName,
  });

  @override
  State<P001PatientLoginScreen> createState() => _P001PatientLoginScreenState();
}

class _P001PatientLoginScreenState extends State<P001PatientLoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  late final AuthRepository _authRepository;
  late final TokenStorage _tokenStorage;

  bool _obscurePassword = true;
  bool _rememberMe = true;
  bool _isLoading = false;
  String? _inlineError;
  int _failedAttempts = 0;

  @override
  void initState() {
    super.initState();
    _authRepository = widget.authRepository ?? AuthRepository();
    _tokenStorage = widget.tokenStorage ?? TokenStorage();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || !email.contains('@')) {
      setState(() => _inlineError = 'Ingresa un correo electrónico válido.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _inlineError = 'Ingresa tu contraseña.');
      return;
    }

    setState(() {
      _isLoading = true;
      _inlineError = null;
    });

    try {
      final res = await _authRepository.login(email, password);
      if (!mounted) return;

      // Reset failed attempts on success
      _failedAttempts = 0;

      // Extract and verify user role
      final role = res['role']?.toString() ?? 'PATIENT';
      await _tokenStorage.saveUserRole(role);

      if (!mounted) return;
      if (widget.pendingInvitationCode != null && widget.pendingInvitationCode!.trim().isNotEmpty) {
        try {
          await ApiClient().dio.post(
            '/api/v1/patients/me/link-invitation',
            data: {'code': widget.pendingInvitationCode!.trim().toUpperCase()},
          );
        } catch (_) {}
        if (!mounted) return;
        context.go('/patient/linking-success', extra: {
          'clinicName': widget.pendingClinicName ?? 'Clínica Odontológica',
          'invitationCode': widget.pendingInvitationCode!.trim(),
        });
      } else {
        // Navigate to Patient Dashboard P-007
        context.go('/patient/dashboard');
      }
    } catch (e) {
      if (!mounted) return;
      _failedAttempts++;
      final errStr = e.toString().toLowerCase();

      if (errStr.contains('bloquead') || errStr.contains('locked') || _failedAttempts >= 5) {
        // Navigate to P-038 Account Locked
        context.push('/patient/error/account-locked', extra: {
          'email': email,
          'lockDurationMinutes': 15,
        });
      } else if (errStr.contains('401') || errStr.contains('incorrect') || errStr.contains('credenciales')) {
        // Navigate to P-037 Wrong Password Screen
        final attemptsLeft = (5 - _failedAttempts).clamp(1, 4);
        context.push('/patient/error/wrong-password', extra: {
          'email': email,
          'attemptsLeft': attemptsLeft,
        });
      } else {
        setState(() {
          _inlineError = 'Error al iniciar sesión. Revisa tu conexión a internet e inténtalo nuevamente.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const scaffoldBg = AppColors.figmaDarkBg;
    const cardBg = AppColors.figmaDarkCard;
    const textPrimary = AppColors.figmaDarkTextPrimary;
    const textSecondary = AppColors.figmaDarkTextSecondary;
    const borderCol = AppColors.figmaDarkBorder;

    return Theme(
      data: AppTheme.darkTheme,
      child: Scaffold(
        backgroundColor: scaffoldBg,
        body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 24.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // App / Patient Brand Icon
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.patientBluePrimary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        color: AppColors.patientBluePrimary,
                        size: 38,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Header Titles
                  Text(
                    'Acceso del Paciente',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textPrimary,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Ingresa a tu cuenta para consultar tus citas, evaluaciones y clínica dental.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 14,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 28),

                  if (_inlineError != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.patientError.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.patientError.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.patientError, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _inlineError!,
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
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderCol),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Email Field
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
                          key: const Key('p001_email_input'),
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          style: TextStyle(color: textPrimary, fontSize: 15),
                          decoration: InputDecoration(
                            hintText: 'ejemplo@correo.com',
                            prefixIcon: const Icon(Icons.mail_outline, color: AppColors.patientBluePrimary),
                            filled: true,
                            fillColor: const Color(0xFF1E2D42),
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
                        const SizedBox(height: 20),

                        // Password Field
                        Text(
                          'CONTRASEÑA',
                          style: TextStyle(
                            color: textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const Key('p001_password_input'),
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          style: TextStyle(color: textPrimary, fontSize: 15),
                          decoration: InputDecoration(
                            hintText: 'Ingresa tu contraseña',
                            prefixIcon: const Icon(Icons.lock_outline, color: AppColors.patientBluePrimary),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword ? Icons.visibility_off : Icons.visibility,
                                size: 20,
                              ),
                              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                            ),
                            filled: true,
                            fillColor: const Color(0xFF1E2D42),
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
                        const SizedBox(height: 14),

                        // Remember Me & Forgot Password
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 8,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  height: 24,
                                  width: 24,
                                  child: Checkbox(
                                    key: const Key('p001_remember_me_checkbox'),
                                    value: _rememberMe,
                                    activeColor: AppColors.patientBluePrimary,
                                    onChanged: (v) => setState(() => _rememberMe = v ?? true),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Recordarme',
                                  style: TextStyle(color: textSecondary, fontSize: 13),
                                ),
                              ],
                            ),
                            GestureDetector(
                              key: const Key('p001_forgot_password_button'),
                              onTap: () => context.push(
                                '/patient/recover-password',
                                extra: {'email': _emailController.text.trim()},
                              ),
                              child: const Text(
                                '¿Olvidaste tu contraseña?',
                                style: TextStyle(
                                  color: AppColors.patientBluePrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Submit Button
                  ElevatedButton(
                    key: const Key('p001_submit_button'),
                    onPressed: _isLoading ? null : _handleLogin,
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
                        : const Text(
                            'Iniciar Sesión',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                  const SizedBox(height: 18),

                  // Acceso exclusivo para Paciente Invitado / Código (Figma P-001)
                  OutlinedButton.icon(
                    key: const Key('p001_clinic_code_button'),
                    onPressed: () => context.push('/patient/clinic-code'),
                    icon: const Icon(Icons.qr_code_scanner, color: AppColors.patientBluePrimary, size: 20),
                    label: const Text(
                      'Paciente Invitado / Código',
                      style: TextStyle(
                        color: AppColors.patientBluePrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.patientBluePrimary, width: 1.5),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Switch to Dentist login
                  Center(
                    child: TextButton(
                      key: const Key('p001_dentist_login_switch'),
                      onPressed: () => context.go('/login'),
                      child: Text(
                        '¿Eres Odontólogo o Clínica? Ingresa aquí',
                        style: TextStyle(
                          color: textSecondary,
                          fontSize: 13,
                          decoration: TextDecoration.underline,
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
      ),
    );
  }
}
