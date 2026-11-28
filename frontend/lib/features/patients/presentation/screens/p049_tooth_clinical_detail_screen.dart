import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../data/patient_3d_model.dart';
import '../widgets/real_tooth_3d_viewer_widget.dart';
import '../widgets/tooth_3d_card_widget.dart';

/// Pantalla P-049: Detalle Clínico de la Pieza Dental en Modelo 3D
class P049ToothClinicalDetailScreen extends StatelessWidget {
  final ToothEvolutionItem tooth;
  final String planId;
  final String budgetId;
  final String patientId;
  final bool isDentistView;
  final bool isTest;

  const P049ToothClinicalDetailScreen({
    super.key,
    required this.tooth,
    this.planId = '',
    this.budgetId = '',
    this.patientId = '',
    this.isDentistView = false,
    this.isTest = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    final isSuperior = tooth.maxilla.toUpperCase() == 'S' || tooth.fdi < 30;
    final anatomy = getToothAnatomyType(tooth.fdi);
    final severityColor = tooth.getSeverityColor(isDark);
    final priorityBorderColor = tooth.getPriorityBorderColor(isDark);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('Pieza ${tooth.fdi} · Detalle Clínico'),
        elevation: 0,
        backgroundColor: cardBg,
        foregroundColor: textPrimary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Tarjeta principal con visualización anatómica 3D ampliada
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: tooth.hasFindings ? priorityBorderColor : borderCol,
                  width: tooth.hasFindings ? 2.0 : 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Chips superiores
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isSuperior
                              ? const Color(0xFF0284C7).withValues(alpha: 0.15)
                              : const Color(0xFF7C3AED).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isSuperior ? 'Arcada Superior' : 'Arcada Inferior',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isSuperior ? const Color(0xFF0284C7) : const Color(0xFF7C3AED),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: tooth.hasFindings
                              ? severityColor.withValues(alpha: 0.18)
                              : (isDark ? Colors.white12 : Colors.grey.shade200),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          tooth.hasFindings ? tooth.severityLabel : 'Sin hallazgos activos',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: tooth.hasFindings ? severityColor : textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Visor 3D GLB Real ampliado e interactivo (reemplaza dibujo 2D)
                  Container(
                    height: 220,
                    width: double.infinity,
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: 220,
                      height: 220,
                      child: RealTooth3DViewerWidget(
                        key: ValueKey('p049_real_3d_${tooth.fdi}_${tooth.severity.name}'),
                        fdi: tooth.fdi,
                        severity: tooth.severity,
                        anatomy: anatomy,
                        isSuperior: isSuperior,
                        severityColor: severityColor,
                        priorityColors: tooth.getMultiPriorityColors(isDark),
                        isSelected: true,
                        isDark: isDark,
                        isTest: isTest,
                        showRotationToggle: true,
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Nombre anatómico completo
                  Text(
                    tooth.anatomicalName,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Nomenclatura FDI: Pieza ${tooth.fdi}',
                    style: TextStyle(
                      fontSize: 13,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // Diagnóstico y Procedimientos (soporta múltiples planes para esta pieza)
            Text(
              tooth.planEntries.length > 1
                  ? 'Diagnóstico Clínico (${tooth.planEntries.length} planes registrados)'
                  : 'Diagnóstico Clínico',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: textPrimary,
              ),
            ),
            const SizedBox(height: 10),

            if (tooth.planEntries.length > 1) ...[
              for (final entry in tooth.planEntries) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: entry.getPriorityColor().withValues(alpha: 0.6),
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'Plan #${entry.planShortId} · v${entry.planVersion}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0284C7),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: entry.getPriorityColor().withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${entry.severityLabel} · Prioridad ${entry.priority}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: entry.getPriorityColor(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        entry.condition,
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: textPrimary),
                      ),
                      const SizedBox(height: 6),
                      _buildDetailRow(
                        label: 'Tratamiento:',
                        value: entry.treatmentName ?? 'Tratamiento programado',
                        valueColor: const Color(0xFF0284C7),
                        isDark: isDark,
                      ),
                      const SizedBox(height: 4),
                      _buildDetailRow(
                        label: 'Duración estimada:',
                        value: '${entry.procedureDurationMinutes} min',
                        valueColor: textPrimary,
                        isDark: isDark,
                      ),
                      const Divider(height: 18),
                      Text(
                        'Anotaciones del Odontólogo:',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: textSecondary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        entry.dentistNotes,
                        style: TextStyle(fontSize: 12, color: textPrimary, height: 1.35),
                      ),
                    ],
                  ),
                ),
              ],
            ] else ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          tooth.hasFindings ? Icons.coronavirus_outlined : Icons.check_circle_outline,
                          color: tooth.hasFindings ? severityColor : const Color(0xFF10B981),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tooth.condition,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    _buildDetailRow(
                      label: 'Prioridad de atención:',
                      value: tooth.priorityLabel,
                      valueColor: priorityBorderColor,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 8),
                    _buildDetailRow(
                      label: 'Tratamiento asignado:',
                      value: tooth.treatmentName ?? 'Ninguno planificado',
                      valueColor: textPrimary,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 8),
                    _buildDetailRow(
                      label: 'Duración por sesión:',
                      value: '${tooth.procedureDurationMinutes} minutos aprox.',
                      valueColor: textPrimary,
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // Notas y Observaciones del Odontólogo
              Text(
                'Anotaciones del Odontólogo',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderCol),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.edit_note_rounded, color: Color(0xFF0284C7), size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tooth.dentistNotes,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 28),

            // Botón Principal: Ver Plan de Tratamiento (P-015 para paciente / O-051 para odontólogo)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  if (isDentistView) {
                    if (budgetId.isNotEmpty && patientId.isNotEmpty) {
                      context.push('/patients/$patientId/reports/treatment-plan/$budgetId');
                    } else {
                      Navigator.of(context).pop();
                    }
                  } else {
                    context.push('/patient/recovery', extra: {
                      'patient_id': patientId,
                      'budget_id': budgetId,
                    });
                  }
                },
                icon: const Icon(Icons.assignment_turned_in_outlined),
                label: const Text('Ver Plan de Tratamiento Completo'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Botón Secundario: Volver al Modelo 3D
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  foregroundColor: textPrimary,
                  side: BorderSide(color: borderCol),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Volver al Modelo 3D'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
    required Color valueColor,
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}

