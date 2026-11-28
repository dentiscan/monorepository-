import 'package:flutter/material.dart';
import '../../data/patient_3d_model.dart';
import 'p049_tooth_clinical_detail_screen.dart';

/// Modal Flotante P-050: Evolución Bucal y Anotaciones de la Pieza Dental
class P050BuccalEvolutionModal extends StatelessWidget {
  final ToothEvolutionItem tooth;
  final String planId;
  final String budgetId;
  final String patientId;
  final bool isDentistView;

  const P050BuccalEvolutionModal({
    super.key,
    required this.tooth,
    this.planId = '',
    this.budgetId = '',
    this.patientId = '',
    this.isDentistView = false,
  });

  static Future<void> show(
    BuildContext context, {
    required ToothEvolutionItem tooth,
    String planId = '',
    String budgetId = '',
    String patientId = '',
    bool isDentistView = false,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => P050BuccalEvolutionModal(
        tooth: tooth,
        planId: planId,
        budgetId: budgetId,
        patientId: patientId,
        isDentistView: isDentistView,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final isSuperior = tooth.maxilla.toUpperCase() == 'S' || tooth.fdi < 30;

    final severityColor = tooth.getSeverityColor(isDark);
    final priorityBorderColor = tooth.getPriorityBorderColor(isDark);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Encabezado del modal: Pieza FDI y Botón Cerrar
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isSuperior
                              ? const Color(0xFF0284C7).withValues(alpha: 0.15)
                              : const Color(0xFF7C3AED).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isSuperior ? 'Superior' : 'Inferior',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isSuperior ? const Color(0xFF0284C7) : const Color(0xFF7C3AED),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Pieza ${tooth.fdi}',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: textPrimary,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                    color: textSecondary,
                  ),
                ],
              ),

              const SizedBox(height: 4),

              // Nombre anatómico en español
              Text(
                tooth.anatomicalName,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: textSecondary,
                ),
              ),

              const SizedBox(height: 14),

              // Tarjeta de severidad y prioridad
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: tooth.hasFindings ? priorityBorderColor : (isDark ? Colors.white12 : Colors.black12),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: tooth.hasFindings ? severityColor : Colors.grey,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tooth.hasFindings ? tooth.severityLabel : 'Sin hallazgos activos registrados en este plan',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: tooth.hasFindings ? severityColor : textSecondary,
                            ),
                          ),
                          if (tooth.hasFindings) ...[
                            const SizedBox(height: 2),
                            Text(
                              tooth.priorityLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: priorityBorderColor,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Hallazgo clínico y tratamiento (soporta múltiples planes para esta misma pieza)
              Text(
                tooth.planEntries.length > 1
                    ? 'Evolución Clínica (${tooth.planEntries.length} planes registrados)'
                    : 'Evolución Clínica de la Pieza',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),

              if (tooth.planEntries.length > 1) ...[
                for (final entry in tooth.planEntries) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: entry.getPriorityColor().withValues(alpha: 0.5),
                        width: 1.2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Plan #${entry.planShortId} · v${entry.planVersion}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: entry.getPriorityColor().withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${entry.severityLabel} · Prioridad ${entry.priority}',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: entry.getPriorityColor(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          entry.treatmentName ?? entry.condition,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          entry.dentistNotes,
                          style: TextStyle(
                            fontSize: 11,
                            color: textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Condición diagnosticada:',
                        style: TextStyle(fontSize: 11, color: textSecondary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tooth.condition,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textPrimary),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Tratamiento propuesto:',
                        style: TextStyle(fontSize: 11, color: textSecondary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tooth.treatmentName ?? 'Ninguno planificado',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: const Color(0xFF0284C7)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Anotaciones del Odontólogo',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tooth.dentistNotes,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: textSecondary,
                  ),
                ),
              ],

              const SizedBox(height: 22),

              // Botones de acción
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Volver al modelo'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => P049ToothClinicalDetailScreen(
                              tooth: tooth,
                              planId: planId,
                              budgetId: budgetId,
                              patientId: patientId,
                              isDentistView: isDentistView,
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: const Text('Consultar detalle'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

