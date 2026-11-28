import 'package:flutter/material.dart';

/// Barra de progreso longitudinal del plan clínico (duración en meses) con botón de simulación
class LongitudinalProgressBarWidget extends StatefulWidget {
  final int totalMonths;
  final int elapsedMonths;
  final String durationFormatted;
  final String temporalStatusLabel;
  final int completedProcedures;
  final int totalProcedures;
  final ValueChanged<double>? onSimulatedProgressChanged;

  const LongitudinalProgressBarWidget({
    super.key,
    required this.totalMonths,
    this.elapsedMonths = 0,
    required this.durationFormatted,
    this.temporalStatusLabel = 'Pendiente de inicio',
    this.completedProcedures = 0,
    this.totalProcedures = 1,
    this.onSimulatedProgressChanged,
  });

  @override
  State<LongitudinalProgressBarWidget> createState() => _LongitudinalProgressBarWidgetState();
}

class _LongitudinalProgressBarWidgetState extends State<LongitudinalProgressBarWidget> {
  bool _isSimulating = false;
  double _simulatedRatio = 0.0;

  @override
  void initState() {
    super.initState();
    _simulatedRatio = widget.totalMonths > 0
        ? (widget.elapsedMonths / widget.totalMonths).clamp(0.0, 1.0)
        : 0.0;
  }

  void _stepSimulation() {
    setState(() {
      _isSimulating = true;
      if (_simulatedRatio >= 1.0) {
        _simulatedRatio = 0.0;
      } else {
        _simulatedRatio = (_simulatedRatio + 0.25).clamp(0.0, 1.0);
      }
    });
    widget.onSimulatedProgressChanged?.call(_simulatedRatio);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryBlue = const Color(0xFF0284C7);

    final displayMonths = (_simulatedRatio * widget.totalMonths).round();
    final percentage = (_simulatedRatio * 100).toInt();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Fila superior: Título, Duración en Meses y Botón de Simulación
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.timeline_rounded, size: 18, color: Color(0xFF0284C7)),
                        const SizedBox(width: 6),
                        Text(
                          'Evolución Longitudinal',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Duración total estimada: ${widget.durationFormatted}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
              ),

              // Botón interactivo de simulación temporal
              InkWell(
                onTap: _stepSimulation,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: primaryBlue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: primaryBlue.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _simulatedRatio >= 1.0 ? Icons.replay_rounded : Icons.fast_forward_rounded,
                        size: 15,
                        color: primaryBlue,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _simulatedRatio >= 1.0
                            ? 'Reiniciar'
                            : (_isSimulating ? 'Avanzar mes' : 'Simular'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: primaryBlue,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Barra de progreso longitudinal (Meses)
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _simulatedRatio,
              minHeight: 10,
              backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              valueColor: AlwaysStoppedAnimation<Color>(
                _simulatedRatio >= 1.0 ? const Color(0xFF10B981) : primaryBlue,
              ),
            ),
          ),

          const SizedBox(height: 8),

          // Metadatos temporales de avance
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _isSimulating
                    ? 'Simulación: Mes $displayMonths de ${widget.totalMonths} ($percentage%)'
                    : (widget.elapsedMonths > 0
                        ? 'En curso: Mes ${widget.elapsedMonths} de ${widget.totalMonths}'
                        : widget.temporalStatusLabel),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white70 : const Color(0xFF64748B),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: (widget.completedProcedures >= widget.totalProcedures && widget.totalProcedures > 0)
                      ? const Color(0xFF10B981).withValues(alpha: 0.15)
                      : const Color(0xFF64748B).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${widget.completedProcedures} de ${widget.totalProcedures} procedimientos',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: (widget.completedProcedures >= widget.totalProcedures && widget.totalProcedures > 0)
                        ? const Color(0xFF10B981)
                        : (isDark ? Colors.white70 : const Color(0xFF475569)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
