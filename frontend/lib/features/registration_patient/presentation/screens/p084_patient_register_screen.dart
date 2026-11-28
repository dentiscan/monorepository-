import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/registration_patient/presentation/controllers/patient_registration_controller.dart';

/// Pantalla Oficial de Registro del Paciente (HU0001)
/// Corresponde a los marcos Figma EXPORTACIONES:
/// - P-084 · Crear mi cuenta 2 (Node ID: 1984:2816)
/// - P-036 · Registro - consentimiento aceptado 2 (Node ID: 1984:2678)
class P084PatientRegisterScreen extends ConsumerStatefulWidget {
  final String? invitationCode;
  final String? clinicName;
  final String? clinicId;

  const P084PatientRegisterScreen({
    super.key,
    this.invitationCode,
    this.clinicName,
    this.clinicId,
  });

  @override
  ConsumerState<P084PatientRegisterScreen> createState() =>
      _P084PatientRegisterScreenState();
}

class _P084PatientRegisterScreenState
    extends ConsumerState<P084PatientRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _consentAccepted = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    // CA2: Validación de consentimiento informado
    if (!_consentAccepted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Debe aceptar el consentimiento informado y política de privacidad (Ley N° 29733) para registrarse.',
          ),
          backgroundColor: AppColors.warningAmber,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final fullName = '${_firstNameController.text.trim()} ${_lastNameController.text.trim()}'.trim();
    final codeToUse = widget.invitationCode;

    final success = await ref
        .read(patientRegistrationControllerProvider.notifier)
        .register(
          fullName: fullName,
          firstName: _firstNameController.text.trim(),
          lastName: _lastNameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          phone: _phoneController.text.trim(),
          clinicId: widget.clinicId,
          clinicName: widget.clinicName,
          invitationCode: codeToUse,
          consentAccepted: _consentAccepted,
        );

    if (!mounted) return;

    if (success) {
      // CA4: Registro exitoso -> Redirige a P-057 (si vinculó clínica) o P-033 (si es normal sin clínica)
      final state = ref.read(patientRegistrationControllerProvider);
      final registered = state.registeredData;
      final linkedClinicId = registered?['patient']?['clinic_id'] ?? widget.clinicId;
      final linkedClinicName = registered?['patient']?['clinic_name'] ?? widget.clinicName;

      if (codeToUse != null && codeToUse.isNotEmpty && linkedClinicId != null) {
        context.go(
          '/patient/linking-success',
          extra: {
            'clinicId': linkedClinicId.toString(),
            'clinicName': linkedClinicName?.toString() ?? 'Clínica Odontológica',
            'invitationCode': codeToUse,
            'patientName': registered?['patient']?['full_name'] ?? fullName,
            'isPreRegistration': false,
          },
        );
      } else {
        context.go(
          '/patient/welcome',
          extra: {
            'patient_name': registered?['patient']?['full_name'] ?? fullName,
            'clinic_name': registered?['patient']?['clinic_name'] as String?,
            'email': registered?['email'] ?? _emailController.text.trim(),
          },
        );
      }
    } else {
      // CA3: Duplicidad o error
      final error = ref.read(patientRegistrationControllerProvider).errorMessage ?? '';
      if (error.toLowerCase().contains('correo ya registrado') ||
          error.contains('409') ||
          error.toLowerCase().contains('duplicado')) {
        context.push(
          '/patient/error/duplicate-email',
          extra: {
            'email': _emailController.text.trim(),
            'pending_invitation_code': widget.invitationCode,
            'clinic_name': widget.clinicName,
          },
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.isNotEmpty ? error : 'Error en el registro del paciente.'),
          backgroundColor: AppColors.errorRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final regState = ref.watch(patientRegistrationControllerProvider);
    final isDark = AppColors.isDark(context);
    final scaffoldBg = isDark ? AppColors.figmaDarkBg : AppColors.lightBg;
    final textPrimary = isDark ? AppColors.figmaDarkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary = isDark ? AppColors.figmaDarkTextSecondary : AppColors.lightTextSecondary;
    final inputBg = isDark ? AppColors.figmaDarkInput : Colors.white;
    final borderCol = isDark ? AppColors.figmaDarkBorder : AppColors.lightBorder;

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top Bar: < Volver (left) | DentiScan (right)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/');
                            }
                          },
                          icon: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 16,
                            color: textPrimary,
                          ),
                          label: Text(
                            'Volver',
                            style: TextStyle(
                              color: textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                        const Text(
                          'DentiScan',
                          style: TextStyle(
                            color: AppColors.primaryBlue,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),

                    // Title: Crear mi cuenta
                    Text(
                      'Crear mi cuenta',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Subtitle: Registro de Paciente
                    Text(
                      'Registro de Paciente · DentiScan',
                      style: TextStyle(
                        fontSize: 14,
                        color: textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (widget.clinicName != null || widget.invitationCode != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF0F2E22) : AppColors.successGreenLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark ? const Color(0xFF134E35) : AppColors.tealSuccess.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.verified, color: AppColors.tealSuccess, size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Vinculando con ${widget.clinicName ?? "Clínica Odontológica"}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? Colors.white : AppColors.lightTextPrimary,
                                    ),
                                  ),
                                  if (widget.invitationCode != null)
                                    Text(
                                      'Código de invitación: ${widget.invitationCode}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: isDark ? Colors.white70 : AppColors.lightTextSecondary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),

                    // Inline Error / Duplicity Banner (CA3)
                    if (regState.errorMessage != null &&
                        regState.errorMessage!.toLowerCase().contains('correo ya registrado'))
                      Container(
                        margin: const EdgeInsets.only(bottom: 20),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.errorRed.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.errorRed.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline_rounded,
                                color: AppColors.errorRed, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                regState.errorMessage!,
                                style: const TextStyle(
                                  color: AppColors.errorRed,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Field 1: Nombre (Obligatorio - Figma Node 1984:2816)
                    Text(
                      'Nombre',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const Key('p084_first_name_input'),
                      controller: _firstNameController,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Anthony',
                        hintStyle: TextStyle(
                          color: textSecondary.withValues(alpha: 0.6),
                        ),
                        filled: true,
                        fillColor: inputBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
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
                            color: AppColors.primaryBlue,
                            width: 1.5,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().length < 2) {
                          return 'Ingrese su nombre';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),

                    // Field 2: Apellido (Obligatorio - Figma Node 1984:2816)
                    Text(
                      'Apellido',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const Key('p084_last_name_input'),
                      controller: _lastNameController,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Loarte Matos',
                        hintStyle: TextStyle(
                          color: textSecondary.withValues(alpha: 0.6),
                        ),
                        filled: true,
                        fillColor: inputBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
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
                            color: AppColors.primaryBlue,
                            width: 1.5,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().length < 2) {
                          return 'Ingrese su apellido';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),

                    // Field 3: Correo electrónico
                    Text(
                      'Correo',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        hintText: 'anthony@example.com',
                        hintStyle: TextStyle(
                          color: textSecondary.withValues(alpha: 0.6),
                        ),
                        filled: true,
                        fillColor: inputBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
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
                            color: AppColors.primaryBlue,
                            width: 1.5,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || !value.contains('@')) {
                          return 'Ingrese un correo electrónico válido';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 18),

                    // Field 3: Teléfono
                    Text(
                      'Teléfono',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        hintText: '+51 987 654 321',
                        hintStyle: TextStyle(
                          color: textSecondary.withValues(alpha: 0.6),
                        ),
                        filled: true,
                        fillColor: inputBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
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
                            color: AppColors.primaryBlue,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Field 4: Contraseña
                    Text(
                      'Contraseña',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        hintText: '••••••••',
                        hintStyle: TextStyle(
                          color: textSecondary.withValues(alpha: 0.6),
                        ),
                        filled: true,
                        fillColor: inputBg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: textSecondary,
                          ),
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                        ),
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
                            color: AppColors.primaryBlue,
                            width: 1.5,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.length < 8) {
                          return 'La contraseña debe tener al menos 8 caracteres';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),

                    // Checkbox Consentimiento Informado (Ley N.° 29733)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            value: _consentAccepted,
                            activeColor: AppColors.tealSuccess,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            side: BorderSide(
                              color: borderCol,
                              width: 1.5,
                            ),
                            onChanged: (val) {
                              setState(() {
                                _consentAccepted = val ?? false;
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              setState(() {
                                _consentAccepted = !_consentAccepted;
                              });
                            },
                            child: Text.rich(
                              TextSpan(
                                text: 'Acepto los ',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: textPrimary,
                                  height: 1.4,
                                ),
                                children: [
                                  TextSpan(
                                    text:
                                        'términos y el tratamiento de mis datos personales (Ley N.° 29733).',
                                    style: const TextStyle(
                                      color: AppColors.primaryBlue,
                                      decoration: TextDecoration.underline,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    recognizer: TapGestureRecognizer()
                                      ..onTap = () {
                                        context.push('/patient/privacy-policy');
                                      },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    // CA2: Advertencia visible cuando omite aceptar consentimiento
                    if (!_consentAccepted) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.warningAmber.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.warningAmber.withValues(alpha: 0.3),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: AppColors.warningAmber,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Acepte el consentimiento informado para habilitar el registro.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.warningAmber,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // Action Button: Crear cuenta (CA1 & CA2)
                    // Deshabilitado visualmente y funcionalmente si no acepta consentimiento (P-084)
                    // Habilitado si acepta consentimiento (P-036)
                    SizedBox(
                      height: 50,
                      child: ElevatedButton(
                        onPressed: (_consentAccepted && !regState.isLoading)
                            ? _handleSubmit
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryBlue,
                          disabledBackgroundColor:
                              AppColors.primaryBlue.withValues(alpha: 0.35),
                          foregroundColor: Colors.white,
                          disabledForegroundColor: Colors.white.withValues(alpha: 0.7),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(25),
                          ),
                        ),
                        child: regState.isLoading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Crear cuenta',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Secondary Button: Ya tengo cuenta (Figma Node 1984:2816)
                    SizedBox(
                      height: 50,
                      child: TextButton(
                        onPressed: () {
                          context.push(
                            '/',
                            extra: {
                              'pending_invitation_code': widget.invitationCode,
                              'clinic_name': widget.clinicName,
                              'clinic_id': widget.clinicId,
                            },
                          );
                        },
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: AppColors.primaryBlue,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(25),
                            side: const BorderSide(
                              color: AppColors.primaryBlue,
                              width: 1.2,
                            ),
                          ),
                        ),
                        child: const Text(
                          'Ya tengo cuenta',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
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
