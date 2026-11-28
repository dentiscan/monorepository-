import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/storage/token_storage.dart';
import 'package:frontend/features/auth/presentation/controllers/auth_controller.dart';
import 'package:frontend/features/dashboard/presentation/screens/o005_clinic_dashboard_screen.dart';
import 'package:frontend/features/finances/data/patient_payment_repository.dart';
import 'controllers/subscription_controller.dart';
import 'o086_payment_unauthorized_screen.dart';
import '../data/subscription_repository.dart';

class O042AddCardScreen extends StatefulWidget {
  final Map<String, dynamic>? initialPlan;
  final bool isPatient;
  final String? patientName;
  final double? treatmentAmount;
  final String? planTitle;
  final bool isEditing;
  final Map<String, dynamic>? existingCard;
  final ValueChanged<Map<String, dynamic>>? onCardLinked;

  const O042AddCardScreen({
    super.key,
    this.initialPlan,
    this.isPatient = false,
    this.patientName,
    this.treatmentAmount,
    this.planTitle,
    this.isEditing = false,
    this.existingCard,
    this.onCardLinked,
  });

  @override
  State<O042AddCardScreen> createState() => _O042AddCardScreenState();
}

class _O042AddCardScreenState extends State<O042AddCardScreen> {
  final _formKey = GlobalKey<FormState>();
  final _repository = SubscriptionRepository();

  late TextEditingController _cardNumberController;
  late TextEditingController _cardHolderController;
  late TextEditingController _expiryController;
  late TextEditingController _cvvController;

  late String _attemptId;
  bool _isSavingCard = false;
  bool _saveForFuture = true;

  String _generateAttemptId() {
    final rand = Random().nextInt(999999).toString().padLeft(6, '0');
    return 'att_card_${DateTime.now().millisecondsSinceEpoch}_$rand';
  }

