import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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

  const O041LinkYapeScreen({super.key, this.initialPlan});

  @override
  State<O041LinkYapeScreen> createState() => _O041LinkYapeScreenState();
}

class _O041LinkYapeScreenState extends State<O041LinkYapeScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _phoneController;
  late TextEditingController _codeController;
  bool _isValidating = false;

  @override
  void initState() {
    super.initState();
    _phoneController = TextEditingController(text: '+51 987 654 321');
    _codeController = TextEditingController();
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _handleValidateAndLink() async {
    if (!_formKey.currentState!.validate()) return;

    final code = _codeController.text.trim();
    final phone = _phoneController.text.trim();
    final plan = widget.initialPlan ?? {
      'name': 'Plan Profesional Mensual',
      'price_cents': 8900,
      'code': 'PRO_MONTHLY',
    };

    setState(() => _isValidating = true);

    // Simulación controlada DEMO según requisitos de QA
    await Future.delayed(const Duration(milliseconds: 700));

    if (!mounted) return;
    setState(() => _isValidating = false);

    // Código '000000' simula rechazo bancario -> O-086
    if (code == '000000') {
      context.push(
        '/settings/subscription/unauthorized',
        extra: {
          'plan': plan,
          'method': 'Yape ($phone)',
          'error_message': 'El código de aprobación de Yape ha expirado o es incorrecto (DECLINED).',
        },
      );
      return;
    }

    // Código válido -> Guarda vinculación demo y navega a O-083
    SubscriptionRepository.saveLinkedYape({
      'phone_number': phone,
      'approval_code': code,
      'type': 'Autopago',
    });
    SubscriptionRepository.setConfirmedPaidSubscription(true);

    final invoiceNum = 'FAC-2026-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

    context.push(
      '/settings/subscription/activated',
      extra: {
        'plan': plan,
        'method': 'Yape ($phone)',
        'card_last_four': phone.length >= 4 ? phone.substring(phone.length - 4) : '4321',
        'checkout_result': {
          'invoice_number': invoiceNum,
          'amount_soles': '89.00',
        },
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const yapePurple = Color(0xFF732282);
    const yapeCardBg = Color(0xFF631872);
    const borderColor = Color(0xFFE2E8F0);

    final plan = widget.initialPlan ?? {
      'name': 'Plan Profesional Mensual',
      'price_cents': 8900,
    };

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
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
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  border: Border.all(color: borderColor),
                ),
                child: const Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
              ),
            ),
          ),
        ),
        title: const Text(
          'Vincular Yape',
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
              const Text(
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
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    _buildStep('1', 'Abre tu aplicación Yape en tu celular.'),
                    const Divider(height: 18, color: Color(0xFFF1F5F9)),
                    _buildStep('2', 'Ve al Menú principal (las tres rayas arriba a la izquierda).'),
                    const Divider(height: 18, color: Color(0xFFF1F5F9)),
                    _buildStep('3', 'Toca en "Código de aprobación" y cópialo. Es un código de 6 dígitos válido por 2 minutos.'),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Número de celular afiliado
              const Text(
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
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: TextFormField(
                  key: const Key('yape_phone_input'),
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: textDark,
                  ),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.phone_outlined, size: 20, color: textMuted),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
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
                children: const [
                  Text(
                    'CÓDIGO DE APROBACIÓN (6 DÍGITOS)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: yapePurple,
                      letterSpacing: 0.6,
                    ),
                  ),
                  Text(
                    'DEMO: 000000 rechaza',
                    style: TextStyle(fontSize: 10, color: textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: yapePurple.withValues(alpha: 0.5)),
                ),
                child: TextFormField(
                  key: const Key('yape_approval_code_input'),
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 8,
                    color: yapePurple,
                  ),
                  decoration: const InputDecoration(
                    hintText: '000000',
                    hintStyle: TextStyle(
                      fontSize: 22,
                      letterSpacing: 8,
                      color: Color(0xFFCBD5E1),
                    ),
                    counterText: '',
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 14),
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
                  color: const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBBF7D0)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Icon(Icons.verified_user_outlined, color: Color(0xFF16A34A), size: 20),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Al vincular, autorizas a DentiScan a realizar cargos automáticos de tus suscripciones de tratamiento dental de forma segura.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF15803D),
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
                  child: _isValidating
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : const Text(
                          'Validar y Vincular Yape',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  'Modo DEMO · Simulación de validación Yape sin cargos reales',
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

  Widget _buildStep(String number, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFFF1F5F9),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Center(
            child: Text(
              number,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFF475569),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF334155),
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
