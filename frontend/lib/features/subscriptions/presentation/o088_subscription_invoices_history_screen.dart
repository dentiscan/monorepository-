import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:frontend/core/constants/app_colors.dart';
import '../data/subscription_repository.dart';

/// Pantalla O-088 · Historial de comprobantes (Node ID: 1984:56223)
/// Reproduce con fidelidad el diseño de Figma:
/// - Encabezado «Historial de comprobantes» con botón circular de retorno
/// - Etiqueta superior «DENTISCAN · CLÍNICA»
/// - Tarjeta destacada lavanda con ícono destello «Recibos de suscripción»
/// - Sección «DETALLE» con lista de recibos por mes y código de comprobante
/// - Selección de cualquier comprobante navega a O-087 Comprobante de membresía
class O088SubscriptionInvoicesHistoryScreen extends StatefulWidget {
  final SubscriptionRepository? repository;

  const O088SubscriptionInvoicesHistoryScreen({super.key, this.repository});

  @override
  State<O088SubscriptionInvoicesHistoryScreen> createState() =>
      _O088SubscriptionInvoicesHistoryScreenState();
}

class _O088SubscriptionInvoicesHistoryScreenState
    extends State<O088SubscriptionInvoicesHistoryScreen> {
  late final SubscriptionRepository _repository = widget.repository ?? SubscriptionRepository();
  List<Map<String, dynamic>> _invoices = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadInvoices();
  }

  Future<void> _loadInvoices() async {
    try {
      final list = await _repository.getInvoices();
      if (mounted) {
        setState(() {
          _invoices = list.map(_normalizeInvoice).toList();
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _invoices = SubscriptionRepository.isDemoMode ? _demoInvoices : [];
          _isLoading = false;
        });
      }
    }
  }

  Map<String, dynamic> _normalizeInvoice(Map<String, dynamic> raw) {
    final map = Map<String, dynamic>.from(raw);
    final totalCents = (map['total_cents'] as num?)?.toInt();
    if (totalCents != null && map['amount_soles'] == null) {
      map['amount_soles'] = (totalCents / 100.0).toStringAsFixed(2);
    }
    final createdAt = DateTime.tryParse(map['created_at']?.toString() ?? '')?.toLocal();
    if (createdAt != null) {
      const months = [
        'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
        'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
      ];
      map['month'] ??= '${months[createdAt.month - 1]} ${createdAt.year}';
      map['date'] ??= '${createdAt.day} de ${months[createdAt.month - 1]} de ${createdAt.year}';
    }
    final rawStatus = (map['status'] ?? '').toString().toUpperCase();
    if (rawStatus == 'QA_SANDBOX') {
      map['status'] = 'Prueba QA';
    } else if (rawStatus == 'EMITTED') {
      map['status'] = 'Pagado';
    }
    return map;
  }

  List<Map<String, dynamic>> get _demoInvoices => [
        {
          'id': 'inv-1',
          'month': 'Octubre 2026',
          'invoice_number': '#MEM-26091',
          'status': 'Pagado',
          'amount_soles': '89.00',
          'plan_name': 'Plan Profesional Mensual',
          'date': '26 de Octubre de 2026',
        },
        {
          'id': 'inv-2',
          'month': 'Septiembre 2026',
          'invoice_number': '#MEM-25941',
          'status': 'Pagado',
          'amount_soles': '89.00',
          'plan_name': 'Plan Profesional Mensual',
          'date': '26 de Septiembre de 2026',
        },
        {
          'id': 'inv-3',
          'month': 'Agosto 2026',
          'invoice_number': '#MEM-24816',
          'status': 'Pagado',
          'amount_soles': '89.00',
          'plan_name': 'Plan Profesional Mensual',
          'date': '26 de Agosto de 2026',
        },
      ];

  void _onSelectInvoice(Map<String, dynamic> inv) {
    final totalCents = (inv['total_cents'] as num?)?.toInt() ?? 8900;
    final amountSoles = inv['amount_soles']?.toString() ?? (totalCents / 100.0).toStringAsFixed(2);
    context.push(
      '/settings/subscription/receipt',
      extra: {
        'invoice_number': inv['invoice_number'],
        'amount_soles': amountSoles,
        'plan_name': inv['plan_name'] ?? 'Plan Profesional Mensual',
        if (inv['date'] != null) 'date': inv['date'],
        if (inv['customer_name'] != null) 'customer_name': inv['customer_name'],
        'is_qa_sandbox': inv['invoice_number']?.toString().startsWith('QA-') ?? false,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC);
    final cardBg = isDark ? AppColors.figmaDarkCard : Colors.white;
    final textDark = isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF0F172A);
    final textMuted = isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B);
    final brandIndigo = isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5);
    final borderColor = isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0);

    final displayItems = SubscriptionRepository.isDemoMode
        ? (_invoices.isNotEmpty ? _invoices : _demoInvoices)
        : _invoices;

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
              key: const Key('invoices_history_back_button'),
              borderRadius: BorderRadius.circular(20),
              onTap: () {
                if (Navigator.of(context).canPop()) {
                  Navigator.of(context).pop();
                } else {
                  context.go('/settings/subscription/plans');
                }
              },
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cardBg,
                  border: Border.all(color: borderColor),
                ),
                child: Icon(Icons.arrow_back_ios_new, size: 14, color: textDark),
              ),
            ),
          ),
        ),
        title: Text(
          'Historial de comprobantes',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Etiqueta superior
                  Text(
                    'DENTISCAN · CLÍNICA',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: brandIndigo,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Tarjeta destacada «Recibos de suscripción» (Figma O-088)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1E1B4B) : const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isDark ? const Color(0xFF3730A3) : const Color(0xFFE0E7FF)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF312E81) : Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: brandIndigo.withValues(alpha: 0.15),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.auto_awesome,
                            color: isDark ? const Color(0xFFA5B4FC) : brandIndigo,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Recibos de suscripción',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? const Color(0xFFE0E7FF) : textDark,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Consulta los comprobantes asociados a los pagos profesionales.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? const Color(0xFFC7D2FE) : textMuted,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Sección DETALLE
                  Text(
                    'DETALLE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: textMuted,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Lista de comprobantes
                  if (displayItems.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor),
                      ),
                      child: Center(
                        child: Text(
                          'Aún no tienes comprobantes registrados en tu cuenta.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: textMuted),
                        ),
                      ),
                    )
                  else
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderColor),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: displayItems.length,
                      separatorBuilder: (context, index) =>
                          Divider(height: 1, color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFF1F5F9)),
                      itemBuilder: (context, index) {
                        final item = displayItems[index];
                        final month = item['month'] ?? 'Mes';
                        final invNum = item['invoice_number'] ?? '#MEM-26091';
                        final status = item['status'] ?? 'Pagado';

                        return InkWell(
                          key: Key('invoice_item_$index'),
                          onTap: () => _onSelectInvoice(item),
                          borderRadius: BorderRadius.circular(16),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 16,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      month,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: textMuted,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '$invNum · $status',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: index == 2 ? brandIndigo : textDark,
                                      ),
                                    ),
                                  ],
                                ),
                                Icon(
                                  Icons.chevron_right,
                                  size: 20,
                                  color: isDark ? AppColors.figmaDarkTextMuted : const Color(0xFF94A3B8),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: Text(
                      SubscriptionRepository.isDemoMode
                          ? 'Comprobantes DEMO para validación de la interfaz'
                          : 'Comprobantes QA Sandbox · Sin validez tributaria SUNAT',
                      style: TextStyle(fontSize: 11, color: textMuted),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