  @override
  void initState() {
    super.initState();
    _attemptId = _generateAttemptId();
    final initialCard = widget.existingCard;
    if (widget.isPatient) {
      if (initialCard != null) {
        _cardNumberController = TextEditingController(
          text: initialCard['last_four'] != null ? '•••• •••• •••• ${initialCard['last_four']}' : '4111 1111 1111 4242',
        );
        _cardHolderController = TextEditingController(
          text: initialCard['holder']?.toString() ?? widget.patientName ?? 'Carlos Mendoza Prado',
        );
        final expMonth = initialCard['exp_month']?.toString() ?? '12';
        final expYear = initialCard['exp_year']?.toString() ?? '28';
        _expiryController = TextEditingController(text: '$expMonth/$expYear');
        _cvvController = TextEditingController(text: '123');
      } else {
        _cardNumberController = TextEditingController(text: '4111 1111 1111 4242');
        _cardHolderController = TextEditingController(text: widget.patientName ?? 'Carlos Mendoza Prado');
        _expiryController = TextEditingController(text: '12/28');
        _cvvController = TextEditingController(text: '123');
        _loadDefaultPatientName();
      }
    } else {
      _cardNumberController = TextEditingController(
        text: _repository.isDemoOrTest ? '4111 1111 1111 4242' : '',
      );
      _cardHolderController = TextEditingController(
        text: _repository.isDemoOrTest ? 'Dr. Valentin Paredes' : '',
      );
      _expiryController = TextEditingController(text: '12/28');
      _cvvController = TextEditingController(text: '123');
      if (!_repository.isDemoOrTest) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadDefaultDentistName());
      }
    }
  }

  void _loadDefaultDentistName() {
    if (!mounted || widget.isPatient) return;
    try {
      final container = ProviderScope.containerOf(context, listen: false);
      final userData = container.read(authControllerProvider).userData;
      final prof = userData?['professional'] as Map<String, dynamic>?;
      final user = userData?['user'] as Map<String, dynamic>?;
      final first = (prof?['first_name'] ?? user?['first_name'] ?? '').toString().trim();
      final last = (prof?['last_name'] ?? user?['last_name'] ?? '').toString().trim();
      final full = '$first $last'.trim();
      if (full.isNotEmpty && _cardHolderController.text.trim().isEmpty) {
        setState(() {
          _cardHolderController.text = full;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadDefaultPatientName() async {
    if (!widget.isPatient) return;
    if (widget.isEditing && widget.existingCard != null) return;
    try {
      final details = await TokenStorage().getPatientDetailsLocal();
      if (details['name'] != null && details['name'].toString().isNotEmpty) {
        if (mounted && (_cardHolderController.text.isEmpty || _cardHolderController.text == 'Carlos Mendoza Prado')) {
          setState(() {
            _cardHolderController.text = details['name'].toString();
          });
        }
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _cardNumberController.dispose();
    _cardHolderController.dispose();
    _expiryController.dispose();
    _cvvController.dispose();
    super.dispose();
  }

  Future<void> _handleLinkCard() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSavingCard = true);

    final cleanCardNumber = _cardNumberController.text.replaceAll(' ', '').trim();
    final parts = _expiryController.text.trim().split('/');
    final expMonth = parts.isNotEmpty ? parts[0] : '12';
    final expYear = parts.length > 1 ? (parts[1].length == 2 ? '20${parts[1]}' : parts[1]) : '2028';

    if (widget.isPatient) {
      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;

      final isDeclined = cleanCardNumber.endsWith('0002') ||
          _cardHolderController.text.toLowerCase().contains('declined') ||
          PatientPaymentRepository.mockShouldRejectPayment;

      if (isDeclined) {
        setState(() => _isSavingCard = false);
        final last4 = cleanCardNumber.length >= 4 ? cleanCardNumber.substring(cleanCardNumber.length - 4) : '0002';
        final errorData = {
          'is_patient': true,
          'concept': widget.planTitle ?? 'Tratamiento Odontológico · Plan #TX-01',
          'amount_soles': (widget.treatmentAmount ?? 100.0).toStringAsFixed(2),
          'method': 'Tarjeta (•••• $last4)',
          'error_message': 'La entidad bancaria rechazó la tarjeta (0002 - DECLINED). Por favor verifique el saldo o intente con otra tarjeta.',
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

      final holderName = _cardHolderController.text.trim().isEmpty ? (widget.patientName ?? 'Carlos Mendoza Prado') : _cardHolderController.text.trim();

      Map<String, dynamic> repoRes;
      if (widget.isEditing && widget.existingCard != null) {
        repoRes = await PatientPaymentRepository().editPaymentMethod(
          methodId: widget.existingCard?['id']?.toString() ?? '',
          isCard: true,
          cardHolder: holderName,
          expMonth: expMonth,
          expYear: expYear,
        );
      } else {
        repoRes = await PatientPaymentRepository().addCard(
          cardHolder: holderName,
          cardNumber: cleanCardNumber,
          expMonth: expMonth,
          expYear: expYear,
          cvv: _cvvController.text.trim().isEmpty ? '123' : _cvvController.text.trim(),
        );
      }

      if (repoRes['success'] != true) {
        final msg = repoRes['message']?.toString() ?? 'Error al vincular tarjeta.';
        if (!msg.contains('Ya tienes una tarjeta')) {
          if (!mounted) return;
          setState(() => _isSavingCard = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
          return;
        }
      }

      final last4 = cleanCardNumber.length >= 4 ? cleanCardNumber.substring(cleanCardNumber.length - 4) : '4242';
      final cardData = {
        'brand': 'Visa',
        'last_four': last4,
        'holder': holderName,
        'exp_month': expMonth,
        'exp_year': expYear,
      };

      await PatientPaymentRepository.saveLinkedCardLocally(cardData);
      widget.onCardLinked?.call(cardData);

      if (!mounted) return;
      setState(() => _isSavingCard = false);
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        try {
          context.go('/patient/dashboard');
        } catch (_) {}
      }
      return;
    }

    final plan = widget.initialPlan ?? {
      'code': 'PRO_MONTHLY',
      'name': 'Plan Profesional Mensual',
      'price_cents': 8900,
    };

    ProviderContainer? container;
    try {
      container = ProviderScope.containerOf(context, listen: false);
    } catch (_) {
      container = null;
    }

    final authUser = container?.read(authControllerProvider).userData?['user'] as Map<String, dynamic>?;
    final prof = container?.read(authControllerProvider).userData?['professional'] as Map<String, dynamic>?;
    final fullAuthName = '${prof?['first_name'] ?? authUser?['first_name'] ?? ''} ${prof?['last_name'] ?? authUser?['last_name'] ?? ''}'.trim();
    final holderName = _cardHolderController.text.trim().isNotEmpty
        ? _cardHolderController.text.trim()
        : (fullAuthName.isNotEmpty ? fullAuthName : 'Odontólogo Titular');
    final authEmail = (authUser?['email'] ?? '').toString().trim();
    final lastFour = cleanCardNumber.length >= 4 ? cleanCardNumber.substring(cleanCardNumber.length - 4) : '4242';
    final detectedBrand = cleanCardNumber.startsWith('5') ? 'MASTERCARD' : 'VISA';

    try {
      bool allowQaSandbox = false;
      String mpPublicKey = '';
      if (!SubscriptionRepository.isDemoMode) {
        try {
          final cfg = await _repository.getPaymentConfig(force: true);
          allowQaSandbox = (cfg['qa_sandbox_enabled'] == true) || (cfg['real_payments_enabled'] == true);
          mpPublicKey = cfg['mercadopago_public_key']?.toString() ?? '';
        } catch (_) {
          if (!SubscriptionRepository.isRealGatewayAuthorized) {
            throw SubscriptionCheckoutException(
              message: 'No se pudo consultar la configuración de pasarela del servidor.',
              errorType: 'NETWORK_ERROR',
              responseCodeLabel: 'ERROR DE CONEXIÓN',
            );
          }
        }
      }

      final request = {
        'plan_code': plan['code'] ?? 'PRO_MONTHLY',
        'customer_name': holderName,
        'customer_ruc_dni': '00000000', // Documento QA sin validez tributaria
        'payment_method': 'TARJETA',
        'card_number': cleanCardNumber,
        'card_holder': holderName,
        'card_exp_month': expMonth,
        'card_exp_year': expYear,
        'card_cvv': _cvvController.text.trim(),
        'last_four': lastFour,
        'brand': detectedBrand,
        'attempt_id': _attemptId,
        if (mpPublicKey.isNotEmpty) 'mercadopago_public_key': mpPublicKey,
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
        SubscriptionRepository.saveLinkedCard(
          {
            'brand': detectedBrand == 'MASTERCARD' ? 'Mastercard' : 'Visa',
            'last_four': lastFour,
            'holder': holderName,
            'expiry': _expiryController.text.trim(),
          },
          dentistId: uid,
        );
        if (SubscriptionRepository.isDemoMode || result['is_demo'] == true) {
          SubscriptionRepository.setConfirmedPaidSubscription(true);
        }
        O005ClinicDashboardScreen.fromExpiredScreen = false;
        container?.read(subscriptionControllerProvider.notifier).setSubscriptionData(subResult, userId: uid);
      } else if (subResult != null) {
        final uid = subResult['user_id']?.toString() ?? authUser?['id']?.toString();
        container?.read(subscriptionControllerProvider.notifier).setSubscriptionData(subResult, userId: uid);
      }

      _attemptId = _generateAttemptId();

      if (!mounted) return;
      setState(() => _isSavingCard = false);

      // Navegar a O-083 (que distingue Activa vs Pago pendiente de confirmación)
      context.push('/settings/subscription/activated', extra: {
        'plan': plan,
        'checkout_result': result,
        'card_last_four': lastFour,
        'payment_method': 'TARJETA',
        'customer_name': invoiceResult?['customer_name']?.toString() ?? holderName,
        if (authEmail.isNotEmpty) 'customer_email': authEmail,
      });
    } on UnsupportedError catch (e) {
      _attemptId = _generateAttemptId();
      if (!mounted) return;
      setState(() => _isSavingCard = false);
      context.push('/settings/subscription/unauthorized', extra: {
        'plan': plan,
        'method': 'TARJETA ($detectedBrand •••• $lastFour)',
        'error_type': 'POLICY_BLOCKED',
        'response_code': 'BLOQUEO POLÍTICA PO',
        'error_message': e.message ?? e.toString(),
      });
    } on SubscriptionCheckoutException catch (e) {
      if (e.errorType != 'NETWORK_ERROR') {
        _attemptId = _generateAttemptId();
      }
      if (!mounted) return;
      setState(() => _isSavingCard = false);
      context.push('/settings/subscription/unauthorized', extra: {
        'plan': plan,
        'method': 'TARJETA ($detectedBrand •••• $lastFour)',
        'error_type': e.errorType,
        'response_code': e.responseCodeLabel,
        'error_message': e.message,
      });
    } catch (e) {
      _attemptId = _generateAttemptId();
      if (!mounted) return;
      setState(() => _isSavingCard = false);

      String displayError = 'La entidad bancaria rechazó la transacción. Por favor verifique el saldo o intente con otra tarjeta.';
      String errorType = 'DECLINED';
      String responseCode = 'HTTP 402 - DECLINED';
      if (e is DioException && e.response?.data != null) {
        final code = e.response?.statusCode;
        responseCode = code != null ? 'HTTP $code' : responseCode;
        if (code == 403) errorType = 'POLICY_BLOCKED';
        if (code == 503) errorType = 'GATEWAY_UNAVAILABLE';
        final resData = e.response!.data;
        if (resData is Map && resData['detail'] != null) {
          displayError = resData['detail'].toString();
        }
      } else {
        displayError = e.toString().replaceFirst('Exception: ', '');
      }

      // Si el pago falla -> ir a Pago no autorizado / Pago de membresía (O-086)
      context.push('/settings/subscription/unauthorized', extra: {
        'plan': plan,
        'method': 'TARJETA ($detectedBrand •••• $lastFour)',
        'error_type': errorType,
        'response_code': responseCode,
        'error_message': displayError,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final primaryTeal = isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 100,
        leading: TextButton.icon(
          key: const Key('add_card_back_button'),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              try {
                context.pop();
              } catch (_) {}
            }
          },
          icon: Icon(Icons.arrow_back_ios_new, size: 14, color: textDark, key: const Key('p026_back_button')),
          label: Text(
            'Volver',
            style: TextStyle(
              color: textDark,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        title: Text(
          widget.isEditing ? 'Editar Tarjeta' : 'Agregar Tarjeta',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Previsualización interactiva de tarjeta de crédito
              Container(
                width: double.infinity,
                height: 200,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF0D9488)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.25),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        Icon(Icons.contactless, color: Colors.white70, size: 28),
                        Text(
                          'VISA',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      _cardNumberController.text.isNotEmpty
                          ? _cardNumberController.text
                          : '•••• •••• •••• ••••',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2.5,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'TITULAR',
                                style: TextStyle(color: Colors.white60, fontSize: 10, letterSpacing: 1),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _cardHolderController.text.isNotEmpty
                                    ? _cardHolderController.text.toUpperCase()
                                    : (widget.isPatient ? (widget.patientName?.toUpperCase() ?? 'CARLOS MENDOZA PRADO') : 'NOMBRE APELLIDO'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'VENCE',
                              style: TextStyle(color: Colors.white60, fontSize: 10, letterSpacing: 1),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _expiryController.text.isNotEmpty ? _expiryController.text : 'MM/AA',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 28),

              Text(
                'DATOS DE LA TARJETA',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: textMuted,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 14),

              // Campo Número de tarjeta
              TextFormField(
                key: const Key('card_number_input'),
                controller: _cardNumberController,
                readOnly: widget.isEditing,
                style: TextStyle(color: textDark, fontSize: 14),
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: _inputDecoration(
                  label: 'Número de tarjeta',
                  hint: '4111 1111 1111 4242',
                  prefixIcon: Icons.credit_card_outlined,
                  helperText: widget.isEditing
                      ? 'Por seguridad PCI-DSS, el número de tarjeta no es editable'
                      : 'Para simular rechazo bancario use terminación 0002',
                  isDark: isDark,
                  borderColor: borderColor,
                  primaryTeal: primaryTeal,
                ),
                validator: (val) {
                  if (widget.isEditing) return null;
                  if (val == null || val.trim().isEmpty) return 'Ingrese el número de tarjeta';
                  if (val.replaceAll(' ', '').length < 13) return 'Número de tarjeta incompleto';
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Campo Nombre en la tarjeta
              TextFormField(
                key: const Key('card_holder_input'),
                controller: _cardHolderController,
                style: TextStyle(color: textDark, fontSize: 14),
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() {}),
                decoration: _inputDecoration(
                  label: 'Nombre en la tarjeta',
                  hint: 'Nombre del titular',
                  prefixIcon: Icons.person_outline,
                  isDark: isDark,
                  borderColor: borderColor,
                  primaryTeal: primaryTeal,
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Ingrese el nombre del titular';
                  return null;
                },
              ),
              const SizedBox(height: 16),

              // Row Vencimiento y CVV
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('card_expiry_input'),
                      controller: _expiryController,
                      style: TextStyle(color: textDark, fontSize: 14),
                      keyboardType: TextInputType.datetime,
                      onChanged: (_) => setState(() {}),
                      decoration: _inputDecoration(
                        label: 'Vencimiento',
                        hint: 'MM/AA',
                        prefixIcon: Icons.calendar_today_outlined,
                        isDark: isDark,
                        borderColor: borderColor,
                        primaryTeal: primaryTeal,
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Requerido';
                        if (!val.contains('/')) return 'Formato MM/AA';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: TextFormField(
                      key: const Key('card_cvv_input'),
                      controller: _cvvController,
                      readOnly: widget.isEditing,
                      style: TextStyle(color: textDark, fontSize: 14),
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 4,
                      decoration: _inputDecoration(
                        label: 'CVV',
                        hint: '123',
                        prefixIcon: Icons.lock_outline,
                        counterText: '',
                        isDark: isDark,
                        borderColor: borderColor,
                        primaryTeal: primaryTeal,
                      ),
                      validator: (val) {
                        if (widget.isEditing) return null;
                        if (val == null || val.trim().isEmpty) return 'Requerido';
                        if (val.length < 3) return '3-4 dígitos';
                        return null;
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Checkbox Guardar para futuras renovaciones
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _saveForFuture,
                activeColor: primaryTeal,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  widget.isPatient
                      ? 'Guardar tarjeta para pagos del tratamiento'
                      : 'Guardar tarjeta para futuras renovaciones mensuales',
                  style: TextStyle(fontSize: 13, color: textDark),
                ),
                onChanged: (val) => setState(() => _saveForFuture = val ?? true),
              ),

              const SizedBox(height: 24),

              // Botón "Vincular Tarjeta"
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  key: const Key('link_card_button'),
                  onPressed: _isSavingCard ? null : _handleLinkCard,
                  icon: _isSavingCard
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.link_rounded, size: 22),
                  label: KeyedSubtree(
                    key: const Key('p026_save_card_button'),
                    child: Text(
                      _isSavingCard
                          ? 'Procesando pago...'
                          : (widget.isPatient
                              ? (widget.isEditing ? 'Guardar Cambios' : 'Guardar y Vincular Tarjeta')
                              : 'Vincular Tarjeta y Pagar S/ ${(((widget.initialPlan?['price_cents'] as num?)?.toInt() ?? 8900) / 100.0).toStringAsFixed(2)}'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark ? AppColors.figmaDarkCardElevated : const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                    side: isDark ? const BorderSide(color: AppColors.figmaDarkBorder) : BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    required String hint,
    required IconData prefixIcon,
    String? helperText,
    String? counterText,
    bool isDark = false,
    Color borderColor = const Color(0xFFE2E8F0),
    Color primaryTeal = const Color(0xFF0D9488),
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helperText,
      counterText: counterText,
      prefixIcon: Icon(prefixIcon, color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B), size: 20),
      filled: true,
      fillColor: isDark ? AppColors.figmaDarkCard : Colors.white,
      labelStyle: TextStyle(color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B), fontSize: 14),
      hintStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF94A3B8), fontSize: 14),
      helperStyle: TextStyle(color: isDark ? AppColors.figmaDarkMutedText : const Color(0xFF64748B), fontSize: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: primaryTeal, width: 1.5),
      ),
    );
  }
}
