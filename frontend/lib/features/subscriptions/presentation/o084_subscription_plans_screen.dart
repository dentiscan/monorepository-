import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../data/subscription_repository.dart';

class O084SubscriptionPlansScreen extends StatefulWidget {
  const O084SubscriptionPlansScreen({super.key});

  @override
  State<O084SubscriptionPlansScreen> createState() => _O084SubscriptionPlansScreenState();
}

class _O084SubscriptionPlansScreenState extends State<O084SubscriptionPlansScreen> {
  final _repository = SubscriptionRepository();
  Map<String, dynamic>? _professionalPlan;
  bool _isLoading = true;
  bool _isSubscriptionActive = true;

  @override
  void initState() {
    super.initState();
    _fetchPlans();
  }

  Future<void> _fetchPlans() async {
    setState(() {
      _isLoading = true;
    });

    bool active = SubscriptionRepository.isSubscriptionActive();
    try {
      final sub = await _repository.getStatus();
      final status = (sub['status'] ?? '').toString().toUpperCase();
      final isCancelled = sub['is_cancelled'] == true || status == 'CANCELLED';
      final isTrial = sub['is_trial'] == true || status == 'TRIAL';
      final hasConfirmed = sub['has_confirmed_payment'] == true;
      active = !isCancelled && (sub['is_active'] != false) && ((status == 'ACTIVE' && !isTrial) || hasConfirmed);
    } catch (_) {}

    try {
      final plans = await _repository.getPlans();
      if (mounted) {
        setState(() {
          _professionalPlan = plans.firstWhere(
            (p) => p['code'] == 'PRO_MONTHLY',
            orElse: () => plans.isNotEmpty ? plans.first : _defaultPlan(),
          );
          _isSubscriptionActive = active;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _professionalPlan = _defaultPlan();
          _isSubscriptionActive = active;
          _isLoading = false;
        });
      }
    }
  }

  Map<String, dynamic> _defaultPlan() {
    return {
      'id': 'plan-pro-1',
      'code': 'PRO_MONTHLY',
      'name': 'Plan Profesional Mensual',
      'trial_duration_value': 1,
      'trial_duration_unit': 'MONTHS',
      'price_cents': 8900,
      'currency': 'PEN',
      'features': {
        'description': 'Ideal para odontólogos independientes y consultorios privados.',
        'patients_limit': 500,
        'cloud_storage_gb': 50,
        'radiographs_per_month': 100,
        'priority_support': true,
      },
      'is_active': true,
    };
  }

  void _onChooseProfessional() {
    final plan = Map<String, dynamic>.from(_professionalPlan ?? _defaultPlan());
    plan['price_cents'] = 8900; // Referencia visual ilustrativa Figma O-084/O-085
    context.push('/settings/subscription/checkout', extra: plan);
  }

  void _onViewInvoices() {
    context.push('/settings/subscription/invoices-history');
  }

