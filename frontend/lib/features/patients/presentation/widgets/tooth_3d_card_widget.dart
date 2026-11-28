import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../data/patient_3d_model.dart';
import 'real_tooth_3d_viewer_widget.dart';

/// Clasificación anatómica para el modelado vectorial 3D de piezas dentales
enum ToothAnatomyType { incisor, canine, premolar, molar }

ToothAnatomyType getToothAnatomyType(int fdi) {
  final lastDigit = fdi % 10;
  if (lastDigit == 1 || lastDigit == 2) return ToothAnatomyType.incisor;
  if (lastDigit == 3) return ToothAnatomyType.canine;
  if (lastDigit == 4 || lastDigit == 5) return ToothAnatomyType.premolar;
  return ToothAnatomyType.molar;
}

/// Tarjeta estilizada 3D de una pieza dental con soporte de modelos GLB reales y colores de prioridad segmentados
class Tooth3DCardWidget extends StatelessWidget {
  final ToothEvolutionItem tooth;
  final bool isSelected;
  final VoidCallback? onTap;
  final ToothSeverity3D? overrideSeverity;
  final bool isTest;

  const Tooth3DCardWidget({
    super.key,
    required this.tooth,
    this.isSelected = false,
    this.onTap,
    this.overrideSeverity,
    this.isTest = false,
  });

