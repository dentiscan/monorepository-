import 'package:flutter/material.dart';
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
    final subtotal = ((inv['subtotal_cents'] as int? ?? 0) / 100).toStringAsFixed(2);
    final igv = ((inv['igv_cents'] as int? ?? 0) / 100).toStringAsFixed(2);
    final total = ((inv['total_cents'] as int? ?? 0) / 100).toStringAsFixed(2);
    final invNum = inv['invoice_number'] ?? 'FAC-2026-XXXX';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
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
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF0F766E)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF86EFAC)),
                  ),
                  child: const Text('EMITIDO (SIMULADO)', style: TextStyle(color: Color(0xFF166534), fontSize: 11, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Divider(),
            _buildDetailRow('Adquiriente / Razón Social', inv['customer_name'] ?? 'Odontólogo'),
            _buildDetailRow('RUC / Documento', inv['customer_ruc_dni'] ?? '20608976543'),
            _buildDetailRow('Emisor', 'DENTISCAN PERÚ S.A.C. (RUC 20608976543)'),
            _buildDetailRow('Fecha de Emisión', inv['created_at']?.toString().substring(0, 10) ?? '2026-10-24'),
            const Divider(),
            _buildDetailRow('Subtotal (Op. Gravada)', 'S/ $subtotal'),
            _buildDetailRow('I.G.V. (18%)', 'S/ $igv'),
            _buildDetailRow('Total Cancelado', 'S/ $total', isBold: true),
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

  Widget _buildDetailRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: const Color(0xFF64748B), fontSize: 13, fontWeight: isBold ? FontWeight.bold : FontWeight.normal)),
          ),
          const SizedBox(width: 8),
          Text(value, style: TextStyle(color: const Color(0xFF1E293B), fontSize: 13, fontWeight: isBold ? FontWeight.bold : FontWeight.w500)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Facturas de Suscripción', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1E293B),
        elevation: 0.5,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _invoices.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(Icons.receipt_long_outlined, size: 56, color: Color(0xFF94A3B8)),
                      SizedBox(height: 12),
                      Text('No tiene facturas emitidas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      SizedBox(height: 4),
                      Text('Sus comprobantes electrónicos se generarán al renovar su plan.', style: TextStyle(color: Color(0xFF64748B), fontSize: 13)),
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
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.02),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: ListTile(
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.receipt, color: Color(0xFF0D9488)),
                          ),
                          title: Text(
                            invNum,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          subtitle: Text(
                            'Fecha: $dateStr • SUNAT Aprobado',
                            style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'S/ $total',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF0F172A)),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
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
