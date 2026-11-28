import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/subscriptions/presentation/controllers/subscription_controller.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/theme/theme_provider.dart';
import 'package:frontend/features/patients/presentation/controllers/patients_controller.dart';
import 'package:dio/dio.dart';

class O001LoginScreen extends ConsumerStatefulWidget {
  final String? pendingInvitationCode;
  final String? pendingClinicName;
  final String? prefilledEmail;

  const O001LoginScreen({
    super.key,
    this.pendingInvitationCode,
    this.pendingClinicName,
    this.prefilledEmail,
  });

  @override
  ConsumerState<O001LoginScreen> createState() => _O001LoginScreenState();
}

class _O001LoginScreenState extends ConsumerState<O001LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();
  bool _rememberMe = true;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(themeModeProvider.notifier).resetToPublicTheme();
      }
    });
    if (widget.prefilledEmail != null && widget.prefilledEmail!.isNotEmpty) {
      _emailController.text = widget.prefilledEmail!;
      _rememberMe = true;
    } else {
      _loadRememberedEmail();
    }
  }

  Future<void> _loadRememberedEmail() async {
    final storage = TokenStorage();
    final savedEmail = await storage.getRememberedEmail();
    if (savedEmail != null && savedEmail.isNotEmpty && mounted) {
      setState(() {
        _emailController.text = savedEmail;
        _rememberMe = true;
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Por favor, ingrese su correo y contraseña.'),
          backgroundColor: AppColors.errorRed,
        ),
      );
      return;
    }

    final success = await ref
        .read(authControllerProvider.notifier)
        .login(email, password);

    if (!mounted) return;

    if (success) {
      final storage = TokenStorage();
      if (_rememberMe) {
        await storage.saveRememberedEmail(email);
      } else {
        await storage.clearRememberedEmail();
      }

      if (!mounted) return;

      final role = ref.read(authControllerProvider).userRole;
      if (role == 'PATIENT') {
        if (widget.pendingInvitationCode != null && widget.pendingInvitationCode!.trim().isNotEmpty) {
          await _showClinicLinkConfirmationDialog(
            code: widget.pendingInvitationCode!.trim(),
            clinicName: widget.pendingClinicName ?? 'Clínica Odontológica',
          );
        } else {
          try {
            context.go('/patient/dashboard');
          } catch (_) {}
        }
      } else {
        if (widget.pendingInvitationCode != null && widget.pendingInvitationCode!.trim().isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Los códigos de vinculación de paciente no aplican a cuentas de odontólogo.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        final authData = ref.read(authControllerProvider).userData;
        final sub = authData?['subscription'] as Map<String, dynamic>?;
        if (sub != null) {
          final userId = (authData?['user'] as Map?)?['id']?.toString();
          ref.read(subscriptionControllerProvider.notifier).setSubscriptionData(sub, userId: userId);
        }
        final isReadOnly = sub?['is_read_only'] == true;
        final isActive = sub?['is_active'] == true;
        try {
          if (sub != null && (isReadOnly || !isActive)) {
            context.go('/subscription/expired', extra: sub);
          } else {
            context.go('/dashboard');
          }
        } catch (_) {
          try {
            context.go('/dashboard');
          } catch (_) {}
        }
      }
    } else {
      final errorMsg = ref.read(authControllerProvider).errorMessage ??
          'Credenciales incorrectas o error de conexión.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMsg),
          backgroundColor: AppColors.errorRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _showClinicLinkConfirmationDialog({
    required String code,
    required String clinicName,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    bool isLinking = false;
    String? dialogError;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          const dialogBg = AppColors.figmaDarkCard;
          const textPrimary = AppColors.figmaDarkTextPrimary;
          const textSecondary = AppColors.figmaDarkTextSecondary;
          const surfaceBorder = AppColors.figmaDarkBorder;

          return Theme(
            data: AppTheme.darkTheme,
            child: AlertDialog(
              backgroundColor: dialogBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: surfaceBorder),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlueLight,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.local_hospital_rounded, color: AppColors.primaryBlue, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Confirmar Vinculación',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '¿Deseas vincular tu cuenta y expediente dental a la siguiente clínica para recibir atención personalizada?',
                      style: TextStyle(fontSize: 13, color: textSecondary, height: 1.4),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: surfaceBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.verified, color: AppColors.tealSuccess, size: 16),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  clinicName,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBlueLight.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Código: $cleanCode',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: AppColors.primaryBlue,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (dialogError != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3B1219),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.errorRed.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          dialogError!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                // Botón Cancelar (no consume la invitación bajo ningún motivo)
              TextButton(
                key: const Key('cancel_clinic_link_button'),
                onPressed: isLinking
                    ? null
                    : () {
                        Navigator.of(dialogCtx).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Vinculación cancelada. Puedes ingresar un código en cualquier momento.'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                          context.go('/patient/dashboard');
                        }
                      },
                child: Text(
                  'Omitir por ahora',
                  style: TextStyle(color: textSecondary, fontWeight: FontWeight.w600),
                ),
              ),
              // Botón Confirmar Vinculación
              ElevatedButton(
                key: const Key('confirm_clinic_link_button'),
                onPressed: isLinking
                    ? null
                    : () async {
                        setDialogState(() {
                          isLinking = true;
                          dialogError = null;
                        });
                        try {
                          final repo = ref.read(patientsRepositoryProvider);
                          final result = await repo.linkAuthenticatedPatient(cleanCode);

                          if (dialogCtx.mounted) {
                            Navigator.of(dialogCtx).pop();
                          }
                          if (!mounted) return;

                          final statusStr = result['status']?.toString();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                statusStr == 'already_linked'
                                    ? 'Ya estabas vinculado a esta clínica.'
                                    : '¡Vinculación a la clínica completada con éxito!',
                              ),
                              backgroundColor: AppColors.tealSuccess,
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                          if (statusStr == 'already_linked') {
                            context.go('/patient/dashboard');
                          } else {
                            context.go('/patient/linking-success', extra: {
                              'clinicName': result['clinic_name'] ?? clinicName,
                              'clinicId': result['clinic_id'] ?? '',
                              'invitationCode': cleanCode,
                              'codeType': result['code_type'] ?? 'INDIVIDUAL',
                              'isPreRegistration': false,
                            });
                          }
                        } on DioException catch (dioErr) {
                          setDialogState(() {
                            isLinking = false;
                            final resp = dioErr.response;
                            if (resp?.statusCode == 409) {
                              dialogError = resp?.data?['detail']?.toString() ??
                                  'Conflicto: ya perteneces a otra clínica o la invitación ya fue utilizada.';
                            } else if (resp?.statusCode == 400) {
                              dialogError = resp?.data?['detail']?.toString() ??
                                  'El código de vinculación ha caducado.';
                            } else if (resp?.statusCode == 404) {
                              dialogError = 'Código de vinculación no encontrado.';
                            } else {
                              dialogError = resp?.data?['detail']?.toString() ??
                                  'Error al vincular con la clínica: ${dioErr.message}';
                            }
                          });
                        } catch (e) {
                          setDialogState(() {
                            isLinking = false;
                            dialogError = 'Error inesperado: ${e.toString()}';
                          });
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
                child: isLinking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text(
                        'Vincularme',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    const scaffoldBg = AppColors.figmaDarkBg;
    const cardBg = AppColors.figmaDarkCard;
    const textPrimary = AppColors.figmaDarkTextPrimary;
    const textSecondary = AppColors.figmaDarkTextSecondary;
    const textMuted = AppColors.figmaDarkTextMuted;
    const inputBg = AppColors.figmaDarkInput;
    const borderCol = AppColors.figmaDarkBorder;

    return Theme(
      data: AppTheme.darkTheme,
      child: Scaffold(
        backgroundColor: scaffoldBg,
        body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28.0, vertical: 24.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),

                  // Logotipo Oficial DentiScan
                  Center(
                    child: Image.asset(
                      'assets/splash/logo_dentiscan_transparente.png',
                      height: 104,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Title & Subtitle
                  Center(
                    child: Text(
                      'DentiScan',
                      style: TextStyle(
                        color: textPrimary,
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      'Portal de Gestión DentiScan',
                      style: TextStyle(
                        color: textSecondary,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(height: 36),

                  // Error Banner
                  if (authState.errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.errorRedLight,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.errorRed.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.errorRed, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              authState.errorMessage!,
                              style: const TextStyle(
                                color: AppColors.errorRedDark,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Pending Linking Banner
                  if (widget.pendingInvitationCode != null && widget.pendingInvitationCode!.trim().isNotEmpty) ...[
                    Container(
                      key: const Key('pending_invitation_banner'),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0C2A3A),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.primaryBlue.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.link_rounded, color: AppColors.primaryBlue, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Vinculación Clínica Pendiente',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Inicia sesión con tu cuenta de paciente para confirmar tu vinculación a ${widget.pendingClinicName ?? "la clínica"}.',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: textSecondary,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // Email Label
                  Text(
                    'CORREO ELECTRÓNICO',
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: inputBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderCol),
                    ),
                    child: TextField(
                      key: const Key('o001_email_input'),
                      controller: _emailController,
                      focusNode: _emailFocusNode,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      onSubmitted: (_) {
                        FocusScope.of(context).requestFocus(_passwordFocusNode);
                      },
                      style: TextStyle(color: textPrimary, fontSize: 15),
                      decoration: InputDecoration(
                        hintText: 'correo@example.com',
                        hintStyle: TextStyle(color: textMuted, fontSize: 14),
                        prefixIcon: Icon(Icons.mail_outline, color: textSecondary, size: 20),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Password Label
                  Text(
                    'PASSWORD',
                    style: TextStyle(
                      color: textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: inputBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderCol),
                    ),
                    child: TextField(
                      key: const Key('o001_password_input'),
                      controller: _passwordController,
                      focusNode: _passwordFocusNode,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        _handleLogin();
                      },
                      style: TextStyle(color: textPrimary, fontSize: 15),
                      decoration: InputDecoration(
                        hintText: '••••••••',
                        hintStyle: TextStyle(color: textMuted, fontSize: 14),
                        prefixIcon: Icon(Icons.lock_outline, color: textSecondary, size: 20),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            color: textSecondary,
                            size: 20,
                          ),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Remember Me & Forgot Password Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: Checkbox(
                              value: _rememberMe,
                              onChanged: (val) => setState(() => _rememberMe = val ?? false),
                              activeColor: AppColors.primaryBlue,
                              checkColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                              side: BorderSide(color: borderCol, width: 1.5),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Remember Me',
                            style: TextStyle(color: textPrimary, fontSize: 13),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: () => context.push('/forgot-password'),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Forgot Password?',
                          style: TextStyle(
                            color: AppColors.primaryBlue,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),

                  // Login Button
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      key: const Key('o001_login_button'),
                      onPressed: authState.isLoading ? null : _handleLogin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryBlue,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      child: authState.isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Log In',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Registrarse como Odontólogo Button
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: () {
                        context.push('/register');
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                        backgroundColor: Colors.transparent,
                      ),
                      child: const Text(
                        'Registrarse como Odontólogo',
                        style: TextStyle(
                          color: AppColors.primaryBlue,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // OR Divider
                  Row(
                    children: [
                      Expanded(child: Divider(color: borderCol, thickness: 1)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'OR',
                          style: TextStyle(
                            color: textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(child: Divider(color: borderCol, thickness: 1)),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Paciente Invitado / Código (P-001 Figma 1984:2400)
                  SizedBox(
                    height: 50,
                    child: TextButton(
                      key: const Key('p001_clinic_code_button'),
                      onPressed: () => context.push('/patient/clinic-code'),
                      style: TextButton.styleFrom(
                        backgroundColor: cardBg,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25),
                          side: BorderSide(color: borderCol),
                        ),
                      ),
                      child: Text(
                        'Paciente Invitado / Código',
                        style: TextStyle(
                          color: textSecondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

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
