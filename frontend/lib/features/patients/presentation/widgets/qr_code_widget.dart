import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:frontend/core/constants/app_colors.dart';

/// Widget visual para códigos QR de vinculación DentiScan
class QrCodeWidget extends StatelessWidget {
  final String data;
  final double size;

  const QrCodeWidget({
    super.key,
    required this.data,
    this.size = 200,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.lightBorder, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: CustomPaint(
        size: Size(size - 32, size - 32),
        painter: _QrPainter(data),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  final String data;

  _QrPainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    final paintDark = Paint()..color = const Color(0xFF0F172A);
    final paintBlue = Paint()..color = AppColors.primaryBlue;

    final double cellSize = size.width / 21;

    // Draw the 3 position detection patterns (corners)
    _drawFinderPattern(canvas, 0, 0, cellSize, paintDark);
    _drawFinderPattern(canvas, size.width - 7 * cellSize, 0, cellSize, paintDark);
    _drawFinderPattern(canvas, 0, size.height - 7 * cellSize, cellSize, paintDark);

    // Draw deterministic mock data modules based on data hash
    final bytes = utf8.encode(data);
    int hash = 5381;
    for (var b in bytes) {
      hash = ((hash << 5) + hash) + b;
    }

    for (int r = 0; r < 21; r++) {
      for (int c = 0; c < 21; c++) {
        // Skip corner finder patterns
        if ((r < 8 && c < 8) || (r < 8 && c > 13) || (r > 13 && c < 8)) {
          continue;
        }

        // Pseudo-random deterministic bit
        final bit = ((hash ^ (r * 31 + c * 17)) & 1) == 1;
        if (bit) {
          final isBlue = ((r + c) % 7 == 0);
          final rect = RRect.fromRectAndRadius(
            Rect.fromLTWH(c * cellSize + 0.5, r * cellSize + 0.5, cellSize - 1, cellSize - 1),
            const Radius.circular(1.5),
          );
          canvas.drawRRect(rect, isBlue ? paintBlue : paintDark);
        }
      }
    }
  }

  void _drawFinderPattern(Canvas canvas, double x, double y, double cellSize, Paint paint) {
    // Outer 7x7 square
    final outerRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, 7 * cellSize, 7 * cellSize),
      Radius.circular(cellSize),
    );
    canvas.drawRRect(outerRect, paint);

    // Inner 5x5 white square
    final whitePaint = Paint()..color = Colors.white;
    final innerWhite = RRect.fromRectAndRadius(
      Rect.fromLTWH(x + cellSize, y + cellSize, 5 * cellSize, 5 * cellSize),
      Radius.circular(cellSize * 0.8),
    );
    canvas.drawRRect(innerWhite, whitePaint);

    // Center 3x3 dark square
    final centerRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x + 2 * cellSize, y + 2 * cellSize, 3 * cellSize, 3 * cellSize),
      Radius.circular(cellSize * 0.5),
    );
    canvas.drawRRect(centerRect, paint);
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) => oldDelegate.data != data;
}
