import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Configuración geométrica de una ola armónica (Aurora V3)
class WaveSetting {
  final double base;
  final double amp;
  final double spatial;
  final double turns;
  final double detail;
  final double phase;
  final double tilt;

  const WaveSetting({
    required this.base,
    required this.amp,
    required this.spatial,
    required this.turns,
    required this.detail,
    required this.phase,
    required this.tilt,
  });

  /// Ecuación exacta de app.js:
  /// u = x / W
  /// angle = 2π * (spatial * u - turns * t / MASTER) + phase
  /// waveY = base + amp * sin(angle) + detail * sin(2*angle + 0.72) - tilt * (u - 0.5)
  double yAt(double x, double t) {
    const double master = 24.0;
    const double tau = math.pi * 2;
    final double u = x / 1080.0;
    final double angle = tau * (spatial * u - turns * t / master) + phase;
    return base +
        amp * math.sin(angle) +
        detail * math.sin(2 * angle + 0.72) -
        tilt * (u - 0.5);
  }
}

/// Parámetros deterministas de una partícula flotante
class ParticleData {
  final double radius;
  final double x0;
  final int count;
  final double phase;
  final double rise;
  final double floatOffset;
  final double shine;

  const ParticleData({
    required this.radius,
    required this.x0,
    required this.count,
    required this.phase,
    required this.rise,
    required this.floatOffset,
    required this.shine,
  });
}

/// Parámetros de un destello viajero
class ShimmerData {
  final double radius;
  final double x0;
  final double phase;

  const ShimmerData({
    required this.radius,
    required this.x0,
    required this.phase,
  });
}

/// Pintor CustomPainter de alto rendimiento para las 3 olas y partículas (V3)
class DentiScanWavesPainter extends CustomPainter {
  final double t; // Tiempo en segundos [0.0, 24.0]

  DentiScanWavesPainter({required this.t});

  static const double w = 1080.0;
  static const double h = 700.0;
  static const double master = 24.0;
  static const double tau = math.pi * 2;

  // Configuración de las 3 olas según app.js
  static const backSetting = WaveSetting(
    base: 360,
    amp: 88,
    spatial: 0.98,
    turns: 2, // 12 segundos por ciclo
    detail: 10,
    phase: -1.10,
    tilt: 20,
  );

  static const midSetting = WaveSetting(
    base: 316,
    amp: 108,
    spatial: 1.03,
    turns: 3, // 8 segundos por ciclo
    detail: 10,
    phase: -1.56,
    tilt: 28,
  );

  static const frontSetting = WaveSetting(
    base: 466,
    amp: 66,
    spatial: 0.92,
    turns: 4, // 6 segundos por ciclo
    detail: 8,
    phase: -0.70,
    tilt: 26,
  );

  // Generación determinista idéntica a PRNG seed 0x5A17 de app.js
  static final List<ParticleData> particles = _generateParticles();
  static final List<ShimmerData> shimmers = _generateShimmers();

  static List<ParticleData> _generateParticles() {
    int seed = 0x5A17;
    double random() {
      seed = (1664525 * seed + 1013904223) & 0xFFFFFFFF;
      return seed / 4294967296.0;
    }

    final list = <ParticleData>[];
    for (int i = 0; i < 34; i++) {
      final double radius = 2.4 + random() * 7.0;
      final double x0 = random();
      final int count = 1 + (i % 3);
      final double phase = random() * tau;
      final double rise = 24.0 + random() * 112.0;
      final double floatOffset = 3.0 + random() * 10.0;
      final double shine = 0.25 + random() * 0.65;
      list.add(ParticleData(
        radius: radius,
        x0: x0,
        count: count,
        phase: phase,
        rise: rise,
        floatOffset: floatOffset,
        shine: shine,
      ));
    }
    return list;
  }

  static List<ShimmerData> _generateShimmers() {
    final list = <ShimmerData>[];
    for (int i = 0; i < 4; i++) {
      list.add(ShimmerData(
        radius: 8.0 + i * 2.5,
        x0: i / 4.0 + 0.08,
        phase: i * 0.5,
      ));
    }
    return list;
  }

