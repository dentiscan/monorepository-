import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import '../data/subscription_repository.dart';

class O042AddCardScreen extends StatefulWidget {
  final Map<String, dynamic>? initialPlan;

  const O042AddCardScreen({super.key, this.initialPlan});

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

  bool _isSavingCard = false;
  bool _saveForFuture = true;

  @override
  void initState() {
    super.initState();
    _cardNumberController = TextEditingController(text: '4111 1111 1111 4242');
    _cardHolderController = TextEditingController(text: 'Dr. agustin Paredes');
    _expiryController = TextEditingController(text: '12/28');
    _cvvController = TextEditingController(text: '123');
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

    final plan = widget.initialPlan ?? {
      'code': 'PRO_MONTHLY',
      'name': 'Plan Profesional Mensual',
      'price_cents': 8900,
    };

    final request = {
      'plan_code': plan['code'] ?? 'PRO_MONTHLY',
      'customer_name': _cardHolderController.text.trim(),
      'customer_ruc_dni': '20608976543',
      'payment_method': 'TARJETA',
      'card_number': cleanCardNumber,
      'card_holder': _cardHolderController.text.trim(),
      'card_exp_month': expMonth,
      'card_exp_year': expYear,
      'card_cvv': _cvvController.text.trim(),
    };

    try {
      final result = await _repository.checkout(request);

      SubscriptionRepository.saveLinkedCard({
        'last_four': cleanCardNumber.length >= 4 ? cleanCardNumber.substring(cleanCardNumber.length - 4) : '4242',
        'holder': _cardHolderController.text.trim(),
        'brand': 'VISA',
      });

      if (!mounted) return;
      setState(() => _isSavingCard = false);

      SubscriptionRepository.saveLinkedCard({
        'brand': 'Visa',
        'last_four': cleanCardNumber.length >= 4 ? cleanCardNumber.substring(cleanCardNumber.length - 4) : '4242',
        'holder': _cardHolderController.text.trim().isEmpty ? 'Dr. Valentin Paredes' : _cardHolderController.text.trim(),
        'expiry': _expiryController.text.trim(),
      });
      SubscriptionRepository.setConfirmedPaidSubscription(true);

      // Si el pago sale bien -> ir a Suscripción activada (O-083)
      context.push('/settings/subscription/activated', extra: {
        'plan': plan,
        'checkout_result': result,
        'card_last_four': cleanCardNumber.length >= 4 ? cleanCardNumber.substring(cleanCardNumber.length - 4) : '4242',
        'payment_method': 'TARJETA',
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSavingCard = false);

      String displayError = 'La entidad bancaria rechazó la transacción. Por favor verifique el saldo, habilite compras por internet o intente con otra tarjeta.';
      if (e is DioException && e.response?.data != null) {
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
        'method': 'TARJETA',
        'error_message': displayError,
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const primaryTeal = Color(0xFF0D9488);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 100,
        leading: TextButton.icon(
          key: const Key('add_card_back_button'),
          onPressed: () => context.pop(),
          icon: const Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
          label: const Text(
            'Volver',
            style: TextStyle(
              color: textDark,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        title: const Text(
          'Agregar Tarjeta',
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
                        Column(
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
                                  : 'NOMBRE APELLIDO',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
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

              const Text(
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
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: _inputDecoration(
                  label: 'Número de tarjeta',
                  hint: '4111 1111 1111 4242',
                  prefixIcon: Icons.credit_card_outlined,
                  helperText: 'Para simular rechazo bancario use terminación 0002',
                ),
                validator: (val) {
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
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => setState(() {}),
                decoration: _inputDecoration(
                  label: 'Nombre en la tarjeta',
                  hint: 'Dr. agustin Paredes',
                  prefixIcon: Icons.person_outline,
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
                      keyboardType: TextInputType.datetime,
                      onChanged: (_) => setState(() {}),
                      decoration: _inputDecoration(
                        label: 'Vencimiento',
                        hint: 'MM/AA',
                        prefixIcon: Icons.calendar_today_outlined,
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
                      keyboardType: TextInputType.number,
                      obscureText: true,
                      maxLength: 4,
                      decoration: _inputDecoration(
                        label: 'CVV',
                        hint: '123',
                        prefixIcon: Icons.lock_outline,
                        counterText: '',
                      ),
                      validator: (val) {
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
                title: const Text(
                  'Guardar tarjeta para futuras renovaciones mensuales',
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
                  label: Text(
                    _isSavingCard ? 'Procesando pago...' : 'Vincular Tarjeta y Pagar S/ 89.00',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      letterSpacing: 0.2,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A), // Dark navy Figma
                    foregroundColor: Colors.white,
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
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helperText,
      counterText: counterText,
      prefixIcon: Icon(prefixIcon, color: const Color(0xFF64748B), size: 20),
      filled: true,
      fillColor: Colors.white,
      labelStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF0D9488), width: 1.5),
      ),
    );
  }
}
