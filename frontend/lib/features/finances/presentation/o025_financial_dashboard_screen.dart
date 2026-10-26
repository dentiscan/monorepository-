import 'package:flutter/material.dart';
import '../data/finance_repository.dart';

class O025FinancialDashboardScreen extends StatefulWidget {
  final FinanceRepository? repository;

  const O025FinancialDashboardScreen({
    super.key,
    this.repository,
  });

  @override
  State<O025FinancialDashboardScreen> createState() => _O025FinancialDashboardScreenState();
}

class _O025FinancialDashboardScreenState extends State<O025FinancialDashboardScreen> {
  late final FinanceRepository _repo;

  bool _isLoading = true;
  String? _errorMessage;
  String _selectedPeriod = 'this_month';

  FinancialSummaryModel? _summary;

  final Map<String, String> _periods = {
    'today': 'Hoy',
    'this_week': 'Esta Semana',
    'this_month': 'Este Mes',
    'this_year': 'Año 2026',
  };

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? FinanceRepository();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _repo.getFinancialSummary(period: _selectedPeriod);
      if (mounted) {
        setState(() {
          _summary = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  Future<void> _exportReport() async {
    try {
      final res = await _repo.exportFinancialReport(period: _selectedPeriod);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Reporte contable emitido para ${res['clinic_name'] ?? 'Clínica'} (S/. ${res['total_income']})'),
            backgroundColor: const Color(0xFF00B4D8),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al exportar reporte: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF00B4D8);
    const darkBg = Color(0xFF0F172A);
    const cardBg = Color(0xFF1E293B);
    const surfaceBorder = Color(0xFF334155);

    return Scaffold(
      backgroundColor: darkBg,
      appBar: AppBar(
        backgroundColor: cardBg,
        elevation: 1,
        title: const Row(
          children: [
            Icon(Icons.query_stats, color: primaryColor),
            SizedBox(width: 8),
            Text(
              'Finanzas y Flujo de Caja',
              style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Exportar Reporte Contable',
            icon: const Icon(Icons.picture_as_pdf_outlined, color: primaryColor),
            onPressed: _exportReport,
          ),
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh, color: Colors.white70),
            onPressed: _loadSummary,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSummary,
        color: primaryColor,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Selector de Período
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _periods.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final key = _periods.keys.elementAt(index);
                  final label = _periods[key]!;
                  final isSelected = _selectedPeriod == key;

                  return ChoiceChip(
                    label: Text(label),
                    selected: isSelected,
                    selectedColor: primaryColor.withValues(alpha: 0.25),
                    backgroundColor: cardBg,
                    labelStyle: TextStyle(
                      color: isSelected ? primaryColor : Colors.white70,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                    side: BorderSide(
                      color: isSelected ? primaryColor : surfaceBorder,
                    ),
                    onSelected: (val) {
                      if (val) {
                        setState(() => _selectedPeriod = key);
                        _loadSummary();
                      }
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: primaryColor),
                ),
              )
            else if (_errorMessage != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(30),
                  child: Column(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.redAccent, size: 40),
                      const SizedBox(height: 10),
                      Text(_errorMessage!, style: const TextStyle(color: Colors.white70)),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadSummary,
                        style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                        child: const Text('Reintentar', style: TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                ),
              )
            else if (_summary != null) ...[
              // Tarjetas de Métricas Principales (HU0059 CA1)
              Row(
                children: [
                  Expanded(
                    child: _buildMetricCard(
                      title: 'INGRESOS TOTALES',
                      value: 'S/. ${_summary!.totalIncome.toStringAsFixed(2)}',
                      icon: Icons.monetization_on,
                      iconColor: Colors.greenAccent,
                      gradientColors: [const Color(0xFF0F5132), const Color(0xFF198754)],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildMetricCard(
                      title: 'POR COBRAR',
                      value: 'S/. ${_summary!.pendingReceivables.toStringAsFixed(2)}',
                      icon: Icons.pending_actions,
                      iconColor: Colors.orangeAccent,
                      gradientColors: [const Color(0xFF664D03), const Color(0xFFB98900)],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: surfaceBorder),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.receipt_long, color: primaryColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Transacciones Realizadas',
                            style: TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                          Text(
                            '${_summary!.paymentCount} comprobantes emitidos en el período',
                            style: const TextStyle(color: Colors.white38, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${_summary!.paymentCount}',
                      style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Desglose por Métodos de Pago
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: surfaceBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.pie_chart_outline, color: primaryColor, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Ingresos por Medio de Pago',
                          style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    ..._buildMethodsBreakdownBars(_summary!),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Procedimientos Top / Más Rentables
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: surfaceBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.leaderboard_outlined, color: Colors.cyanAccent, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Tratamientos Más Rentables',
                          style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ..._summary!.topTreatments.map((t) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  t['concept']?.toString() ?? 'Tratamiento',
                                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                'S/. ${(t['total'] as num?)?.toStringAsFixed(2) ?? '0.00'}',
                                style: const TextStyle(color: primaryColor, fontSize: 13, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        )),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color iconColor,
    required List<Color> gradientColors,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: gradientColors.last.withValues(alpha: 0.3),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5),
              ),
              Icon(icon, color: iconColor, size: 18),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildMethodsBreakdownBars(FinancialSummaryModel summary) {
    final total = summary.totalIncome > 0 ? summary.totalIncome : 1.0;
    final breakdown = summary.methodsBreakdown;

    final methodColors = {
      'YAPE': const Color(0xFF7B2CBF),
      'PLIN': const Color(0xFF00B4D8),
      'TARJETA': const Color(0xFF2A9D8F),
      'EFECTIVO': const Color(0xFFE76F51),
      'TRANSFERENCIA': const Color(0xFF457B9D),
    };

    return breakdown.entries.map((entry) {
      final method = entry.key;
      final amount = entry.value;
      final percent = (amount / total).clamp(0.0, 1.0);
      final color = methodColors[method] ?? Colors.teal;

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  method,
                  style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
                ),
                Text(
                  'S/. ${amount.toStringAsFixed(2)} (${(percent * 100).toStringAsFixed(0)}%)',
                  style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: percent,
                backgroundColor: Colors.white10,
                valueColor: AlwaysStoppedAnimation<Color>(color),
                minHeight: 6,
              ),
            ),
          ],
        ),
      );
    }).toList();
  }
}