  Color _severityToColor(ToothSeverity3D sev, bool isDark) {
    switch (sev) {
      case ToothSeverity3D.d1:
        return const Color(0xFF16A34A); // D1 - Leve
      case ToothSeverity3D.d2:
        return const Color(0xFFEAB308); // D2 - Moderado
      case ToothSeverity3D.d3:
        return const Color(0xFFEA580C); // D3 - Severo
      case ToothSeverity3D.d4:
        return const Color(0xFFDC2626); // D4 - Crítico
      case ToothSeverity3D.none:
      default:
        return isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final anatomy = getToothAnatomyType(tooth.fdi);
    final isSuperior = tooth.maxilla.toUpperCase() == 'S' || tooth.fdi < 30;

    final effectiveSeverity = overrideSeverity ?? tooth.severity;
    final baseSeverityColor = effectiveSeverity != tooth.severity
        ? _severityToColor(effectiveSeverity, isDark)
        : tooth.getSeverityColor(isDark);
    final multiPriorityColors = tooth.getMultiPriorityColors(isDark);
    final primaryPriorityColor = multiPriorityColors.first;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        margin: EdgeInsets.symmetric(
          horizontal: isSelected ? 4 : 6,
          vertical: isSelected ? 2 : 8,
        ),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            if (isSelected)
              BoxShadow(
                color: primaryPriorityColor.withValues(alpha: isDark ? 0.35 : 0.22),
                blurRadius: 18,
                spreadRadius: 2,
                offset: const Offset(0, 8),
              )
            else
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
          ],
        ),
        child: CustomPaint(
          painter: SegmentedBorderPainter(
            colors: multiPriorityColors,
            strokeWidth: isSelected ? 2.8 : 1.4,
            radius: 20.0,
            isSelected: isSelected,
            isDark: isDark,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Encabezado: Chip FDI, Chip Arcada (S/I) y Chips de Severidad (soporta múltiples planes)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Chip S / I
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: isSuperior
                              ? const Color(0xFF0284C7).withValues(alpha: 0.15)
                              : const Color(0xFF7C3AED).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isSuperior ? Icons.north : Icons.south,
                              size: 10,
                              color: isSuperior ? const Color(0xFF0284C7) : const Color(0xFF7C3AED),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              isSuperior ? 'S' : 'I',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: isSuperior ? const Color(0xFF0284C7) : const Color(0xFF7C3AED),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 5),

                      // Chip FDI (Número de pieza)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Pieza ${tooth.fdi}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),

                      // Chip de Severidad o Estado Clínico
                      if (tooth.hasFindings && tooth.planEntries.length > 1)
                        // Si hay múltiples planes sobre esta pieza, mostrar indicador multi-plan y severidad
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: baseSeverityColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${effectiveSeverity.code} (${tooth.planEntries.length} planes)',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                              color: baseSeverityColor,
                            ),
                          ),
                        )
                      else if (tooth.hasFindings && effectiveSeverity != ToothSeverity3D.none)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: baseSeverityColor.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            effectiveSeverity.clinicalFullLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: baseSeverityColor,
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: (isDark ? Colors.white24 : Colors.grey.shade200),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'D0 · Sano',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Representación 3D Real utilizando archivos GLB locales de D0 a D4
                Expanded(
                  child: Center(
                    child: SizedBox(
                      width: isSelected ? 135 : 105,
                      height: isSelected ? 135 : 110,
                      child: RealTooth3DViewerWidget(
                        fdi: tooth.fdi,
                        severity: effectiveSeverity,
                        anatomy: anatomy,
                        isSuperior: isSuperior,
                        severityColor: baseSeverityColor,
                        priorityColors: multiPriorityColors,
                        isSelected: isSelected,
                        isDark: isDark,
                        isTest: isTest,
                      ),
                    ),
                  ),
                ),

                // Pie de la tarjeta: Nombre anatómico y resumen de prioridades / planes
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tooth.anatomicalName,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white70 : const Color(0xFF334155),
                        ),
                      ),
                      const SizedBox(height: 3),
                      if (tooth.hasFindings && tooth.planEntries.length > 1) ...[
                        // Fila con dots de colores correspondientes a cada plan
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (int i = 0; i < multiPriorityColors.length; i++) ...[
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: multiPriorityColors[i],
                                  shape: BoxShape.circle,
                                ),
                              ),
                              if (i < multiPriorityColors.length - 1) const SizedBox(width: 4),
                            ],
                            const SizedBox(width: 5),
                            Text(
                              '${tooth.planEntries.length} prioridades',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.white70 : const Color(0xFF475569),
                              ),
                            ),
                          ],
                        ),
                      ] else if (tooth.hasFindings) ...[
                        Text(
                          tooth.priorityLabel,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: primaryPriorityColor,
                          ),
                        ),
                      ] else ...[
                        Text(
                          'Sin hallazgo activo',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.normal,
                            color: isDark ? Colors.white38 : Colors.black38,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pintor de borde segmentado para tarjetas dentales (50/50, 33/33/33 o borde simple)
class SegmentedBorderPainter extends CustomPainter {
  final List<Color> colors;
  final double strokeWidth;
  final double radius;
  final bool isSelected;
  final bool isDark;

  SegmentedBorderPainter({
    required this.colors,
    this.strokeWidth = 2.0,
    this.radius = 20.0,
    this.isSelected = false,
    this.isDark = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (colors.isEmpty) return;

    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth / 2),
      Radius.circular(radius),
    );

    if (colors.length == 1) {
      final paint = Paint()
        ..color = isSelected
            ? colors.first
            : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0))
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawRRect(rrect, paint);
      return;
    }

    final path = Path()..addRRect(rrect);
    final metrics = path.computeMetrics().toList();
    if (metrics.isEmpty) return;

    final metric = metrics.first;
    final totalLength = metric.length;
    final segmentCount = colors.length;
    final segmentLength = totalLength / segmentCount;

    for (int i = 0; i < segmentCount; i++) {
      final start = i * segmentLength;
      final end = (i + 1) * segmentLength;
      final extractPath = metric.extractPath(start, end);

      final paint = Paint()
        ..color = colors[i]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawPath(extractPath, paint);
    }
  }

  @override
  bool shouldRepaint(covariant SegmentedBorderPainter oldDelegate) {
    return oldDelegate.colors != colors ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.isSelected != isSelected ||
        oldDelegate.isDark != isDark;
  }
}

/// Pintor vectorial anatómico 3D con sombreado de profundidad, curvatura, brillos y anillo de prioridades
class StylizedTooth3DPainter extends CustomPainter {
  final ToothAnatomyType anatomy;
  final bool isSuperior;
  final Color severityColor;
  final bool hasFindings;
  final List<Color> priorityColors;
  final bool isSelected;
  final bool isDark;

