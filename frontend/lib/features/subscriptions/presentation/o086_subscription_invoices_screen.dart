import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';
import '../data/subscription_repository.dart';

class O086SubscriptionInvoicesScreen extends StatefulWidget {
  const O086SubscriptionInvoicesScreen({super.key});

  @override
  State<O086SubscriptionInvoicesScreen> createState() => _O086SubscriptionInvoicesScreenState();
}

class _O086SubscriptionInvoicesScreenState extends State<O086SubscriptionInvoicesScreen> {
  final _repository = SubscriptionRepository();
  List<Map<String, dynamic>> _invoices = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadInvoices();
  }

  Future<void> _loadInvoices() async {
    setState(() => _isLoading = true);
    try {
      final list = await _repository.getInvoices();
      if (mounted) {
        setState(() {
          _invoices = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showInvoiceModal(Map<String, dynamic> inv) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtotal = ((inv['subtotal_cents'] as int? ?? 0) / 100).toStringAsFixed(2);
    final igv = ((inv['igv_cents'] as int? ?? 0) / 100).toStringAsFixed(2);
    final total = ((inv['total_cents'] as int? ?? 0) / 100).toStringAsFixed(2);
    final invNum = inv['invoice_number'] ?? 'FAC-2026-XXXX';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.figmaDarkCard : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  invNum,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF064E3B) : const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: isDark ? const Color(0xFF059669) : const Color(0xFF86EFAC)),
                  ),
                  child: Text('EMITIDO (SIMULADO)', style: TextStyle(color: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF166534), fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(color: isDark ? AppColors.figmaDarkBorder : null),
            _buildDetailRow('Adquiriente / Razón Social', inv['customer_name'] ?? 'Odontólogo', isDark: isDark),
            _buildDetailRow('RUC / Documento', inv['customer_ruc_dni'] ?? '00000000', isDark: isDark),
            _buildDetailRow('Emisor', 'DentiScan Plataforma Odontológica (Proyecto Académico)', isDark: isDark),
            _buildDetailRow('Fecha de Emisión', inv['created_at']?.toString().substring(0, 10) ?? '2026-10-24', isDark: isDark),
            Divider(color: isDark ? AppColors.figmaDarkBorder : null),
            _buildDetailRow('Subtotal (Op. Gravada)', 'S/ $subtotal', isDark: isDark),
            _buildDetailRow('I.G.V. (18%)', 'S/ $igv', isDark: isDark),
            _buildDetailRow('Total Cancelado', 'S/ $total', isBold: true, isDark: isDark),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Descargando factura electrónica $invNum...'),
                      backgroundColor: const Color(0xFF0D9488),
                    ),
                  );
                },
                icon: const Icon(Icons.download),
                label: const Text('Descargar Comprobante PDF / HTML'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D9488),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isBold = false, bool isDark = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B), fontSize: 13, fontWeight: isBold ? FontWeight.bold : FontWeight.normal)),
          ),
          const SizedBox(width: 8),
          Text(value, style: TextStyle(color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B), fontSize: 13, fontWeight: isBold ? FontWeight.bold : FontWeight.w500)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.figmaDarkBg : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('Facturas de Suscripción', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B))),
        backgroundColor: isDark ? AppColors.figmaDarkBg : Colors.white,
        foregroundColor: isDark ? AppColors.figmaDarkTextPrimary : const Color(0xFF1E293B),
        elevation: 0.5,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _invoices.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.receipt_long_outlined, size: 56, color: isDark ? AppColors.figmaDarkTextMuted : const Color(0xFF94A3B8)),
                      const SizedBox(height: 12),
                      Text('No tiene facturas emitidas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: isDark ? AppColors.figmaDarkTextPrimary : Colors.black)),
                      const SizedBox(height: 4),
                      Text('Sus comprobantes electrónicos se generarán al renovar su plan.', style: TextStyle(color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B), fontSize: 13)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _invoices.length,
                  itemBuilder: (context, index) {
                    final inv = _invoices[index];
                    final invNum = inv['invoice_number'] ?? 'FAC-2026-XXXX';
                    final total = ((inv['total_cents'] as int? ?? 0) / 100).toStringAsFixed(2);
                    final dateStr = inv['created_at']?.toString().substring(0, 10) ?? '';

                    return Material(
                      color: isDark ? AppColors.figmaDarkCard : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: isDark ? AppColors.figmaDarkBorder : const Color(0xFFE2E8F0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: ListTile(
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF134E4A) : const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.receipt, color: Color(0xFF0D9488)),
                          ),
                          title: Text(
                            invNum,
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: isDark ? AppColors.figmaDarkTextPrimary : Colors.black),
                          ),
                          subtitle: Text(
                            'Fecha: $dateStr • SUNAT Aprobado',
                            style: TextStyle(color: isDark ? AppColors.figmaDarkTextSecondary : const Color(0xFF64748B), fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'S/ $total',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F172A)),
                              ),
                              const SizedBox(width: 8),
                              Icon(Icons.chevron_right, color: isDark ? AppColors.figmaDarkTextMuted : const Color(0xFF94A3B8)),
                            ],
                          ),
                          onTap: () => _showInvoiceModal(inv),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