  void _showCancelSubscriptionModal() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
        actionsPadding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.cancel_outlined, color: Color(0xFFDC2626), size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Cancelar Suscripción',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            Text(
              '¿Estás seguro de que deseas cancelar tu suscripción actual?',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)),
            ),
            SizedBox(height: 10),
            Text(
              '• La suscripción dejará de estar vinculada a tu método de pago actual.\n'
              '• Podrás editar o eliminar tu tarjeta o Yape libremente en Ajustes.\n'
              '• En este entorno DEMO, esta acción cancela la sesión activa sin cargos ni penalidades.',
              style: TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.45),
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const Key('close_cancel_modal_button'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Volver', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            key: const Key('confirm_cancel_subscription_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirmar cancelación', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      SubscriptionRepository.cancelSubscriptionDemo();
      setState(() {
        _isSubscriptionActive = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Suscripción cancelada en modo DEMO. Ahora puedes editar o eliminar tus métodos de pago.'),
          backgroundColor: Color(0xFF0F172A),
          behavior: SnackBarBehavior.floating,
        ),
      );

      await Future.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;
      _onBackToSettings();
    }
  }

  void _onBackToSettings() {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else {
      context.go('/settings');
    }
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const brandIndigo = Color(0xFF4F46E5);
    const borderColor = Color(0xFFE2E8F0);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 140,
        leading: TextButton.icon(
          key: const Key('back_to_settings_appbar_button'),
          onPressed: _onBackToSettings,
          onLongPress: () {
            context.push('/settings/subscription/load-error');
          },
          icon: const Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
          label: const Text(
            'Ajustes',
            style: TextStyle(
              color: textDark,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        title: const Text(
          'Planes mensuales',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            key: const Key('invoices_history_action_button'),
            tooltip: 'Historial de comprobantes',
            icon: const Icon(Icons.receipt_long, color: textDark),
            onPressed: _onViewInvoices,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: brandIndigo))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // ============================================================
                  // 1. TARJETA VIOLETA INTRODUCTORIA (Estructura Original Figma O-084)
                  // ============================================================
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF4F46E5), Color(0xFF6366F1)],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: brandIndigo.withValues(alpha: 0.22),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.workspace_premium_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'PLANES MENSUALES',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Potencia tu práctica\nodontológica con IA',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Diagnósticos asistidos, gestión clínica y almacenamiento médico seguro para tu consultorio.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ============================================================
                  // 2. BLOQUE SENCILLO CON PLAN PROFESIONAL PREMIUM MENSUAL
                  // ============================================================
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFC7D2FE), width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: brandIndigo.withValues(alpha: 0.06),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header / Badge superior morado
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: const BoxDecoration(
                            color: brandIndigo,
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(18),
                              topRight: Radius.circular(18),
                            ),
                          ),
                          child: const Text(
                            'MEMBRESÍA RECOMENDADA',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 11,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),

                        Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: const [
                                      Text(
                                        'Profesional (Premium)',
                                        style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          color: textDark,
                                        ),
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        'Facturación mensual',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_isSubscriptionActive)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDCFCE7),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: const Color(0xFF86EFAC)),
                                      ),
                                      child: const Text(
                                        'Activo',
                                        style: TextStyle(
                                          color: Color(0xFF166534),
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 18),

                              // Precio mostrado según Figma (S/ 89.00 / mensual)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: const [
                                  Text(
                                    'S/ 89.00',
                                    style: TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w900,
                                      color: textDark,
                                    ),
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    '/ mensual',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                      color: textMuted,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              const Divider(color: borderColor),
                              const SizedBox(height: 14),

                              // Lista de beneficios con checks violetas
                              _buildFeatureItem('Diagnóstico asistido por Inteligencia Artificial ilimitado'),
                              _buildFeatureItem('Odontograma digital e interactivo 3D'),
                              _buildFeatureItem('Historial clínico y radiografías panorámicas en la nube'),
                              _buildFeatureItem('Gestión y recordatorios automáticos para citas'),
                              _buildFeatureItem('Emisión automática de comprobantes con RUC / SUNAT'),
                              _buildFeatureItem('Soporte prioritario y actualizaciones continuas'),
                              const SizedBox(height: 22),

                              // ============================================================
                              // 3. BOTÓN MORADO «Elegir Profesional» (Estructura Figma O-084)
                              // REGLA PO: Si el usuario ya tiene ese plan activo, no permitir
                              // contratación duplicada. Presenta el estado vigente y acción coherente.
                              // ============================================================
                              SizedBox(
                                width: double.infinity,
                                height: 50,
                                child: _isSubscriptionActive
                                    ? OutlinedButton.icon(
                                        key: const Key('choose_professional_button'),
                                        onPressed: () {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(
                                              content: Text('Ya cuentas con el Plan Profesional activo y vigente.'),
                                              backgroundColor: Color(0xFF0F172A),
                                              behavior: SnackBarBehavior.floating,
                                            ),
                                          );
                                        },
                                        icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 20),
                                        label: const Text(
                                          'Plan actual activo',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 15,
                                            color: Color(0xFF166534),
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          backgroundColor: const Color(0xFFF0FDF4),
                                          side: const BorderSide(color: Color(0xFF86EFAC), width: 1.5),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(14),
                                          ),
                                        ),
                                      )
                                    : ElevatedButton(
                                        key: const Key('choose_professional_button'),
                                        onPressed: _onChooseProfessional,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: brandIndigo,
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(14),
                                          ),
                                          elevation: 0,
                                        ),
                                        child: const Text(
                                          'Elegir Profesional',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 16,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ============================================================
                  // 4. HISTORIAL DE COMPROBANTES
                  // ============================================================
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      key: const Key('invoices_history_button'),
                      onPressed: _onViewInvoices,
                      icon: const Icon(Icons.receipt_long_outlined, size: 18),
                      label: const Text(
                        'Historial de comprobantes',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textDark,
                        side: const BorderSide(color: borderColor),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ============================================================
                  // 5. VOLVER A AJUSTES
                  // ============================================================
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: TextButton(
                      key: const Key('back_to_settings_button'),
                      onPressed: _onBackToSettings,
                      child: const Text(
                        'Volver a ajustes',
                        style: TextStyle(
                          color: textMuted,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),

                  // ============================================================
                  // 6. BOTÓN CANCELAR SUSCRIPCIÓN (Al final, coherente con Figma)
                  // ============================================================
                  if (_isSubscriptionActive) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        key: const Key('cancel_subscription_button'),
                        onPressed: _showCancelSubscriptionModal,
                        icon: const Icon(Icons.cancel_outlined, size: 18, color: Color(0xFFDC2626)),
                        label: const Text(
                          'Cancelar suscripción',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFFECACA)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          backgroundColor: const Color(0xFFFEF2F2),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }

  Widget _buildFeatureItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.all(2),
            decoration: const BoxDecoration(
              color: Color(0xFFEEF2FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.check, size: 14, color: Color(0xFF4F46E5)),
          ),
          const SizedBox(width: 10),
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
      ),
    );
  }
}
