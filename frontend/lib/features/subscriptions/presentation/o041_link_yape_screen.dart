import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'controllers/subscription_controller.dart';
import 'o086_payment_unauthorized_screen.dart';
import '../data/subscription_repository.dart';

/// Pantalla O-041 · Vincular Yape (Node ID: 1984:55796)
/// Reproduce fielmente el diseño de Figma:
/// - Encabezado «Vincular Yape» con botón volver
/// - Bloque violeta «Autopago con Yape»
/// - Sección explicativa «¿Cómo obtengo mi Código de Aprobación?» con 3 pasos
/// - Campo de número de celular afiliado
/// - Campo de código de aprobación de seis dígitos
/// - Caja informativa de autorización segura (verde/menta)
/// - Botón principal «Validar y Vincular Yape»
/// - Estado de éxito (-> O-083) y rechazo (-> O-086) en modo DEMO explícito.
class O041LinkYapeScreen extends StatefulWidget {
  final Map<String, dynamic>? initialPlan;
  final bool isPatient;
  final String? patientName;
  final double? treatmentAmount;
  final String? planTitle;
  final bool isEditing;
  final Map<String, dynamic>? existingYape;
  final ValueChanged<Map<String, dynamic>>? onYapeLinked;

  const O041LinkYapeScreen({
    super.key,
    this.initialPlan,
    this.isPatient = false,
    this.patientName,
    this.treatmentAmount,
    this.planTitle,
    this.isEditing = false,
    this.existingYape,
    this.onYapeLinked,
  });

  @override
  State<O041LinkYapeScreen> createState() => _O041LinkYapeScreenState();
}

