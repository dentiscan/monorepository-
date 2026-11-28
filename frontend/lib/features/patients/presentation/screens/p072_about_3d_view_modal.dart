import 'package:flutter/material.dart';

/// Modal informativo P-072: Sobre la vista 3D del paciente
/// Cumple con las advertencias clínicas éticas y la guía de navegación interactiva
class P072About3DViewModal extends StatelessWidget {
  const P072About3DViewModal({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => const P072About3DViewModal(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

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
              // Encabezado con Icono y Título
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.help_outline_rounded,
                      color: Color(0xFF0284C7),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Sobre el Modelo Dental 3D',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                    color: textSecondary,
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // AVISO CLÍNICO OBLIGATORIO (MANDATO ÉTICO DE TRANSPARENCIA)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF0284C7).withValues(alpha: 0.25)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFF0284C7),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'La vista 3D es una representación visual basada en los registros clínicos disponibles. No es una reconstrucción anatómica automática a partir de una radiografía panorámica.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFBAE6FD) : const Color(0xFF0369A1),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Sección 1: Escala de Severidad Diagnóstica (D1 - D4)
              Text(
                'Escala de Severidad Clínica',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              _buildSeverityRow(
                color: const Color(0xFF16A34A),
                code: 'D1 · Leve',
                description: 'Desmineralización incipiente o mancha en esmalte superficial.',
                isDark: isDark,
              ),
              _buildSeverityRow(
                color: const Color(0xFFEAB308),
                code: 'D2 · Moderado',
                description: 'Afectación del esmalte dental sin compromiso dentinario severo.',
                isDark: isDark,
              ),
              _buildSeverityRow(
                color: const Color(0xFFEA580C),
                code: 'D3 · Severo',
                description: 'Compromiso dentinario activo con necesidad de restauración estética.',
                isDark: isDark,
              ),
              _buildSeverityRow(
                color: const Color(0xFFDC2626),
                code: 'D4 · Crítico',
                description: 'Lesión profunda cercana o en contacto con la pulpa dental.',
                isDark: isDark,
              ),
              _buildSeverityRow(
                color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                code: 'Sin hallazgos',
                description: 'Sin patologías activas reportadas en el plan de tratamiento vigente.',
                isDark: isDark,
              ),

              const SizedBox(height: 16),

              // Sección 2: Marcos de Prioridad de Tratamiento
              Text(
                'Prioridad de Intervención',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              _buildPriorityRow(
                color: const Color(0xFFEF4444),
                title: 'Prioridad Alta',
                subtitle: 'Tratamientos urgentes para detener dolor o daño pulpar.',
                isDark: isDark,
              ),
              _buildPriorityRow(
                color: const Color(0xFFF59E0B),
                title: 'Prioridad Media',
                subtitle: 'Procedimientos restaurativos programables para evitar avance.',
                isDark: isDark,
              ),
              _buildPriorityRow(
                color: const Color(0xFF10B981),
                title: 'Prioridad Baja',
                subtitle: 'Mantenimientos preventivos, limpiezas y estética dental.',
                isDark: isDark,
              ),

              const SizedBox(height: 16),

              // Sección 3: Dinámica de Rotación del Carrusel
              Text(
                'Navegación y Rotación Anatómica',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              _buildGuideItem(
                icon: Icons.rotate_right_rounded,
                text: 'Arcada Superior: rota de derecha a izquierda simulando visión horaria.',
                isDark: isDark,
              ),
              _buildGuideItem(
                icon: Icons.rotate_left_rounded,
                text: 'Arcada Inferior: rota de izquierda a derecha simulando visión antihoraria.',
                isDark: isDark,
              ),
              _buildGuideItem(
                icon: Icons.touch_app_rounded,
                text: 'Toca cualquier pieza o desliza con el dedo para pausar e inspeccionar el detalle.',
                isDark: isDark,
              ),

              const SizedBox(height: 22),

              // Botón Entendido / Cerrar
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: const Text(
                    'Entendido',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSeverityRow({
    required Color color,
    required String code,
    required String description,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 2),
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: isDark ? Colors.white70 : const Color(0xFF334155),
                ),
                children: [
                  TextSpan(
                    text: '$code: ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: description),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriorityRow({
    required Color color,
    required String title,
    required String subtitle,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              border: Border.all(color: color, width: 2.5),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$title — $subtitle',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white70 : const Color(0xFF334155),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuideItem({
    required IconData icon,
    required String text,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: const Color(0xFF0284C7)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