  (Path edge, Path fill) _computePaths(WaveSetting s, double timeSec) {
    final edge = Path();
    final fill = Path();
    const int n = 94; // 94 muestras exactas como en app.js
    for (int i = 0; i <= n; i++) {
      final double x = w * i / n;
      final double y = s.yAt(x, timeSec);
      if (i == 0) {
        edge.moveTo(x, y);
        fill.moveTo(x, y);
      } else {
        edge.lineTo(x, y);
        fill.lineTo(x, y);
      }
    }
    fill.lineTo(w, h + 3.0);
    fill.lineTo(0.0, h + 3.0);
    fill.close();
    return (edge, fill);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    canvas.save();
    // Escalamiento adaptable manteniendo el lienzo conceptual 1080x700
    canvas.scale(size.width / w, size.height / h);

    final normalizedTime = ((t % master) + master) % master;

    // Calcular las 3 curvas
    final (backEdge, backFill) = _computePaths(backSetting, normalizedTime);
    final (midEdge, midFill) = _computePaths(midSetting, normalizedTime);
    final (frontEdge, frontFill) = _computePaths(frontSetting, normalizedTime);

    // 1. Capa Trasera (wave-back): #052354 -> #004a81 -> #0086a9, opacidad .72
    final backPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        stops: [0.0, 0.5, 1.0],
        colors: [Color(0xFF052354), Color(0xFF004A81), Color(0xFF0086A9)],
      ).createShader(const Rect.fromLTWH(0, 0, w, h))
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.72)
      ..style = PaintingStyle.fill;
    canvas.drawPath(backFill, backPaint);

    // 2. Capa Media (wave-middle): #002c77 -> #0077c2 -> #00c3c5, opacidad .73
    final midPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        stops: [0.0, 0.45, 1.0],
        colors: [Color(0xFF002C77), Color(0xFF0077C2), Color(0xFF00C3C5)],
      ).createShader(const Rect.fromLTWH(0, 0, w, h))
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.73)
      ..style = PaintingStyle.fill;
    canvas.drawPath(midFill, midPaint);

    // 3. Resplandor Capa Media (wave-mid-glow): #27e4ff, stroke 10, opacidad .22, blur 5.0
    final midGlowPaint = Paint()
      ..color = const Color(0xFF27E4FF).withValues(alpha: 0.22)
      ..strokeWidth = 10.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.0);
    canvas.drawPath(midEdge, midGlowPaint);

    // 4. Borde Iluminado Capa Media (wave-mid-edge): #00a8f9 -> #0cd8ff -> #22fff0 -> #9affeb, stroke 3.0, opacidad .95
    final midEdgePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        stops: [0.0, 0.42, 0.85, 1.0],
        colors: [
          Color(0xFF00A8F9),
          Color(0xFF0CD8FF),
          Color(0xFF22FFF0),
          Color(0xFF9AFFEB),
        ],
      ).createShader(const Rect.fromLTWH(0, 0, w, h))
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.95)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke;
    canvas.drawPath(midEdge, midEdgePaint);

    // 5. Capa Delantera (wave-front): #00183e -> #004582 -> #006d92, opacidad .83
    final frontPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        stops: [0.0, 0.45, 1.0],
        colors: [Color(0xFF00183E), Color(0xFF004582), Color(0xFF006D92)],
      ).createShader(const Rect.fromLTWH(0, 0, w, h))
      ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.83)
      ..style = PaintingStyle.fill;
    canvas.drawPath(frontFill, frontPaint);

    // 6. Resplandor Capa Delantera (wave-front-glow): #16ceff, stroke 8, opacidad .16, blur 3.5
    final frontGlowPaint = Paint()
      ..color = const Color(0xFF16CEFF).withValues(alpha: 0.16)
      ..strokeWidth = 8.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5);
    canvas.drawPath(frontEdge, frontGlowPaint);

    // 7. Borde Capa Delantera (wave-front-edge): #1bbcff, stroke 2.0, opacidad .50
    final frontEdgePaint = Paint()
      ..color = const Color(0xFF1BBCFF).withValues(alpha: 0.50)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;
    canvas.drawPath(frontEdge, frontEdgePaint);

    // 8. Campo de 34 Partículas flotantes
    for (final p in particles) {
      final double u = ((p.x0 + p.count * normalizedTime / master) % 1.0 + 1.0) % 1.0;
      final double x = u * w;
      final double y = midSetting.yAt(x, normalizedTime) -
          p.rise -
          p.floatOffset * math.sin(tau * normalizedTime / master + p.phase);
      final double edgeFade = math.min(1.0, math.min(u * 18.0, (1.0 - u) * 18.0));
      final double sVal = math.sin(tau * 2.0 * normalizedTime / master + p.phase);
      final double flicker = 0.50 + 0.50 * (sVal * sVal);
      final double alpha = (edgeFade * flicker * p.shine).clamp(0.0, 1.0);

      if (alpha > 0.01) {
        final rect = Rect.fromCircle(center: Offset(x, y), radius: p.radius);
        final paint = Paint()
          ..shader = RadialGradient(
            stops: const [0.0, 0.13, 0.39, 1.0],
            colors: [
              const Color(0xFFE7FFFF).withValues(alpha: alpha),
              const Color(0xD96AFFF6).withValues(alpha: (0.85 * alpha).clamp(0.0, 1.0)),
              const Color(0x6600E4FF).withValues(alpha: (0.40 * alpha).clamp(0.0, 1.0)),
              const Color(0x0000CDFF).withValues(alpha: 0.0),
            ],
          ).createShader(rect);
        canvas.drawCircle(Offset(x, y), p.radius, paint);
      }
    }

    // 9. Destellos viajeros (Travelling Shimmers)
    for (final s in shimmers) {
      final double u = ((s.x0 + 3.0 * normalizedTime / master) % 1.0 + 1.0) % 1.0;
      final double x = u * w;
      final double y = midSetting.yAt(x, normalizedTime);
      final double sVal = math.sin(tau * normalizedTime / master + s.phase);
      final double a = math.min(1.0, math.min(u * 15.0, (1.0 - u) * 15.0)) *
          (0.35 + 0.25 * (sVal * sVal));

      if (a > 0.01) {
        final rect = Rect.fromCircle(center: Offset(x, y), radius: s.radius);
        final paint = Paint()
          ..shader = RadialGradient(
            stops: const [0.0, 0.13, 0.39, 1.0],
            colors: [
              const Color(0xFFE7FFFF).withValues(alpha: a),
              const Color(0xD96AFFF6).withValues(alpha: (0.85 * a).clamp(0.0, 1.0)),
              const Color(0x6600E4FF).withValues(alpha: (0.40 * a).clamp(0.0, 1.0)),
              const Color(0x0000CDFF).withValues(alpha: 0.0),
            ],
          ).createShader(rect);
        canvas.drawCircle(Offset(x, y), s.radius, paint);
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant DentiScanWavesPainter oldDelegate) {
    return oldDelegate.t != t;
  }
}