class _O041LinkYapeScreenState extends State<O041LinkYapeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _repository = SubscriptionRepository();
  late TextEditingController _phoneController;
  late TextEditingController _codeController;
  late String _attemptId;
  bool _isValidating = false;

  String _generateAttemptId() {
    final rand = Random().nextInt(999999).toString().padLeft(6, '0');
    return 'att_yape_${DateTime.now().millisecondsSinceEpoch}_$rand';
  }

  @override
  void initState() {
    super.initState();
    final initialPhone = widget.existingYape?['phone_number']?.toString();
    _phoneController = TextEditingController(text: initialPhone ?? '+51 987 654 321');
    _codeController = TextEditingController(text: widget.isEditing ? '123456' : '');
    _attemptId = _generateAttemptId();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _handleValidateAndLink() async {
    if (_isValidating) return;
    if (!_formKey.currentState!.validate()) return;

    final code = _codeController.text.trim();
    final phone = _phoneController.text.trim();

    setState(() => _isValidating = true);

    if (widget.isPatient) {
      await Future.delayed(const Duration(milliseconds: 700));
      if (!mounted) return;
      setState(() => _isValidating = false);

      // Código '000000' simula rechazo bancario -> O-086
      if (code == '000000') {
        final errorData = {
          'is_patient': true,
          'concept': widget.planTitle ?? 'Tratamiento Odontológico · Plan #TX-01',
          'amount_soles': (widget.treatmentAmount ?? 100.0).toStringAsFixed(2),
          'method': 'Yape ($phone)',
          'error_type': 'DECLINED',
          'response_code': 'HTTP 402 - DECLINED',
          'error_message': 'El código de aprobación de Yape ha expirado o es incorrecto (DECLINED).',
        };
        try {
          context.push('/patient/payments/unauthorized', extra: errorData);
        } catch (_) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => O086PaymentUnauthorizedScreen(data: errorData),
            ),
          );
        }
        return;
      }

      Map<String, dynamic> repoRes;
      if (widget.isEditing && widget.existingYape != null) {
        repoRes = await PatientPaymentRepository().editPaymentMethod(
          methodId: widget.existingYape?['id']?.toString() ?? '',
          isCard: false,
          phoneNumber: phone,
          approvalCode: code,
        );
      } else {
        repoRes = await PatientPaymentRepository().linkYape(
          phoneNumber: phone,
          approvalCode: code,
        );
      }

      if (repoRes['success'] != true) {
        final msg = repoRes['message']?.toString() ?? 'Error al vincular Yape.';
        if (!msg.contains('Ya tienes una cuenta Yape')) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
          return;
        }
      }

      final yapeData = {
        'phone_number': phone,
        'approval_code': code,
        'type': 'Autopago',
      };
      await PatientPaymentRepository.saveLinkedYapeLocally(yapeData);
      widget.onYapeLinked?.call(yapeData);

      if (!mounted) return;
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        try {
          context.go('/patient/dashboard');
        } catch (_) {}
      }
      return;
    }

    // Flujo de suscripción profesional (Odontólogo) -> Validación y confirmación real en Backend
    final plan = widget.initialPlan ?? {
      'name': 'Plan Profesional Mensual',
      'price_cents': 8900,
      'code': 'PRO_MONTHLY',
    };

    ProviderContainer? container;
    try {
      container = ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      container = null;
    }

    final authUser = container?.read(authControllerProvider).userData?['user'] as Map<String, dynamic>?;
    final prof = container?.read(authControllerProvider).userData?['professional'] as Map<String, dynamic>?;
    final firstName = (prof?['first_name'] ?? authUser?['first_name'] ?? '').toString().trim();
    final lastName = (prof?['last_name'] ?? authUser?['last_name'] ?? '').toString().trim();
    final fullName = '$firstName $lastName'.trim();
    final customerName = fullName.isNotEmpty ? fullName : 'Odontólogo Titular';
    final customerEmail = (authUser?['email'] ?? '').toString().trim();

    try {
      bool allowQaSandbox = false;
      if (!SubscriptionRepository.isDemoMode) {
        try {
          final cfg = await _repository.getPaymentConfig(force: true);
          allowQaSandbox = (cfg['qa_sandbox_enabled'] == true) || (cfg['real_payments_enabled'] == true);
        } catch (e) {
          // Si no es demo/test y falla leer config, continuar si gateway real está autorizado o propagar error de conexión
          if (!SubscriptionRepository.isRealGatewayAuthorized) {
            throw SubscriptionCheckoutException(
              message: 'No se pudo consultar la configuración de pagos del servidor. Verifica tu conexión.',
              errorType: 'NETWORK_ERROR',
              responseCodeLabel: 'ERROR DE CONEXIÓN',
            );
          }
        }
      }

      final request = <String, dynamic>{
        'plan_code': plan['code'] ?? 'PRO_MONTHLY',
        'customer_name': customerName,
        'customer_ruc_dni': '00000000',
        'payment_method': 'YAPE',
        'yape_phone': phone,
        'yape_approval_code': code,
        'attempt_id': _attemptId,
      };

      final result = await _repository.checkout(
        request,
        allowQaSandboxFromConfig: allowQaSandbox,
      );

      final subResult = result['subscription'] as Map<String, dynamic>?;
      final invoiceResult = result['invoice'] as Map<String, dynamic>?;
      final isConfirmedActive = subResult != null &&
          subResult['is_active'] == true &&
          subResult['is_read_only'] != true;

      if (isConfirmedActive) {
        final uid = subResult['user_id']?.toString() ?? authUser?['id']?.toString();
        SubscriptionRepository.saveLinkedYape(
          {
            'phone_number': phone,
            'type': 'Autopago',
          },
          dentistId: uid,
        );
        if (SubscriptionRepository.isDemoMode || result['is_demo'] == true) {
          SubscriptionRepository.setConfirmedPaidSubscription(true);
        }
        O005ClinicDashboardScreen.fromExpiredScreen = false;
        if (container != null) {
          container.read(subscriptionControllerProvider.notifier).setSubscriptionData(subResult, userId: uid);
        }
      } else if (subResult != null && container != null) {
        final uid = subResult['user_id']?.toString() ?? authUser?['id']?.toString();
        container.read(subscriptionControllerProvider.notifier).setSubscriptionData(subResult, userId: uid);
      }

      // Rotar attemptId solo tras terminar transacción no-network
      _attemptId = _generateAttemptId();

      if (!mounted) return;
      setState(() => _isValidating = false);

      final digits = phone.replaceAll(RegExp(r'\D'), '');
      final lastFour = digits.length >= 4 ? digits.substring(digits.length - 4) : '4321';

      context.push(
        '/settings/subscription/activated',
        extra: {
          'plan': plan,
          'method': 'Yape ($phone)',
          'card_last_four': lastFour,
          'customer_name': invoiceResult?['customer_name']?.toString() ?? customerName,
          if (customerEmail.isNotEmpty) 'customer_email': customerEmail,
          'checkout_result': result,
        },
      );
    } on UnsupportedError catch (e) {
      _attemptId = _generateAttemptId();
      if (!mounted) return;
      setState(() => _isValidating = false);
      context.push(
        '/settings/subscription/unauthorized',
        extra: {
          'plan': plan,
          'method': 'Yape ($phone)',
          'error_type': 'POLICY_BLOCKED',
          'response_code': 'BLOQUEO POLÍTICA PO',
          'error_message': e.message ?? e.toString(),
        },
      );
    } on SubscriptionCheckoutException catch (e) {
      if (e.errorType != 'NETWORK_ERROR') {
        _attemptId = _generateAttemptId();
      }
      if (!mounted) return;
      setState(() => _isValidating = false);
      context.push(
        '/settings/subscription/unauthorized',
        extra: {
          'plan': plan,
          'method': 'Yape ($phone)',
          'error_type': e.errorType,
          'response_code': e.responseCodeLabel,
          'error_message': e.message,
        },
      );
    } catch (e) {
      _attemptId = _generateAttemptId();
      if (!mounted) return;
      setState(() => _isValidating = false);
      context.push(
        '/settings/subscription/unauthorized',
        extra: {
          'plan': plan,
          'method': 'Yape ($phone)',
          'error_type': 'GATEWAY_UNAVAILABLE',
          'response_code': 'ERROR EN PASARELA',
          'error_message': e.toString().replaceFirst('Exception: ', ''),
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    const yapePurple = Color(0xFF732282);
    const yapeCardBg = Color(0xFF631872);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final plan = widget.initialPlan ?? {
      'name': 'Plan Profesional Mensual',
      'price_cents': 8900,
    };

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 70,
        leading: Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Center(
            child: InkWell(
              key: const Key('yape_back_button'),
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  context.pushReplacement('/settings/subscription/checkout', extra: plan);
                }
              },
              child: Container(
                key: const Key('p025_back_button'),
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark ? AppColors.figmaDarkCard : Colors.white,
                  border: Border.all(color: borderColor),
                ),
                child: Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
              ),
            ),
          ),
        ),
        title: Text(
          widget.isEditing ? 'Editar Yape' : 'Vincular Yape',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Bloque superior «Autopago con Yape» (Figma O-041)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                decoration: BoxDecoration(
                  color: yapeCardBg,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: yapePurple.withValues(alpha: 0.25),
                      blurRadius: 16,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: const Color(0xFF00D1B2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.phone_android_rounded,
                          color: Colors.white,
                          size: 32,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Autopago con Yape',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ¿Cómo obtengo mi Código de Aprobación?
              Text(
                '¿Cómo obtengo mi Código de Aprobación?',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 12),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.figmaDarkCard : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    _buildStep('1', 'Abre tu aplicación Yape en tu celular.', isDark: isDark),
                    Divider(height: 18, color: borderColor),
                    _buildStep('2', 'Ve al Menú principal (las tres rayas arriba a la izquierda).', isDark: isDark),
                    Divider(height: 18, color: borderColor),
                    _buildStep('3', 'Toca en "Código de aprobación" y cópialo. Es un código de 6 dígitos válido por 2 minutos.', isDark: isDark),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Número de celular afiliado
              Text(
                'TU CELULAR AFILIADO A YAPE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: textMuted,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.figmaDarkCard : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: TextFormField(
                  key: const Key('yape_phone_input'),
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: textDark,
                  ),
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.phone_outlined, size: 20, color: textMuted),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) return 'Ingrese su celular afiliado';
                    return null;
                  },
                ),
              ),
              const SizedBox(height: 20),

              // Código de aprobación (6 dígitos)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'CÓDIGO DE APROBACIÓN (6 DÍGITOS)',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDark ? const Color(0xFFE879F9) : yapePurple,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'DEMO: 000000 rechaza',
                    style: TextStyle(fontSize: 10, color: textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.figmaDarkCard : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: (isDark ? const Color(0xFFE879F9) : yapePurple).withValues(alpha: isDark ? 0.8 : 0.5)),
                ),
                child: TextFormField(
                  key: const Key('yape_approval_code_input'),
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 8,
                    color: isDark ? const Color(0xFFE879F9) : yapePurple,
                  ),
                  decoration: InputDecoration(
                    hintText: '000000',
                    hintStyle: TextStyle(
                      fontSize: 22,
                      letterSpacing: 8,
                      color: isDark ? AppColors.figmaDarkTextMuted : const Color(0xFFCBD5E1),
                    ),
                    counterText: '',
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().length != 6) {
                      return 'Ingrese los 6 dígitos del código de aprobación';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(height: 24),

              // Mensaje de autorización segura (Figma O-041)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF052E16) : const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: isDark ? const Color(0xFF166534) : const Color(0xFFBBF7D0)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.verified_user_outlined, color: isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Al vincular, autorizas a DentiScan a realizar cargos automáticos de tus suscripciones de tratamiento dental de forma segura.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),

              // Botón «Validar y Vincular Yape»
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  key: const Key('validate_and_link_yape_button'),
                  onPressed: _isValidating ? null : _handleValidateAndLink,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: yapePurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: KeyedSubtree(
                    key: const Key('p025_save_yape_button'),
                    child: _isValidating
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Text(
                            widget.isEditing ? 'Guardar Cambios' : 'Validar y Vincular Yape',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  SubscriptionRepository.isDemoMode
                      ? 'Modo DEMO · Simulación de validación Yape sin cargos reales'
                      : 'Validación verificada en Backend QA · Entorno sin cargos reales',
                  style: TextStyle(fontSize: 11, color: textMuted),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep(String number, String text, {bool isDark = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isDark ? AppColors.figmaDarkCardElevated : const Color(0xFFF1F5F9),
            border: Border.all(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFCBD5E1)),
          ),
          child: Center(
            child: Text(
              number,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF475569),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF334155),
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