  StylizedTooth3DPainter({
    required this.anatomy,
    required this.isSuperior,
    required this.severityColor,
    required this.hasFindings,
    required this.priorityColors,
    required this.isSelected,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Si es maxilar superior, las raíces apuntan hacia arriba y la corona hacia abajo.
    // Si es inferior, las raíces apuntan hacia abajo y la corona hacia arriba.
    canvas.save();
    if (isSuperior) {
      canvas.translate(0, h);
      canvas.scale(1.0, -1.0);
    }

    // 1. Anillo de Prioridades Segmentado en la base (50/50 o 33/33/33)
    if (hasFindings && priorityColors.isNotEmpty) {
      final ringRect = Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.52),
        width: w * 0.88,
        height: h * 0.78,
      );
      final count = priorityColors.length;
      final sweep = (2 * math.pi) / count;
      for (int i = 0; i < count; i++) {
        final arcPaint = Paint()
          ..color = priorityColors[i].withValues(alpha: isSelected ? 0.85 : 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isSelected ? 2.5 : 1.8
          ..strokeCap = StrokeCap.round;
        final startAngle = -math.pi / 2 + (i * sweep);
        canvas.drawArc(ringRect, startAngle + 0.08, sweep - 0.16, false, arcPaint);
      }
    }

    // 2. Sombra de profundidad proyectada (Drop Shadow / 3D base)
    final shadowPaint = Paint()
      ..color = Colors.black.withValues(alpha: isDark ? 0.35 : 0.12)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

    final shadowPath = _buildToothPath(anatomy, w, h);
    canvas.save();
    canvas.translate(0, 4);
    canvas.drawPath(shadowPath, shadowPaint);
    canvas.restore();

    // 3. Gradiente base anatómico (Esmalte marfil con reflejo 3D o color de severidad D1-D4)
    final toothPath = _buildToothPath(anatomy, w, h);
    final bounds = toothPath.getBounds();

    final Color topTone = hasFindings
        ? severityColor.withValues(alpha: 0.9)
        : (isDark ? const Color(0xFFF8FAFC) : const Color(0xFFFFFFFF));
    final Color bottomTone = hasFindings
        ? severityColor
        : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFFE2E8F0));

    final baseGradient = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        topTone,
        Color.lerp(topTone, bottomTone, 0.4)!,
        bottomTone,
      ],
      stops: const [0.0, 0.5, 1.0],
    );

    final fillPaint = Paint()
      ..shader = baseGradient.createShader(bounds)
      ..style = PaintingStyle.fill;

    canvas.drawPath(toothPath, fillPaint);

    // 4. Iluminación especular 3D (Brillo de esmalte en cúspide y bordes)
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: hasFindings ? 0.45 : 0.75)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final highlightPath = Path();
    highlightPath.moveTo(w * 0.32, h * 0.62);
    highlightPath.quadraticBezierTo(w * 0.40, h * 0.68, w * 0.50, h * 0.66);
    canvas.drawPath(highlightPath, highlightPaint);

    // 5. Fisura oclusal o surco central anatómico con volumen
    final primaryPrioColor = priorityColors.isNotEmpty ? priorityColors.first : const Color(0xFF10B981);
    final groovePaint = Paint()
      ..color = hasFindings
          ? primaryPrioColor.withValues(alpha: 0.7)
          : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8))
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 1.8 : 1.2
      ..strokeCap = StrokeCap.round;

    _drawGrooves(canvas, anatomy, w, h, groovePaint);

    // 6. Contorno perimetral con grosor acentuado
    final strokePaint = Paint()
      ..color = hasFindings
          ? primaryPrioColor
          : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8))
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 2.4 : 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(toothPath, strokePaint);

    // 7. Indicador de severidad D1-D4 localizado si hay hallazgo (punto focal oclusal 3D)
    if (hasFindings) {
      final focalPaint = Paint()
        ..color = severityColor
        ..style = PaintingStyle.fill;

      final glowPaint = Paint()
        ..color = severityColor.withValues(alpha: 0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);

      canvas.drawCircle(Offset(w * 0.5, h * 0.52), 6.5, glowPaint);
      canvas.drawCircle(Offset(w * 0.5, h * 0.52), 4.5, focalPaint);

      // Núcleo blanco de brillo en el hallazgo
      final corePaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.8)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(w * 0.48, h * 0.50), 1.6, corePaint);
    }

    canvas.restore();
  }

  Path _buildToothPath(ToothAnatomyType type, double w, double h) {
    final path = Path();
    switch (type) {
      case ToothAnatomyType.molar:
        // Molar: Corona multi-cúspide ancha con raíces bifurcadas marcadas
        path.moveTo(w * 0.22, h * 0.45);
        path.cubicTo(w * 0.16, h * 0.65, w * 0.35, h * 0.78, w * 0.50, h * 0.74);
        path.cubicTo(w * 0.65, h * 0.78, w * 0.84, h * 0.65, w * 0.78, h * 0.45);
        path.cubicTo(w * 0.80, h * 0.32, w * 0.74, h * 0.16, w * 0.65, h * 0.12);
        path.cubicTo(w * 0.58, h * 0.12, w * 0.54, h * 0.24, w * 0.50, h * 0.30);
        path.cubicTo(w * 0.46, h * 0.24, w * 0.42, h * 0.12, w * 0.35, h * 0.12);
        path.cubicTo(w * 0.26, h * 0.16, w * 0.20, h * 0.32, w * 0.22, h * 0.45);
        path.close();
        break;

      case ToothAnatomyType.premolar:
        // Premolar: Corona bi-cúspide intermedia con raíz estrecha cónica
        path.moveTo(w * 0.26, h * 0.45);
        path.cubicTo(w * 0.20, h * 0.65, w * 0.45, h * 0.76, w * 0.50, h * 0.73);
        path.cubicTo(w * 0.55, h * 0.76, w * 0.80, h * 0.65, w * 0.74, h * 0.45);
        path.cubicTo(w * 0.76, h * 0.30, w * 0.62, h * 0.14, w * 0.50, h * 0.12);
        path.cubicTo(w * 0.38, h * 0.14, w * 0.24, h * 0.30, w * 0.26, h * 0.45);
        path.close();
        break;

      case ToothAnatomyType.canine:
        // Canino: Cúspide pronunciada en punta y raíz robusta alargada
        path.moveTo(w * 0.28, h * 0.42);
        path.cubicTo(w * 0.24, h * 0.58, w * 0.40, h * 0.75, w * 0.50, h * 0.80);
        path.cubicTo(w * 0.60, h * 0.75, w * 0.76, h * 0.58, w * 0.72, h * 0.42);
        path.cubicTo(w * 0.72, h * 0.26, w * 0.58, h * 0.10, w * 0.50, h * 0.08);
        path.cubicTo(w * 0.42, h * 0.10, w * 0.28, h * 0.26, w * 0.28, h * 0.42);
        path.close();
        break;

      case ToothAnatomyType.incisor:
        // Incisivo: Borde incisal plano y forma de cincel con raíz delgada
        path.moveTo(w * 0.25, h * 0.45);
        path.lineTo(w * 0.26, h * 0.68);
        path.cubicTo(w * 0.27, h * 0.73, w * 0.73, h * 0.73, w * 0.74, h * 0.68);
        path.lineTo(w * 0.75, h * 0.45);
        path.cubicTo(w * 0.74, h * 0.28, w * 0.58, h * 0.12, w * 0.50, h * 0.10);
        path.cubicTo(w * 0.42, h * 0.12, w * 0.26, h * 0.28, w * 0.25, h * 0.45);
        path.close();
        break;
    }
    return path;
  }

  void _drawGrooves(Canvas canvas, ToothAnatomyType type, double w, double h, Paint paint) {
    final groovePath = Path();
    if (type == ToothAnatomyType.molar) {
      groovePath.moveTo(w * 0.35, h * 0.54);
      groovePath.quadraticBezierTo(w * 0.50, h * 0.58, w * 0.65, h * 0.54);
      groovePath.moveTo(w * 0.50, h * 0.44);
      groovePath.lineTo(w * 0.50, h * 0.66);
    } else if (type == ToothAnatomyType.premolar) {
      groovePath.moveTo(w * 0.38, h * 0.56);
      groovePath.quadraticBezierTo(w * 0.50, h * 0.60, w * 0.62, h * 0.56);
    } else if (type == ToothAnatomyType.canine) {
      groovePath.moveTo(w * 0.50, h * 0.44);
      groovePath.lineTo(w * 0.50, h * 0.68);
    } else {
      groovePath.moveTo(w * 0.42, h * 0.55);
      groovePath.lineTo(w * 0.42, h * 0.67);
      groovePath.moveTo(w * 0.58, h * 0.55);
      groovePath.lineTo(w * 0.58, h * 0.67);
    }
    canvas.drawPath(groovePath, paint);
  }

  @override
  bool shouldRepaint(covariant StylizedTooth3DPainter oldDelegate) {
    return oldDelegate.anatomy != anatomy ||
        oldDelegate.isSuperior != isSuperior ||
        oldDelegate.severityColor != severityColor ||
        oldDelegate.hasFindings != hasFindings ||
        oldDelegate.priorityColors != priorityColors ||
        oldDelegate.isSelected != isSelected ||
        oldDelegate.isDark != isDark;
  }
}
