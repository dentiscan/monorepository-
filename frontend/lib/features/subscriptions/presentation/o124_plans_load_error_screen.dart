import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../data/subscription_repository.dart';

/// Pantalla O-124 · No se pudieron cargar los planes (Node ID: 1984:56330)
/// Reproduce fielmente el diseño de Figma:
/// - Barra superior con botón «< Volver»
/// - Título «No se pudieron cargar los planes»
/// - Mensaje de estado: «Sin conexión» y «Los precios no están disponibles. Comprueba tu conexión.»
/// - Botón principal «Reintentar» (intenta consultar los planes nuevamente)
/// - Botón secundario «Volver a ajustes» (-> /settings)
class O124PlansLoadErrorScreen extends StatefulWidget {
  const O124PlansLoadErrorScreen({super.key});

  @override
  State<O124PlansLoadErrorScreen> createState() => _O124PlansLoadErrorScreenState();
}

class _O124PlansLoadErrorScreenState extends State<O124PlansLoadErrorScreen> {
  final _repository = SubscriptionRepository();
  bool _isRetrying = false;

  Future<void> _handleRetry() async {
    setState(() => _isRetrying = true);
    await Future.delayed(const Duration(milliseconds: 600));

    try {
      final plans = await _repository.getPlans();
      if (!mounted) return;
      setState(() => _isRetrying = false);

      // Si la consulta es satisfactoria -> navega a O-084
      if (plans.isNotEmpty) {
        context.pushReplacement('/settings/subscription/plans');
      } else {
        _showErrorFeedback();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isRetrying = false);
      _showErrorFeedback();
    }
  }

  void _showErrorFeedback() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Error de conexión persistente. Reintente más tarde.'),
        backgroundColor: Color(0xFFDC2626),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const bgColor = Color(0xFFF8FAFC);
    const textDark = Color(0xFF0F172A);
    const textMuted = Color(0xFF64748B);
    const primaryBlue = Color(0xFF0284C7);
    const retryBlue = Color(0xFF0EA5E9);

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leadingWidth: 100,
        leading: TextButton.icon(
          key: const Key('plans_error_back_button'),
          onPressed: () => context.go('/settings'),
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
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),

              // Título (Figma O-124)
              const Text(
                'No se pudieron cargar los planes',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: textDark,
                  letterSpacing: -0.5,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 20),

              // Subtítulo: Sin conexión (Figma O-124)
              const Text(
                'Sin conexión',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: textDark,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Los precios no están disponibles. Comprueba tu conexión.',
                style: TextStyle(
                  fontSize: 14,
                  color: textMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 36),

              // Botón principal: Reintentar (Figma O-124)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  key: const Key('retry_load_plans_button'),
                  onPressed: _isRetrying ? null : _handleRetry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: retryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: _isRetrying
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : const Text(
                          'Reintentar',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),

              // Botón secundario: Volver a ajustes (Figma O-124)
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  key: const Key('back_to_settings_from_error_button'),
                  onPressed: () => context.go('/settings'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Volver a ajustes',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
